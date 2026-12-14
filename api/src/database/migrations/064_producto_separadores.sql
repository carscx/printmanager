-- ============================================================================
-- 64 — Producto cerrado Separadores
-- Requiere: 61 (productos), 47 (perfil_tinta)
--
-- Se vende el juego de 4, no la unidad. Precio del juego: 3500.
-- Cada juego descuenta 1 hoja mate y la tinta de una cara a color.
-- ============================================================================

ALTER TABLE public.productos
  ADD COLUMN IF NOT EXISTS unidades_por_venta integer NOT NULL DEFAULT 1;

DO $$
BEGIN
  ALTER TABLE public.productos
    ADD CONSTRAINT productos_unidades_por_venta_check
    CHECK (unidades_por_venta >= 1);
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;

COMMENT ON COLUMN public.productos.unidades_por_venta IS
  'Piezas que trae una unidad de venta. 1 = se vende suelto. 4 = juego de 4.';

INSERT INTO public.productos (nombre, slug, precio_venta, activo, unidades_por_venta)
VALUES ('Separadores', 'separadores', 3500, true, 4)
ON CONFLICT (slug) DO UPDATE
SET nombre = EXCLUDED.nombre,
    precio_venta = EXCLUDED.precio_venta,
    unidades_por_venta = EXCLUDED.unidades_por_venta,
    activo = true,
    updated_at = now();

-- 1 hoja mate por juego. "mate" como palabra, para no tomar "material".
INSERT INTO public.productos_insumos (producto_id, insumo_id, cantidad)
SELECT p.id, papel.id, 1
FROM public.productos p
CROSS JOIN LATERAL (
  SELECT i.id
  FROM public.insumos i
  WHERE i.categoria = 'papel'
    AND COALESCE(i.activo, true)
    AND (
      COALESCE(i.tipo_papel, '') ~* '(^|[^[:alnum:]])mate([^[:alnum:]]|$)'
      OR i.nombre ~* '(^|[^[:alnum:]])mate([^[:alnum:]]|$)'
    )
  ORDER BY
    CASE
      WHEN COALESCE(i.tipo_papel, '') ~* '(^|[^[:alnum:]])mate([^[:alnum:]]|$)' THEN 0
      ELSE 1
    END,
    i.nombre
  LIMIT 1
) papel
WHERE p.slug = 'separadores'
ON CONFLICT (producto_id, insumo_id) DO UPDATE
SET cantidad = EXCLUDED.cantidad;

-- Tinta de una cara a color: las mismas líneas de la tarifa color simple faz.
INSERT INTO public.productos_insumos (producto_id, insumo_id, cantidad)
SELECT p.id, rc.insumo_id, rc.cantidad_usada
FROM public.productos p
CROSS JOIN LATERAL (
  SELECT pi.id
  FROM public.precios_impresion pi
  WHERE COALESCE(pi.activo, true)
    AND pi.doble_faz = false
    AND (
      pi.perfil_tinta = 'color'
      OR pi.tipo ILIKE '%color%'
    )
  ORDER BY
    CASE WHEN pi.perfil_tinta = 'color' THEN 0 ELSE 1 END,
    pi.tipo
  LIMIT 1
) tarifa
JOIN public.reglas_costo rc
  ON rc.precio_impresion_id = tarifa.id
 AND COALESCE(rc.activo, true)
 AND rc.insumo_id IS NOT NULL
JOIN public.insumos i
  ON i.id = rc.insumo_id
 AND i.categoria = 'tinta'
 AND COALESCE(i.activo, true)
WHERE p.slug = 'separadores'
ON CONFLICT (producto_id, insumo_id) DO UPDATE
SET cantidad = EXCLUDED.cantidad;
