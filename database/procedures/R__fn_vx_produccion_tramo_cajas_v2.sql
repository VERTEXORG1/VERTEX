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
-- R__fn_vx_produccion_tramo_cajas_v2.sql  (F07, esquema v2; version de R__fn_vx_produccion_tramo_cajas.sql)
-- ESCRITA, SIN APLICAR. Tabla de CEROS de una corrida (antes tramo), una fila por caja y CERO:
--   corrida ABIERTA -> calculo en vivo (fn_vx_produccion_tramo_ceros_v2); m2 = piezas x area_m2 de la corrida; obstruido_s = obs_suma_ms / piezas / 1000; perdida NULL (como V036).
--   corrida SELLADA -> ya no existe la foto ProduccionTramoCajas (sin tabla en v2, 0 filas): se devuelve v2.fn_vx_corrida_cajas_v2 (desglose por CAJA desde los resumenes
--     diarios; equipo_num, cero_codigo, ah y rol_cero salen NULL porque ese desglose no es por CERO) y un campo nuevo `parcial` (1 = los dias de borde incluyen otras corridas).
-- CAMBIOS DE SALIDA: caja_id -> caja_num; equipo_id (guid) -> equipo_num; + parcial al final. Entrada igual (@tramo_id INT = CorridasLote.tramo_id).
-- Requiere fn_vx_produccion_tramo_ceros_v2 y fn_vx_corrida_cajas_v2. REVERSA: DROP FUNCTION dbo.fn_vx_produccion_tramo_cajas_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_produccion_tramo_cajas_v2 (@tramo_id INT)
RETURNS TABLE
AS
RETURN
SELECT v.caja_num, v.caja_codigo, v.posicion, v.equipo_num, v.cero_codigo,
       v.piezas,
       CAST(v.piezas * tr.area_m2 AS DECIMAL(14, 4))                                         AS m2,
       CAST(NULL AS DECIMAL(14, 2))                                                          AS perdida,
       CAST(CASE WHEN v.piezas > 0 THEN v.obs_suma_ms / v.piezas / 1000.0 END AS DECIMAL(12, 4)) AS obstruido_s,
       v.horas, v.ah, v.kwh, v.seg_marcha, v.arranques, v.rol_cero,
       CAST(0 AS BIT)                                                                        AS parcial
FROM v2.CorridasLote tr
CROSS APPLY dbo.fn_vx_produccion_tramo_ceros_v2(tr.tramo_id) v
WHERE tr.tramo_id = @tramo_id AND tr.sellado_en IS NULL
UNION ALL
SELECT c.caja_num, CAST(cj.codigo AS VARCHAR(8)), c.posicion, CAST(NULL AS SMALLINT), CAST(NULL AS VARCHAR(30)),
       CAST(c.piezas AS DECIMAL(14, 2)), CAST(c.m2 AS DECIMAL(14, 4)), CAST(c.perdida AS DECIMAL(14, 2)),
       CAST(c.obstruido_s AS DECIMAL(12, 4)), CAST(c.horas AS DECIMAL(12, 4)), CAST(NULL AS DECIMAL(14, 4)),
       CAST(c.kwh AS DECIMAL(12, 3)), CAST(c.seg_marcha AS INT), CAST(c.arranques AS SMALLINT), CAST(NULL AS VARCHAR(9)),
       c.parcial
FROM v2.CorridasLote tr
CROSS APPLY dbo.fn_vx_corrida_cajas_v2(tr.tramo_id) c
JOIN v2.Cajas cj ON cj.caja_num = c.caja_num
WHERE tr.tramo_id = @tramo_id AND tr.sellado_en IS NOT NULL;
GO

SET NOEXEC OFF;
GO
