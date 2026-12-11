-- 50_corregir_tramo_ceros_doble_motor.sql  (PROPUESTO, NO CORRIDO; revisa Opus antes del «sí»; correr con sqlcmd -b)
-- Causa: fn_vx_produccion_tramo_ceros (V037) sumaba seg_marcha de las dos tomas de un CERO doble motor (CERO-053: 947,48 h en vez de 473,83 h)
--        y el A·h solo tomaba la toma 1 (rep = 1): perdia el motor 2 (497,8 de 1398,0 A·h). kWh y horas ya salian bien (665,572 kWh; 473,83 h).
-- Arreglo (mismo criterio de 49): agrupa por (equipo, caja, instante): kWh y A·h = SUM de motores, seg_marcha = MAX, arranques = SUM.
--        horas = seg_marcha / 3600. Mismas columnas y firma. El texto debe pasar a procedures/R__fn_vx_produccion_tramo_ceros.sql al aprobarse.
-- Solo VERTEX_PRUEBA. Reversa: 50_revertir_tramo_ceros_doble_motor.sql. Despues (aparte, con «sí» nuevo): rehacer ProduccionLoteCierre del lote 158 (paso 2).
:on error exit
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
-- Guarda: estado ANTES del arreglo (tramo 60: CERO-053 con 3410922 s, 665,572 kWh, 900,2092 A·h; funcion con «rep = 1»; cierre 158 con 2842,67 h)
IF OBJECT_ID('dbo.fn_vx_produccion_tramo_ceros') IS NULL
   OR CHARINDEX(N'rep = 1', OBJECT_DEFINITION(OBJECT_ID('dbo.fn_vx_produccion_tramo_ceros'))) = 0
   OR (SELECT SUM(CAST(seg_marcha AS BIGINT)) FROM dbo.fn_vx_produccion_tramo_ceros(60) WHERE cero_codigo = 'CERO-053') <> 3410922
   OR (SELECT SUM(kwh) FROM dbo.fn_vx_produccion_tramo_ceros(60) WHERE cero_codigo = 'CERO-053') <> 665.572
   OR (SELECT horas_marcha_ceros FROM dbo.ProduccionLoteCierre WHERE lote_id = 158 AND version = 1) <> 2842.67
    THROW 50001, N'Estado distinto al esperado (funcion con rep = 1, CERO-053 tramo 60 = 3410922 s / 665,572 kWh, cierre 158 = 2842,67 h): no se aplica.', 1;
GO
CREATE OR ALTER FUNCTION dbo.fn_vx_produccion_tramo_ceros (@tramo_id INT)
RETURNS TABLE
AS
RETURN
WITH t AS (
    SELECT l.linea_id,
           tr.inicio_real AS ini,
           COALESCE(tr.fin_real,
                    CASE WHEN CAST(SYSUTCDATETIME() AS DATETIME2(3)) > tr.inicio_real
                         THEN CAST(SYSUTCDATETIME() AS DATETIME2(3)) ELSE tr.inicio_real END) AS fin
    FROM dbo.ProduccionTramos tr
    JOIN dbo.ProduccionLotes l ON l.lote_id = tr.lote_id
    WHERE tr.tramo_id = @tramo_id AND tr.inicio_real IS NOT NULL
),
-- Estancias de cada CERO en una caja de la linea, recortadas al tramo (por equipo x toma)
e0 AS (
    SELECT x.equipo_id, x.equipo_num, x.cero_codigo, x.toma_num, x.caja_id, x.caja_codigo, x.posicion, x.es_sensor_piezas,
           MIN(x.t_ini) OVER (PARTITION BY x.equipo_id, x.caja_id) AS e_ini,
           MAX(x.t_fin) OVER (PARTITION BY x.equipo_id, x.caja_id) AS e_fin
    FROM (
        SELECT eq.equipo_id, eq.equipo_num, eq.codigo AS cero_codigo, tm.toma_num,
               c.caja_id, c.codigo AS caja_codigo, c.posicion, c.es_sensor_piezas,
               CAST(MIN(li.instante) AS DATETIME2(3)) AS t_ini,
               CASE WHEN DATEADD(MINUTE, 5, MAX(li.instante)) > t.fin THEN t.fin ELSE CAST(DATEADD(MINUTE, 5, MAX(li.instante)) AS DATETIME2(3)) END AS t_fin
        FROM t
        JOIN dbo.CajasInversores c         ON c.linea_id = t.linea_id
        JOIN dbo.Tomas tm                  ON tm.caja_id = c.caja_id
        JOIN dbo.LecturasInversor5min li   ON li.toma_num = tm.toma_num AND li.equipo_num IS NOT NULL
                                          AND li.instante >= t.ini AND li.instante < t.fin
        JOIN dbo.Equipos eq                ON eq.equipo_num = li.equipo_num
        JOIN dbo.TiposEquipo te            ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo = 'CERO'
        GROUP BY eq.equipo_id, eq.equipo_num, eq.codigo, tm.toma_num, c.caja_id, c.codigo, c.posicion, c.es_sensor_piezas, t.fin
    ) x
),
-- Una fila por CERO y caja (un CERO doble ocupa dos tomas)
ec AS (
    SELECT equipo_id, equipo_num, cero_codigo, caja_id, caja_codigo, posicion, MIN(e_ini) AS e_ini, MAX(e_fin) AS e_fin
    FROM e0
    GROUP BY equipo_id, equipo_num, cero_codigo, caja_id, caja_codigo, posicion
),
-- [50] Un CERO doble motor da DOS lecturas por ventana (una por toma/inversor): primero se agrupa por (equipo, caja, instante):
-- kWh y A·h = SUMA de motores; seg_marcha = MAX (el equipo esta en marcha cuando lo esta algun motor); arranques = SUMA.
q AS (
    SELECT e0.equipo_id, e0.caja_id, li.instante,
           SUM(CAST(li.energia_wh AS BIGINT))                                       AS wh,
           MAX(CAST(li.seg_marcha AS BIGINT))                                       AS seg,
           SUM(CAST(ISNULL(li.corr_prom_ca, 0) AS BIGINT) * li.seg_marcha)          AS amp_seg,
           SUM(CAST(li.arranques AS INT))                                           AS arr
    FROM e0
    JOIN dbo.LecturasInversor5min li ON li.equipo_num = e0.equipo_num AND li.toma_num = e0.toma_num
                                    AND li.instante >= e0.e_ini AND li.instante < e0.e_fin
    GROUP BY e0.equipo_id, e0.caja_id, li.instante
),
w AS (
    SELECT q.equipo_id, q.caja_id,
           SUM(q.wh) / 1000.0                AS kwh,
           SUM(q.seg)                        AS seg_marcha,
           SUM(q.seg) / 3600.0               AS horas,
           SUM(q.amp_seg) / 100.0 / 3600.0   AS ah,
           SUM(q.arr)                        AS arranques
    FROM q
    GROUP BY q.equipo_id, q.caja_id
),
-- Piezas y obstruido del NODO de la caja con sensor de la linea, en la ventana del tramo (no dependen de los CEROS)
nodo AS (
    SELECT c.caja_id, c.codigo AS caja_codigo, c.posicion,
           CAST(SUM(CAST(pn.piezas AS BIGINT)) AS DECIMAL(14, 2))      AS piezas,
           CAST(SUM(CAST(pn.obs_suma_ms AS BIGINT)) AS DECIMAL(18, 2)) AS obs_suma_ms
    FROM t
    JOIN dbo.CajasInversores c      ON c.linea_id = t.linea_id AND c.es_sensor_piezas = 1
    JOIN dbo.LecturasPiezasNodo pn  ON pn.caja_id = c.caja_id AND pn.instante > t.ini AND pn.instante <= t.fin
    GROUP BY c.caja_id, c.codigo, c.posicion
),
rol AS (
    SELECT ec.equipo_id, ec.caja_id,
           (SELECT TOP (1) s.rol_cero FROM dbo.SesionesMarcha s
            WHERE s.equipo_num = ec.equipo_num AND s.inicio < ec.e_fin AND (s.fin IS NULL OR s.fin >= ec.e_ini)
            ORDER BY s.inicio DESC) AS rol_cero
    FROM ec
)
SELECT ec.caja_id, ec.caja_codigo, ec.posicion, ec.equipo_id, ec.cero_codigo,
       CAST(NULL AS DECIMAL(14, 2))                          AS piezas,
       CAST(NULL AS DECIMAL(18, 2))                          AS obs_suma_ms,
       CAST(ISNULL(w.horas, 0) AS DECIMAL(12, 4))            AS horas,
       CAST(ISNULL(w.ah, 0) AS DECIMAL(14, 4))               AS ah,
       CAST(w.kwh AS DECIMAL(12, 3))                         AS kwh,
       CAST(w.seg_marcha AS INT)                             AS seg_marcha,
       CAST(w.arranques AS SMALLINT)                         AS arranques,
       CAST(rol.rol_cero AS VARCHAR(9))                      AS rol_cero
FROM ec
LEFT JOIN w   ON w.equipo_id   = ec.equipo_id AND w.caja_id   = ec.caja_id
LEFT JOIN rol ON rol.equipo_id = ec.equipo_id AND rol.caja_id = ec.caja_id
WHERE ec.e_fin > ec.e_ini
UNION ALL
SELECT n.caja_id, n.caja_codigo, n.posicion, CAST(NULL AS UNIQUEIDENTIFIER), CAST(NULL AS VARCHAR(30)),
       n.piezas, n.obs_suma_ms, CAST(0 AS DECIMAL(12, 4)), CAST(0 AS DECIMAL(14, 4)),
       CAST(NULL AS DECIMAL(12, 3)), CAST(NULL AS INT), CAST(NULL AS SMALLINT), CAST(NULL AS VARCHAR(9))
FROM nodo n;
GO
-- Verificacion (solo lectura). Esperado tramo 60: CERO-053 kwh 665,572; horas 473,83; h_seg 473,83; ah 1398,0 (900,2092 + 497,8018); arranques 3.
-- Totales: kwh 2435,803 sin cambio; horas 2369,0226 sin cambio; seg_marcha total = 3600 x horas totales.
SELECT cero_codigo, caja_codigo, kwh, horas, seg_marcha / 3600.0 AS h_seg, ah, arranques FROM dbo.fn_vx_produccion_tramo_ceros(60) WHERE cero_codigo IS NOT NULL ORDER BY cero_codigo;
SELECT SUM(kwh) AS kwh_total, SUM(horas) AS horas_total, SUM(CAST(seg_marcha AS BIGINT)) / 3600.0 AS h_seg_total FROM dbo.fn_vx_produccion_tramo_ceros(60);
GO
-- PASO 2 (aparte, con «sí» nuevo): rehacer ProduccionLoteCierre del lote 158 con sp_vx_produccion_lote_cerrar (version corrige) ;
--   esperado horas_marcha_ceros ~2368,84 (antes 2842,67), kwh_ceros 2435,803 igual. fn_vx_produccion_tramo_cajas/resumen son en vivo (tramo 60 sin sello): se corrigen solos.
