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
-- R__fn_vx_produccion_tramo_ceros_v2.sql  (F07, esquema v2; version de R__fn_vx_produccion_tramo_ceros.sql)
-- ESCRITA, SIN APLICAR. Calculo en vivo de una corrida (antes tramo), una fila por caja y CERO + una fila «de nodo» por caja con sensor. Misma logica.
-- CAMBIOS DE FIRMA / SALIDA (guid -> numero): caja_id -> caja_num SMALLINT; equipo_id UNIQUEIDENTIFIER -> equipo_num SMALLINT (la salida
--   ya no trae equipo_id). Entrada igual (@tramo_id INT). Resto de columnas igual: caja_codigo, posicion, cero_codigo, piezas, obs_suma_ms, horas, ah, kwh, seg_marcha, arranques, rol_cero.
-- Tablas: ProduccionTramos -> v2.CorridasLote; ProduccionLotes -> v2.ProduccionLotes (sistema_id); CajasInversores -> v2.Cajas (sistema_id; es_sensor_piezas -> sensor_piezas);
--   Tomas -> v2.Inversores (toma_num -> inversor_num; caja_id -> caja_num); LecturasInversor5min igual (toma_num -> inversor_num);
--   LecturasPiezasNodo -> v2.LecturasNodo5min (piezas, obs_suma_ms por caja_num e instante); Equipos/TiposEquipo/SesionesMarcha -> v2.*.
-- CAMBIOS 14/12 rendimiento: ver comentario en el CTE p (una sola pasada, sin e0 repetido).
-- Requiere V051 y V075-V079 (lecturas). REVERSA: DROP FUNCTION dbo.fn_vx_produccion_tramo_ceros_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_produccion_tramo_ceros_v2 (@tramo_id INT)
RETURNS TABLE
AS
RETURN
WITH t AS (
    SELECT l.sistema_id,
           tr.inicio_real AS ini,
           COALESCE(tr.fin_real,
                    CASE WHEN CAST(SYSUTCDATETIME() AS DATETIME2(3)) > tr.inicio_real
                         THEN CAST(SYSUTCDATETIME() AS DATETIME2(3)) ELSE tr.inicio_real END) AS fin
    FROM v2.CorridasLote tr
    JOIN v2.ProduccionLotes l ON l.lote_id = tr.lote_id
    WHERE tr.tramo_id = @tramo_id AND tr.inicio_real IS NOT NULL
),
-- CAMBIOS 14/12 rendimiento: una sola pasada por LecturasInversor5min (antes e0 se evaluaba 3 veces, con ventanas OVER y re-lectura en q).
-- Todas las lecturas con CERO de la corrida (p) ya son las que usaba q (el rango [e_ini,e_fin) las cubre todas); e_ini/e_fin se derivan de MIN/MAX(instante)
-- por (equipo, caja) sobre el mismo agrupado por instante. Mismas formulas, tipos y salida.
p AS (
    SELECT eq.equipo_num, c.caja_num, li.instante,
           li.energia_wh, li.seg_marcha, li.corr_prom_ca, li.arranques
    FROM t
    JOIN v2.Cajas c                    ON c.sistema_id = t.sistema_id
    JOIN v2.Inversores iv              ON iv.caja_num = c.caja_num
    JOIN v2.LecturasInversor5min li    ON li.inversor_num = iv.inversor_num AND li.equipo_num IS NOT NULL
                                      AND li.instante >= t.ini AND li.instante < t.fin
    JOIN v2.Equipos eq                 ON eq.equipo_num = li.equipo_num
    JOIN v2.TiposEquipo te             ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.grupo = 'CERO'
),
-- Un CERO doble motor da DOS lecturas por ventana (una por inversor): primero se agrupa por (equipo, caja, instante):
-- kWh y A.h = SUMA de motores; seg_marcha = MAX (en marcha si lo esta algun motor); arranques = SUMA.
q AS (
    SELECT p.equipo_num, p.caja_num, p.instante,
           SUM(CAST(p.energia_wh AS BIGINT))                                       AS wh,
           MAX(CAST(p.seg_marcha AS BIGINT))                                       AS seg,
           SUM(CAST(ISNULL(p.corr_prom_ca, 0) AS BIGINT) * p.seg_marcha)           AS amp_seg,
           SUM(CAST(p.arranques AS INT))                                           AS arr
    FROM p
    GROUP BY p.equipo_num, p.caja_num, p.instante
),
-- Una fila por CERO y caja (un CERO doble ocupa dos inversores), con sus totales (w y ec en uno: q se lee una sola vez)
ec AS (
    SELECT w.equipo_num, eq.codigo AS cero_codigo, w.caja_num, c.codigo AS caja_codigo, c.posicion, w.e_ini,
           CASE WHEN DATEADD(MINUTE, 5, w.ult) > t.fin THEN t.fin ELSE CAST(DATEADD(MINUTE, 5, w.ult) AS DATETIME2(3)) END AS e_fin,
           w.kwh, w.seg_marcha, w.horas, w.ah, w.arranques
    FROM (
        SELECT q.equipo_num, q.caja_num,
               CAST(MIN(q.instante) AS DATETIME2(3))                                    AS e_ini,
               MAX(q.instante)                                                          AS ult,
               SUM(q.wh) / 1000.0                AS kwh,
               SUM(q.seg)                        AS seg_marcha,
               SUM(q.seg) / 3600.0               AS horas,
               SUM(q.amp_seg) / 100.0 / 3600.0   AS ah,
               SUM(q.arr)                        AS arranques
        FROM q
        GROUP BY q.equipo_num, q.caja_num
    ) w
    CROSS JOIN t
    JOIN v2.Equipos eq ON eq.equipo_num = w.equipo_num
    JOIN v2.Cajas c    ON c.caja_num = w.caja_num
),
-- Piezas y obstruido del NODO de la caja con sensor del sistema, en la ventana de la corrida (no dependen de los CEROS)
nodo AS (
    SELECT c.caja_num, c.codigo AS caja_codigo, c.posicion,
           CAST(SUM(CAST(pn.piezas AS BIGINT)) AS DECIMAL(14, 2))      AS piezas,
           CAST(SUM(CAST(pn.obs_suma_ms AS BIGINT)) AS DECIMAL(18, 2)) AS obs_suma_ms
    FROM t
    JOIN v2.Cajas c                 ON c.sistema_id = t.sistema_id AND c.sensor_piezas = 1
    JOIN v2.LecturasNodo5min pn     ON pn.caja_num = c.caja_num AND pn.instante > t.ini AND pn.instante <= t.fin
                                   AND pn.piezas IS NOT NULL
    GROUP BY c.caja_num, c.codigo, c.posicion
)
SELECT ec.caja_num, ec.caja_codigo, ec.posicion, ec.equipo_num, ec.cero_codigo,
       CAST(NULL AS DECIMAL(14, 2))                          AS piezas,
       CAST(NULL AS DECIMAL(18, 2))                          AS obs_suma_ms,
       CAST(ISNULL(ec.horas, 0) AS DECIMAL(12, 4))           AS horas,
       CAST(ISNULL(ec.ah, 0) AS DECIMAL(14, 4))              AS ah,
       CAST(ec.kwh AS DECIMAL(12, 3))                        AS kwh,
       CAST(ec.seg_marcha AS INT)                            AS seg_marcha,
       CAST(ec.arranques AS SMALLINT)                        AS arranques,
       CAST((SELECT TOP (1) s.rol_cero FROM v2.SesionesMarcha s
             WHERE s.equipo_num = ec.equipo_num AND s.inicio < ec.e_fin AND (s.fin IS NULL OR s.fin >= ec.e_ini)
             ORDER BY s.inicio DESC) AS VARCHAR(9))          AS rol_cero
FROM ec
WHERE ec.e_fin > ec.e_ini
UNION ALL
SELECT n.caja_num, n.caja_codigo, n.posicion, CAST(NULL AS SMALLINT), CAST(NULL AS VARCHAR(30)),
       n.piezas, n.obs_suma_ms, CAST(0 AS DECIMAL(12, 4)), CAST(0 AS DECIMAL(14, 4)),
       CAST(NULL AS DECIMAL(12, 3)), CAST(NULL AS INT), CAST(NULL AS SMALLINT), CAST(NULL AS VARCHAR(9))
FROM nodo n;
GO
SET NOEXEC OFF;
GO
