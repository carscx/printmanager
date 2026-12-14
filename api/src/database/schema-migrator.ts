import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { existsSync, readFileSync } from 'fs';
import { join } from 'path';
import { DatabaseService } from './database.service';

/** En orden. El deploy no corre sql/: cada archivo pendiente se aplica al arrancar. */
const MIGRATIONS = ['063_plastificado', '064_producto_separadores'] as const;

/**
 * El deploy de producción no ejecuta scripts SQL. Sin 063, crear un insumo
 * `pouch` choca con insumos_categoria_check (500). Las siguientes se aplican
 * igual, una vez, en el orden del arreglo.
 */
@Injectable()
export class SchemaMigrator implements OnModuleInit {
  private readonly logger = new Logger(SchemaMigrator.name);

  constructor(private readonly db: DatabaseService) {}

  async onModuleInit() {
    await this.db.query(`
      CREATE TABLE IF NOT EXISTS public.schema_migrations (
        id text PRIMARY KEY,
        applied_at timestamptz NOT NULL DEFAULT now()
      )
    `);

    for (const id of MIGRATIONS) {
      const done = await this.db.one(
        `SELECT id FROM public.schema_migrations WHERE id = $1`,
        [id],
      );
      if (done) continue;

      const sql = readFileSync(resolverSql(id), 'utf8');
      this.logger.log(`Aplicando migración ${id}`);
      await this.db.query(sql);
      await this.db.query(
        `INSERT INTO public.schema_migrations (id) VALUES ($1) ON CONFLICT (id) DO NOTHING`,
        [id],
      );
      this.logger.log(`Migración ${id} aplicada`);
    }
  }
}

function resolverSql(id: string): string {
  const nombre = `${id}.sql`;
  const candidatos = [
    join(__dirname, 'migrations', nombre),
    join(process.cwd(), 'dist/database/migrations', nombre),
    join(process.cwd(), 'src/database/migrations', nombre),
  ];
  const hallado = candidatos.find((p) => existsSync(p));
  if (!hallado) {
    throw new Error(`No encuentro ${nombre} (${candidatos.join(', ')})`);
  }
  return hallado;
}
