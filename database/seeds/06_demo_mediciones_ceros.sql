SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- 06_demo_mediciones_ceros.sql
-- *** DATOS SOLO DE PRUEBA *** (F04, Etapa 2). Nunca en VERTEX_REAL.
-- Genera las mediciones de CERO-012 a CERO-029 (los crea 05_demo_planta_ceros.sql) del
-- 2026-09-20 00:00 UTC hasta la hora actual UTC (cortada a multiplo de 5 min): UNA lectura
-- cada 5 minutos con las 5 variables (CORRIENTE, TEMPERATURA, VIBRACION, VOLTAJE, ESTADO_MOTOR)
-- con el mismo event_time por registro, como CERO-010.
--
-- Como se generan (todo en el servidor, T-SQL por conjuntos; determinista):
--  * Fuente: CERO-010 (por minuto). Cada semana destino (lunes a domingo) copia una semana
--    fuente completa SIN huecos de mantenimiento ni anomalias propias (lunes 07-13, 08-03,
--    08-10, 08-17 y 08-31), asi se conserva el dia de la semana y los turnos. Cada CERO usa
--    un orden/desplazamiento de semanas distinto, un desfase de 0-20 min, factores propios
--    (corriente y vibracion +-5 %, temperatura -5..0 %, voltaje +-1 %) y ruido pequeno.
--    Apagado sigue apagado (corriente <= 0,1 A, ESTADO_MOTOR = 0). CERO-010/011 no se tocan.
--  * Regla de evento 30 % (VIBRACION > 4,5 mm/s, TEMPERATURA > 65 C): lo normal queda por
--    debajo (vibracion <= 4,3, temperatura <= 64,5). Anomalias propias por CERO:
--      6 sin marcas (013,016,019,022,025,028), 8 con rafagas dispersas de 1-3 registros
--      (012,014,017,020,021,023,026,029; regla 4b) y 4 que superan el 30 % de su ciclo
--      actual (015,018,024,027; EVENTO sostenido).
--  * Mantenimiento: cada CERO tiene EXACTAMENTE uno = hueco sin filas de 4 a 26 h que empieza
--    entre el 2026-10-05 y el 2026-11-20 (07:00-16:00). Ningun otro hueco > 30 min.
--    Registra IntervencionesMantenimiento, ContadoresCicloMotor (2 ciclos) e
--    IntervalosFuncionamiento con textos que empiezan por 'SEED:' (los conserva
--    sp_vx_restablecer_demo, como con CERO-010).
--  * CERO-020 y CERO-026 dejan de enviar 3 y 1 dias antes del final ("CERO desconectado").
--  * Al terminar recalcula la cache de estados (sp_vx_estados_recalcular, V008) de los 18.
--
-- Requiere antes: V008-V012, 05_demo_planta_ceros.sql y CERO-010 con sus mediciones.
-- Re-ejecutable: borra primero (por lotes) las mediciones, intervalos, intervenciones y ciclos
-- de CERO-012..029 y vuelve a generar. Nunca toca CERO-010 ni CERO-011.
-- Ejecutar con una cuenta con escritura (hace falta -I por los indices de Mediciones):
--   sqlcmd -b -I -f 65001 -d VERTEX_ENSAYO -i 06_demo_mediciones_ceros.sql
-- Para quitarlo: solo el bloque "Borrado" de abajo (o restaurar el respaldo previo).
-- Despues: database/scripts/99_verificar_integridad_variables.sql (debe decir OK).
-- ============================================================

SET NOCOUNT ON;
GO

IF DB_NAME() NOT IN ('VERTEX_ENSAYO','VERTEX_DEMO')
    RAISERROR (N'Estos datos de prueba solo se aplican en VERTEX_ENSAYO o VERTEX_DEMO.', 20, 1) WITH LOG;
GO

SET XACT_ABORT ON;

DECLARE @t0  DATETIME2(0) = '2026-09-20T00:00:00';
DECLARE @fin DATETIME2(0) = DATEADD(MINUTE, (DATEDIFF(MINUTE, '2000-01-01', SYSUTCDATETIME()) / 5) * 5, '2000-01-01');
DECLARE @e10 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.EquiposCero WHERE codigo = 'CERO-010');
IF @e10 IS NULL THROW 51010, N'Falta CERO-010 (fuente).', 1;

-- ---------------- Equipos destino: CERO-012 .. CERO-029 ----------------
CREATE TABLE #eq (n INT PRIMARY KEY, equipo_id UNIQUEIDENTIFIER NOT NULL);
INSERT #eq (n, equipo_id)
SELECT t.n, e.equipo_id
FROM (SELECT TOP (18) 11 + ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n FROM sys.all_columns) t
JOIN dbo.EquiposCero e ON e.codigo = 'CERO-0' + CAST(t.n AS VARCHAR(3));
IF (SELECT COUNT(*) FROM #eq) <> 18 THROW 51011, N'Faltan CEROS 012-029: ejecute antes 05_demo_planta_ceros.sql.', 1;

-- ---------------- Borrado (re-ejecutable) ----------------
DECLARE @borrado INT = 1;
WHILE @borrado > 0
BEGIN
    DELETE TOP (100000) m FROM dbo.Mediciones m WHERE m.equipo_id IN (SELECT equipo_id FROM #eq);
    SET @borrado = @@ROWCOUNT;
END
DELETE FROM dbo.ContadoresCicloMotor WHERE equipo_id IN (SELECT equipo_id FROM #eq) AND motivo_inicio LIKE N'SEED:%';
DELETE FROM dbo.IntervalosFuncionamiento WHERE equipo_id IN (SELECT equipo_id FROM #eq) AND provenance = 'SIMULADA';
DELETE FROM dbo.IntervencionesMantenimiento WHERE equipo_id IN (SELECT equipo_id FROM #eq) AND hallazgos LIKE N'SEED:%';
PRINT 'Borrado de CERO-012..029 hecho.';

-- ---------------- Referencias ----------------
SELECT variable_id, codigo, unidad INTO #var FROM dbo.Variables
WHERE codigo IN ('CORRIENTE_MOTOR','TEMPERATURA_MOT','VIBRACION_MOT','VOLTAJE_MOTOR','ESTADO_MOTOR');
IF (SELECT COUNT(*) FROM #var) <> 5 THROW 51012, N'Faltan variables del catalogo.', 1;
DECLARE @tec_mec UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'tec.mecanico');
DECLARE @tec_ele UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'tec.electrico');
IF @tec_mec IS NULL OR @tec_ele IS NULL THROW 51013, N'Faltan tec.mecanico / tec.electrico.', 1;

-- Semanas fuente (lunes) sin huecos ni anomalias de CERO-010
CREATE TABLE #pool (k INT PRIMARY KEY, ini DATETIME2(0) NOT NULL);
INSERT #pool VALUES (0,'2026-07-13'),(1,'2026-08-03'),(2,'2026-08-10'),(3,'2026-08-17'),(4,'2026-08-31');

-- Fuente por minuto en columnas
CREATE TABLE #src (t DATETIME2(0) PRIMARY KEY, corr DECIMAL(18,6), temp DECIMAL(18,6), vib DECIMAL(18,6), volt DECIMAL(18,6), est DECIMAL(18,6));
INSERT #src (t, corr, temp, vib, volt, est)
SELECT CAST(m.event_time AS DATETIME2(0)),
       MAX(CASE WHEN v.codigo = 'CORRIENTE_MOTOR' THEN m.valor END),
       MAX(CASE WHEN v.codigo = 'TEMPERATURA_MOT' THEN m.valor END),
       MAX(CASE WHEN v.codigo = 'VIBRACION_MOT' THEN m.valor END),
       MAX(CASE WHEN v.codigo = 'VOLTAJE_MOTOR' THEN m.valor END),
       MAX(CASE WHEN v.codigo = 'ESTADO_MOTOR' THEN m.valor END)
FROM dbo.Mediciones m
JOIN #var v ON v.variable_id = m.variable_id
WHERE m.equipo_id = @e10 AND m.event_time >= '2026-07-13' AND m.event_time < '2026-09-20'
GROUP BY CAST(m.event_time AS DATETIME2(0));

-- Instantes destino (cada 5 min)
CREATE TABLE #tt (t DATETIME2(0) PRIMARY KEY);
INSERT #tt (t)
SELECT TOP (DATEDIFF(MINUTE, @t0, @fin) / 5 + 1)
       DATEADD(MINUTE, 5 * (ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1), @t0)
FROM sys.all_columns a CROSS JOIN sys.all_columns b;

-- ---------------- Configuracion por CERO (determinista) ----------------
CREATE TABLE #cfg (
    n INT PRIMARY KEY, equipo_id UNIQUEIDENTIFIER, motor_id UNIQUEIDENTIFIER, sensor_id UNIQUEIDENTIFIER,
    cat CHAR(1), paso INT, c INT, offs INT,
    fcorr DECIMAL(9,5), ftemp DECIMAL(9,5), fvib DECIMAL(9,5), fvolt DECIMAL(9,5),
    fin_t DATETIME2(0), m_ini DATETIME2(0), m_fin DATETIME2(0),
    tipo VARCHAR(20), subtipo VARCHAR(50), txt INT, kb INT, ciclo_marca INT, x_desde DATETIME2(0),
    inter_id UNIQUEIDENTIFIER NOT NULL DEFAULT NEWID());

INSERT #cfg (n, equipo_id, motor_id, sensor_id, cat, paso, c, offs, fcorr, ftemp, fvib, fvolt, fin_t, m_ini, m_fin,
             tipo, subtipo, txt, kb, ciclo_marca, x_desde)
SELECT q.n, q.equipo_id, mo.motor_id, se.sensor_id, a.cat,
       1 + (q.n - 12) / 5, (q.n - 12) % 5, CAST(r.r_off * 20.99 AS INT),
       0.95 + 0.10 * r.r_fc, 0.95 + 0.05 * r.r_ft, 0.95 + 0.10 * r.r_fv, 0.99 + 0.02 * r.r_fe,
       f.fin_t, b.m_ini, DATEADD(MINUTE, b.dur, b.m_ini),
       CASE WHEN r.r_tipo < 0.5 THEN 'MECANICO' ELSE 'ELECTRICO' END,
       CASE WHEN r.r_sub < 0.5 THEN 'PREVENTIVO' ELSE 'CORRECTIVO' END,
       CAST(r.r_txt * 2.99 AS INT), 2 + CAST(r.r_kb * 3.99 AS INT), CASE WHEN r.r_cm < 0.5 THEN 0 ELSE 1 END,
       DATEADD(MINUTE, DATEDIFF(MINUTE, DATEADD(MINUTE, b.dur, b.m_ini), f.fin_t) / 2, DATEADD(MINUTE, b.dur, b.m_ini))
FROM #eq q
JOIN dbo.Motores mo ON mo.codigo = 'MOT-CERO0' + CAST(q.n AS VARCHAR(3)) + '-001'
JOIN dbo.Sensores se ON se.codigo = 'SEN-CORR-CERO0' + CAST(q.n AS VARCHAR(3)) + '-M1'
CROSS APPLY (SELECT CASE WHEN q.n IN (15,18,24,27) THEN 'X' WHEN q.n IN (13,16,19,22,25,28) THEN 'S' ELSE 'D' END AS cat) a
CROSS APPLY (SELECT CASE q.n WHEN 20 THEN DATEADD(DAY, -3, @fin) WHEN 26 THEN DATEADD(DAY, -1, @fin) ELSE @fin END AS fin_t) f
CROSS APPLY (SELECT
    (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(q.n, '|', 101)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r_off, (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(q.n, '|', 102)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r_fc,
    (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(q.n, '|', 103)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r_fv,  (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(q.n, '|', 104)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r_ft,
    (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(q.n, '|', 105)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r_fe,  (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(q.n, '|', 106)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r_md,
    (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(q.n, '|', 107)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r_dia, (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(q.n, '|', 108)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r_mh,
    (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(q.n, '|', 109)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r_tipo,(CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(q.n, '|', 110)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r_sub,
    (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(q.n, '|', 111)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r_txt, (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(q.n, '|', 112)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r_kb,
    (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(q.n, '|', 113)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r_cm) r
CROSS APPLY (SELECT 240 + 5 * CAST(r.r_md * 264.99 AS INT) AS dur,
    DATEADD(MINUTE, CAST(r.r_dia * (CASE WHEN a.cat = 'X' THEN 33.99 ELSE 45.99 END) AS INT) * 1440 + 420 + 5 * CAST(r.r_mh * 108.99 AS INT),
            CAST('2026-10-05T00:00:00' AS DATETIME2(0))) AS m_ini) b;

-- ---------------- Lecturas destino (una por 5 min), con huecos y fin propios ----------------
CREATE TABLE #w (n INT NOT NULL, t DATETIME2(0) NOT NULL,
                 corr DECIMAL(18,6), temp DECIMAL(18,6), vib DECIMAL(18,6), volt DECIMAL(18,6), est TINYINT, rn INT NULL,
                 PRIMARY KEY (n, t));
INSERT #w (n, t, corr, temp, vib, volt, est)
SELECT c.n, tt.t,
       CAST(ROUND(CASE WHEN s.est = 1 THEN CASE WHEN s.corr * c.fcorr + 0.06 * h.h1 > 7.5 THEN 7.5 WHEN s.corr * c.fcorr + 0.06 * h.h1 < 3.0 THEN 3.0 ELSE s.corr * c.fcorr + 0.06 * h.h1 END
                    ELSE ABS(s.corr * c.fcorr) END, 3) AS DECIMAL(18,6)),
       CAST(ROUND(CASE WHEN s.est = 1 AND s.temp * c.ftemp + 0.12 * h.h2 > 64.5 THEN 64.5 ELSE s.temp * c.ftemp + 0.12 * h.h2 END, 3) AS DECIMAL(18,6)),
       CAST(ROUND(CASE WHEN s.est = 1 THEN CASE WHEN s.vib * c.fvib + 0.08 * h.h3 > 4.3 THEN 4.3 ELSE s.vib * c.fvib + 0.08 * h.h3 END
                    ELSE ABS(s.vib * c.fvib) END, 3) AS DECIMAL(18,6)),
       CAST(ROUND(CASE WHEN s.est = 1 THEN s.volt * c.fvolt + 0.3 * h.h4 ELSE ABS(s.volt * c.fvolt) END, 3) AS DECIMAL(18,6)),
       CAST(s.est AS TINYINT)
FROM #cfg c
CROSS JOIN #tt tt
CROSS APPLY (SELECT DATEDIFF(DAY, '2026-09-14', tt.t) / 7 AS w, DATEDIFF(MINUTE, @t0, tt.t) AS k) a
JOIN #pool p ON p.k = (c.c + c.paso * a.w) % 5
JOIN #src s ON s.t = DATEADD(MINUTE, c.offs, DATEADD(SECOND, DATEDIFF(SECOND, DATEADD(DAY, 7 * a.w, CAST('2026-09-14' AS DATETIME2(0))), tt.t), p.ini))
CROSS APPLY (SELECT (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(c.n, '|', a.k, '|', 1)), 1, 4) AS INT) & 0x7FFFFFFF) / 1073741823.5 - 1 AS h1, (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(c.n, '|', a.k, '|', 2)), 1, 4) AS INT) & 0x7FFFFFFF) / 1073741823.5 - 1 AS h2,
                    (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(c.n, '|', a.k, '|', 3)), 1, 4) AS INT) & 0x7FFFFFFF) / 1073741823.5 - 1 AS h3, (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(c.n, '|', a.k, '|', 4)), 1, 4) AS INT) & 0x7FFFFFFF) / 1073741823.5 - 1 AS h4) h
WHERE tt.t <= c.fin_t AND NOT (tt.t > c.m_ini AND tt.t < c.m_fin);

IF (SELECT COUNT(*) FROM #w) = 0 THROW 51014, N'No se generaron lecturas.', 1;

-- ---------------- Anomalias propias ----------------
-- 8 con rafagas dispersas (1-3 registros, 2-5 rafagas), antes o despues del mantenimiento
CREATE TABLE #b (n INT, t DATETIME2(0), largo INT, tipo INT);
INSERT #b (n, t, largo, tipo)
SELECT x.n, x.t, 1 + CAST(((CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(x.n, '|', x.k, '|', 31)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0) * 2.99 AS INT),
       CAST(((CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(x.n, '|', x.k, '|', 32)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0) * 2.99 AS INT)
FROM (SELECT w.n, w.t, DATEDIFF(MINUTE, @t0, w.t) AS k, c.kb,
             ROW_NUMBER() OVER (PARTITION BY w.n ORDER BY HASHBYTES('SHA2_256', CONCAT(w.n, '|', DATEDIFF(MINUTE, @t0, w.t), '|', 30))) AS rk
      FROM #w w JOIN #cfg c ON c.n = w.n
      WHERE c.cat = 'D' AND w.est = 1
        AND ((c.ciclo_marca = 0 AND w.t < c.m_ini) OR (c.ciclo_marca = 1 AND w.t > c.m_fin))) x
WHERE x.rk <= x.kb;

UPDATE w
SET vib  = CASE WHEN b.tipo IN (0, 2) THEN CAST(ROUND(5.0 + 3.5 * ((CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(w.n, '|', DATEDIFF(MINUTE, @t0, w.t), '|', 33)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0), 3) AS DECIMAL(18,6)) ELSE w.vib END,
    temp = CASE WHEN b.tipo IN (1, 2) THEN CAST(ROUND(68 + 17 * ((CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(w.n, '|', DATEDIFF(MINUTE, @t0, w.t), '|', 34)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0), 3) AS DECIMAL(18,6)) ELSE w.temp END
FROM #w w JOIN #b b ON b.n = w.n AND w.t >= b.t AND w.t < DATEADD(MINUTE, 5 * b.largo, b.t)
WHERE w.est = 1;

-- 4 con evento sostenido: desde la mitad de su ciclo actual, 80 % de los registros encendidos con marca (~40 % del ciclo)
UPDATE w
SET vib  = CASE WHEN w.n IN (15, 24) THEN CAST(ROUND(4.9 + 2.6 * ((CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(w.n, '|', DATEDIFF(MINUTE, @t0, w.t), '|', 41)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0), 3) AS DECIMAL(18,6)) ELSE w.vib END,
    temp = CASE WHEN w.n IN (18, 27) THEN CAST(ROUND(66 + 14 * ((CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(w.n, '|', DATEDIFF(MINUTE, @t0, w.t), '|', 42)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0), 3) AS DECIMAL(18,6)) ELSE w.temp END
FROM #w w JOIN #cfg c ON c.n = w.n
WHERE c.cat = 'X' AND w.est = 1 AND w.t >= c.x_desde
  AND (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(w.n, '|', DATEDIFF(MINUTE, @t0, w.t), '|', 40)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 < 0.8;

UPDATE w SET rn = x.rn FROM #w w JOIN (SELECT n, t, ROW_NUMBER() OVER (PARTITION BY n ORDER BY t) AS rn FROM #w) x ON x.n = w.n AND x.t = w.t;
DECLARE @nw INT = (SELECT COUNT(*) FROM #w);
PRINT 'Lecturas generadas: ' + CAST(@nw AS VARCHAR(20)) + ' registros de 5 min.';

-- ---------------- Mediciones: un CERO por transaccion ----------------
DECLARE @n INT, @total BIGINT = 0, @filas INT;
DECLARE cm CURSOR LOCAL FAST_FORWARD FOR SELECT n FROM #cfg ORDER BY n;
OPEN cm; FETCH NEXT FROM cm INTO @n;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRAN;
    INSERT dbo.Mediciones (medicion_id, variable_id, equipo_id, motor_id, sensor_id, valor, unidad,
                           event_time, received_time, provenance, calidad, modificada)
    SELECT NEWID(), v.variable_id, c.equipo_id, c.motor_id,
           CASE WHEN v.codigo = 'CORRIENTE_MOTOR' THEN c.sensor_id END, x.valor, v.unidad,
           w.t, DATEADD(SECOND, 2 + (DATEDIFF(MINUTE, @t0, w.t) / 5) % 15, w.t), 'SIMULADA', 'BUENA', 0
    FROM #w w
    JOIN #cfg c ON c.n = w.n
    CROSS APPLY (VALUES ('CORRIENTE_MOTOR', w.corr), ('TEMPERATURA_MOT', w.temp), ('VIBRACION_MOT', w.vib),
                        ('VOLTAJE_MOTOR', w.volt), ('ESTADO_MOTOR', CAST(w.est AS DECIMAL(18,6)))) x (codigo, valor)
    JOIN #var v ON v.codigo = x.codigo
    WHERE w.n = @n;
    SET @filas = @@ROWCOUNT;
    COMMIT;
    SET @total += @filas;
    PRINT 'CERO-0' + CAST(@n AS VARCHAR(3)) + ': ' + CAST(@filas AS VARCHAR(20)) + ' filas (total ' + CAST(@total AS VARCHAR(20)) + ')';
    FETCH NEXT FROM cm INTO @n;
END
CLOSE cm; DEALLOCATE cm;

-- ---------------- Intervalos de funcionamiento ----------------
;WITH isl AS (
    SELECT n, t, rn, est, rn - ROW_NUMBER() OVER (PARTITION BY n, est ORDER BY t) AS grp FROM #w),
i AS (
    SELECT n, grp, MIN(t) AS inicio, MAX(rn) AS rn_ult, MAX(t) AS t_ult FROM isl WHERE est = 1 GROUP BY n, grp)
INSERT dbo.IntervalosFuncionamiento (motor_id, equipo_id, inicio, fin, duracion_min, tipo_cierre, provenance)
SELECT c.motor_id, c.equipo_id, i.inicio, f.fin, CASE WHEN f.fin IS NULL THEN NULL ELSE DATEDIFF(MINUTE, i.inicio, f.fin) END, f.tipo, 'SIMULADA'
FROM i
JOIN #cfg c ON c.n = i.n
LEFT JOIN #w nx ON nx.n = i.n AND nx.rn = i.rn_ult + 1
CROSS APPLY (SELECT CASE WHEN nx.t IS NULL THEN NULL WHEN DATEDIFF(MINUTE, i.t_ult, nx.t) > 30 THEN i.t_ult ELSE nx.t END AS fin,
                    CASE WHEN nx.t IS NULL THEN NULL WHEN DATEDIFF(MINUTE, i.t_ult, nx.t) > 30 THEN 'MANTENIMIENTO' ELSE 'PARADA_NORMAL' END AS tipo) f
WHERE f.fin IS NULL OR f.fin > i.inicio;
PRINT 'Intervalos de funcionamiento: ' + CAST(@@ROWCOUNT AS VARCHAR(20));

-- ---------------- Un mantenimiento por CERO y sus dos ciclos ----------------
INSERT dbo.IntervencionesMantenimiento
    (intervencion_id, equipo_id, motor_id, tipo_mantenimiento, subtipo, fecha_inicio, fecha_fin,
     registrado_por, motivo, hallazgos, acciones, reinicia_ciclo, fecha_corte_ciclo, es_retroactivo)
SELECT c.inter_id, c.equipo_id, c.motor_id, c.tipo, c.subtipo, c.m_ini, c.m_fin,
       CASE c.tipo WHEN 'MECANICO' THEN @tec_mec ELSE @tec_ele END,
       CASE c.tipo WHEN 'MECANICO' THEN CHOOSE(c.txt + 1, N'Lubricación de rodamientos y limpieza de ventilación', N'Cambio de rodamiento por vibración', N'Alineación del acople y revisión de bases')
                   ELSE CHOOSE(c.txt + 1, N'Revisión de protecciones eléctricas y tablero', N'Reapriete de conexiones y termografía', N'Calibración del relé térmico') END,
       CASE c.tipo WHEN 'MECANICO' THEN CHOOSE(c.txt + 1, N'SEED: Rodamientos en buen estado.', N'SEED: Rodamiento trasero con desgaste.', N'SEED: Desalineación leve del acople.')
                   ELSE CHOOSE(c.txt + 1, N'SEED: Protecciones calibradas; sin hallazgos críticos.', N'SEED: Conexiones flojas en bornes del motor.', N'SEED: Relé térmico descalibrado.') END,
       CASE c.tipo WHEN 'MECANICO' THEN CHOOSE(c.txt + 1, N'Lubricación y limpieza; prueba en vacío.', N'Cambio de rodamiento y prueba de vibración.', N'Alineación láser y reapriete de bases.')
                   ELSE CHOOSE(c.txt + 1, N'Verificación de protecciones y reapriete del tablero.', N'Reapriete y termografía de conexiones.', N'Calibración y prueba de disparo.') END,
       1, c.m_fin, 0
FROM #cfg c;

INSERT dbo.ContadoresCicloMotor (motor_id, equipo_id, ciclo_numero, inicio_ciclo, fin_ciclo, horas_acumuladas, motivo_inicio, reiniciado_por, activo)
SELECT c.motor_id, c.equipo_id, 1, @t0, c.m_ini,
       CAST((SELECT COUNT(*) FROM #w w WHERE w.n = c.n AND w.est = 1 AND w.t <= c.m_ini) * 5.0 / 60 AS DECIMAL(12,4)),
       N'SEED: Inicio del período de mediciones', NULL, 0
FROM #cfg c
UNION ALL
SELECT c.motor_id, c.equipo_id, 2, c.m_fin, NULL,
       CAST((SELECT COUNT(*) FROM #w w WHERE w.n = c.n AND w.est = 1 AND w.t >= c.m_fin) * 5.0 / 60 AS DECIMAL(12,4)),
       N'SEED: Reinicio tras mantenimiento ' + LOWER(c.tipo) + N' ' + LOWER(c.subtipo) + N' del ' + CONVERT(NVARCHAR(10), c.m_ini, 23),
       c.inter_id, 1
FROM #cfg c;

INSERT dbo.Auditoria (usuario_id, username, accion, entidad, resultado, contexto_bd, detalle)
VALUES (NULL, LEFT(ORIGINAL_LOGIN(), 50), 'SEED_MEDICIONES', 'Mediciones', 'EXITO', 'DEMO',
        N'06_demo_mediciones_ceros.sql: CERO-012..029 ' + CONVERT(NVARCHAR(19), @t0, 120) + N' a ' + CONVERT(NVARCHAR(19), @fin, 120)
        + N' UTC, ' + CAST(@total AS NVARCHAR(20)) + N' mediciones, 18 mantenimientos.');

-- ---------------- Cache de estados ----------------
-- sp_vx_estados_recalcular crea su propia #b: la de esta semilla debe borrarse antes
-- o el procedimiento la usaria y fallaria ("Invalid column name 'fin'").
DROP TABLE IF EXISTS #b;
DECLARE @eqid UNIQUEIDENTIFIER;
DECLARE ce CURSOR LOCAL FAST_FORWARD FOR SELECT equipo_id FROM #cfg ORDER BY n;
OPEN ce; FETCH NEXT FROM ce INTO @eqid;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_estados_recalcular @equipo_id = @eqid, @completo = 1;
    FETCH NEXT FROM ce INTO @eqid;
END
CLOSE ce; DEALLOCATE ce;

PRINT 'Listo: ' + CAST(@total AS VARCHAR(20)) + ' mediciones insertadas. Siguiente: database/scripts/99_verificar_integridad_variables.sql';

-- Resumen por CERO
SELECT 'CERO-0' + CAST(c.n AS VARCHAR(3)) AS cero, c.cat, c.m_ini AS mant_inicio, c.m_fin AS mant_fin,
       DATEDIFF(MINUTE, c.m_ini, c.m_fin) / 60.0 AS mant_horas, c.tipo, c.subtipo,
       (SELECT MAX(t) FROM #w w WHERE w.n = c.n) AS ultimo_registro
FROM #cfg c ORDER BY c.n;
GO
