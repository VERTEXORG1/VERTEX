SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__fn_vx_lote_equipo_5min_v2.sql   (F07, esquema v2; version de R__fn_vx_lote_equipo_5min.sql)  ESCRITA, SIN APLICAR.
-- Consumo EN VIVO por equipo de un lote: una fila por ventana de 5 min y equipo desde v2.LecturasInversor5min (energia_wh), mientras el lote esta en produccion
-- (corridas con inicio_real hasta fin_real; abierta, hasta @ahora). El equipo sale de la SONDA (equipo_num de la lectura); caja/inversor de donde se leyo; solo cuentan
-- lecturas en cajas del sistema del lote. kwh = energia_wh / 1000 (NULL = 0). trabajando = seg_marcha > 0. instante = fin de ventana (UTC).
-- CAMBIOS: ProduccionLotes.linea_id -> sistema_id; ProduccionTramos -> CorridasLote; CajasInversores/Tomas -> Cajas/Inversores; equipo_id desaparece (equipo_num);
--   caja_id -> caja_num; toma_numero -> inversor_num y posicion_en_caja; tipo_equipo = TiposEquipo.grupo (CERO, MOTOR_TRAMO_CORREA). Firma sin cambio (@lote_id INT).
-- Re-ejecutable. REVERSA: DROP FUNCTION dbo.fn_vx_lote_equipo_5min_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_lote_equipo_5min_v2 (@lote_id INT, @ahora DATETIME2(3))
RETURNS TABLE
AS
RETURN
SELECT li.instante, eq.equipo_num, eq.codigo AS equipo_codigo, te.grupo AS tipo_equipo,
       CAST(CASE WHEN te.grupo = 'CERO' THEN 1 ELSE 0 END AS BIT) AS es_cero,
       cj.caja_num, cj.codigo AS caja_codigo, iv.inversor_num, iv.posicion_en_caja,
       CAST(ISNULL(li.energia_wh, 0) / 1000.0 AS DECIMAL(12, 3)) AS kwh,
       CAST(ISNULL(li.seg_marcha, 0) AS INT) AS seg_marcha,
       CAST(CASE WHEN ISNULL(li.seg_marcha, 0) > 0 THEN 1 ELSE 0 END AS BIT) AS trabajando
FROM v2.ProduccionLotes pl
JOIN v2.Cajas cj                 ON cj.sistema_id = pl.sistema_id
JOIN v2.Inversores iv            ON iv.caja_num = cj.caja_num
JOIN v2.LecturasInversor5min li  ON li.inversor_num = iv.inversor_num AND li.equipo_num IS NOT NULL
JOIN v2.Equipos eq               ON eq.equipo_num = li.equipo_num
JOIN v2.TiposEquipo te           ON te.tipo_equipo_num = eq.tipo_equipo_num
WHERE pl.lote_id = @lote_id
  AND EXISTS (SELECT 1 FROM v2.CorridasLote t
              WHERE t.lote_id = pl.lote_id AND t.inicio_real IS NOT NULL
                AND li.instante >= t.inicio_real AND li.instante < COALESCE(t.fin_real, @ahora));
GO
