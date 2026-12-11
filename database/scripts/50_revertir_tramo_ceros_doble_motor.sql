-- 50_revertir_tramo_ceros_doble_motor.sql  (PROPUESTO, NO CORRIDO; correr con sqlcmd -b)
-- Restaura fn_vx_produccion_tramo_ceros al texto de procedures/R__fn_vx_produccion_tramo_ceros.sql anterior a 50. Solo VERTEX_PRUEBA.
:on error exit
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
IF OBJECT_ID('dbo.fn_vx_produccion_tramo_ceros') IS NULL
   OR CHARINDEX(N'rep = 1', OBJECT_DEFINITION(OBJECT_ID('dbo.fn_vx_produccion_tramo_ceros'))) > 0
   OR CHARINDEX(N'[50]', OBJECT_DEFINITION(OBJECT_ID('dbo.fn_vx_produccion_tramo_ceros'))) = 0
    THROW 50001, N'La funcion no tiene el arreglo 50: no se revierte.', 1;
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_produccion_tramo_ceros.sql
-- Calculo en vivo de un tramo de produccion (V015, ampliado en V026), una fila por caja y CERO.
-- CEROS = los que dieron lecturas POR SONDA (regla V032: LecturasInversor5min.equipo_num) en una toma de una caja de la linea del lote
-- (linea_id) dentro del lapso [inicio_real, fin_real); su estancia es desde su primera lectura hasta el fin de su ultima (5 min), por caja.
-- NO se usa TomaInversorHistorial. Tramo abierto: hasta ahora.
-- Tramo sin inicio_real (pendiente de confirmar): sin filas.
--   horas        [V037] tiempo en marcha: suma de seg_marcha de LecturasInversor5min del CERO (por sonda, equipo_num) en su estancia, / 3600.
--   ah           [V037] suma de corr_prom_ca / 100 x seg_marcha / 3600 (A·h) de esas mismas lecturas.
--   piezas       [V037] suma de LecturasPiezasNodo de la caja con sensor (CajasInversores.es_sensor_piezas = 1) de la linea del lote, ventanas con
--                instante > inicio_real y <= fin (fin de ventana, UTC). El sensor es del NODO: cuenta aunque el CERO de esa caja este apagado
--                o no haya CERO. Las filas de CERO salen con piezas = NULL y obs_suma_ms = NULL; las piezas viajan en UNA fila «de nodo» por
--                tramo (caja con sensor; equipo_id y cero_codigo = NULL; horas = 0, ah = 0). Sin datos del sensor: no hay fila de nodo.
--   obs_suma_ms  [V037] igual: suma de OBS_SUMA_MS del nodo (obstruido por pieza = obs_suma_ms / piezas / 1000).
-- Columnas nuevas al final (V026, [S2]): desde la tabla ancha LecturasInversor5min del CERO en el lapso:
--   kwh (suma de energia_wh / 1000), seg_marcha, arranques; rol_cero = rol de la ultima sesion de marcha del lapso.
-- [S2] Los parametros salen de dbo.fn_vx_parametro (PROD_HUECO_MAX_MIN, CORRIENTE_CERO_MAX); la linea se une por
--      linea_id (sin «1..6»). Piezas y obstruido siguen en Mediciones (variables del sensor, no estan en la tabla ancha).
-- [S3] (V031) Solo equipos de tipo CERO: desde la V031 los motores de tramo tambien ocupan puntos de las cajas y su
--      energia va por equipo (dec. 111: ProduccionLoteEquipo, fn_vx_energia_linea), no en el sello de cajas.
-- Re-ejecutable. Requiere V015, V020, V021, V037 y fn_vx_parametro.
-- ============================================================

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
-- Estancias de cada CERO en una caja de la linea, recortadas al tramo
-- [S3] Un CERO doble ocupa dos tomas de la caja: la energia se lee por toma y la corriente y las piezas (que son del
-- equipo) solo en la primera toma (rep = 1), para no contarlas dos veces.
e0 AS (
    SELECT x.historial_id, x.equipo_id, x.equipo_num, x.cero_codigo, x.toma_num, x.toma_numero, x.caja_id, x.caja_codigo, x.posicion, x.es_sensor_piezas,
           MIN(x.t_ini) OVER (PARTITION BY x.equipo_id, x.caja_id) AS e_ini,
           MAX(x.t_fin) OVER (PARTITION BY x.equipo_id, x.caja_id) AS e_fin
    FROM (
        SELECT DENSE_RANK() OVER (ORDER BY eq.equipo_id, tm.toma_num) AS historial_id,   -- clave de la estancia (equipo x toma); ya no hay historial
               eq.equipo_id, eq.equipo_num, eq.codigo AS cero_codigo, tm.toma_num, tm.numero AS toma_numero,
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
        GROUP BY eq.equipo_id, eq.equipo_num, eq.codigo, tm.toma_num, tm.numero, c.caja_id, c.codigo, c.posicion, c.es_sensor_piezas, t.fin
    ) x
),
e AS (
    SELECT e0.*, ROW_NUMBER() OVER (PARTITION BY e0.equipo_id, e0.caja_id ORDER BY e0.toma_numero) AS rep
    FROM e0
),
cor AS (   -- [V037] horas y A·h desde la tabla ancha, una sola toma por CERO y caja (rep = 1: un CERO doble no se cuenta dos veces)
    SELECT e.historial_id,
           SUM(CAST(li.seg_marcha AS BIGINT)) / 3600.0                                        AS horas,
           SUM(CAST(ISNULL(li.corr_prom_ca, 0) AS BIGINT) * li.seg_marcha) / 100.0 / 3600.0  AS ah
    FROM e
    JOIN dbo.LecturasInversor5min li ON li.equipo_num = e.equipo_num AND li.toma_num = e.toma_num
                                    AND li.instante >= e.e_ini AND li.instante < e.e_fin
    WHERE e.rep = 1
    GROUP BY e.historial_id
),
-- [V037] Piezas y obstruido del NODO de la caja con sensor de la linea, en la ventana del tramo (no dependen de los CEROS)
nodo AS (
    SELECT c.caja_id, c.codigo AS caja_codigo, c.posicion,
           CAST(SUM(CAST(pn.piezas AS BIGINT)) AS DECIMAL(14, 2))      AS piezas,
           CAST(SUM(CAST(pn.obs_suma_ms AS BIGINT)) AS DECIMAL(18, 2)) AS obs_suma_ms
    FROM t
    JOIN dbo.CajasInversores c      ON c.linea_id = t.linea_id AND c.es_sensor_piezas = 1
    JOIN dbo.LecturasPiezasNodo pn  ON pn.caja_id = c.caja_id AND pn.instante > t.ini AND pn.instante <= t.fin
    GROUP BY c.caja_id, c.codigo, c.posicion
),
-- [S2] energia y marcha desde la tabla ancha de 5 minutos
w AS (
    SELECT e.historial_id,
           SUM(CAST(li.energia_wh AS BIGINT)) / 1000.0 AS kwh,
           SUM(CAST(li.seg_marcha AS BIGINT))          AS seg_marcha,
           SUM(CAST(li.arranques AS INT))              AS arranques
    FROM e
    JOIN dbo.LecturasInversor5min li ON li.equipo_num = e.equipo_num AND li.toma_num = e.toma_num
                                    AND li.instante >= e.e_ini AND li.instante < e.e_fin
    GROUP BY e.historial_id
),
rol AS (
    SELECT e.historial_id,
           (SELECT TOP (1) s.rol_cero FROM dbo.SesionesMarcha s
            WHERE s.equipo_num = e.equipo_num AND s.inicio < e.e_fin AND (s.fin IS NULL OR s.fin >= e.e_ini)
            ORDER BY s.inicio DESC) AS rol_cero
    FROM e
)
SELECT e.caja_id, e.caja_codigo, e.posicion, e.equipo_id, e.cero_codigo,
       CAST(NULL AS DECIMAL(14, 2))                          AS piezas,
       CAST(NULL AS DECIMAL(18, 2))                          AS obs_suma_ms,
       CAST(ISNULL(SUM(cor.horas), 0) AS DECIMAL(12, 4))     AS horas,
       CAST(ISNULL(SUM(cor.ah), 0) AS DECIMAL(14, 4))        AS ah,
       CAST(SUM(w.kwh) AS DECIMAL(12, 3))                    AS kwh,
       CAST(SUM(w.seg_marcha) AS INT)                        AS seg_marcha,
       CAST(SUM(w.arranques) AS SMALLINT)                    AS arranques,
       CAST(MAX(rol.rol_cero) AS VARCHAR(9))                 AS rol_cero
FROM e
LEFT JOIN cor ON cor.historial_id = e.historial_id
LEFT JOIN w   ON w.historial_id   = e.historial_id
LEFT JOIN rol ON rol.historial_id = e.historial_id
WHERE e.e_fin > e.e_ini
GROUP BY e.caja_id, e.caja_codigo, e.posicion, e.equipo_id, e.cero_codigo
UNION ALL
SELECT n.caja_id, n.caja_codigo, n.posicion, CAST(NULL AS UNIQUEIDENTIFIER), CAST(NULL AS VARCHAR(30)),
       n.piezas, n.obs_suma_ms, CAST(0 AS DECIMAL(12, 4)), CAST(0 AS DECIMAL(14, 4)),
       CAST(NULL AS DECIMAL(12, 3)), CAST(NULL AS INT), CAST(NULL AS SMALLINT), CAST(NULL AS VARCHAR(9))
FROM nodo n;
GO
SELECT cero_codigo, kwh, horas, seg_marcha / 3600.0 AS h_seg, ah FROM dbo.fn_vx_produccion_tramo_ceros(60) WHERE cero_codigo = 'CERO-053';   -- esperado: 665,572 / 473,83 / 947,478 / 900,2092
GO
