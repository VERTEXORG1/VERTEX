:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V055__v2_motor_inversor_y_piezas.sql   (F07, esquema nuevo v2: dos columnas que faltaban)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V055__v2_motor_inversor_y_piezas.sql
-- Requiere V051 (v2.Motores, v2.AsignacionesEquipo, v2.MovimientosEquipo, MapaLlaves 'Motor' y 'MovimientoEquipo') y V052
-- (v2.LecturasNodo5min, v2.LecturasInversor5min, MapaLlaves 'Nodo').
-- La primera linea (:on error exit) es de sqlcmd: si un lote falla, no corre el siguiente (etapas A1, A2, B, C).
-- NO borra ni altera nada de dbo.
--
-- D1. v2.MovimientosEquipo.motor_id smallint NULL (FK a v2.Motores, creada al final con WITH CHECK) = motor conectado al inversor en ese tramo.
--     CASE DE FILAS: cada MovimientosEquipo con tabla_vieja = 'TomaInversorHistorial' tiene su fila en v2.MapaLlaves (entidad 'MovimientoEquipo',
--     guid_viejo = historial_id, num_nuevo = movimiento_num); de ahi se llega a dbo.TomaInversorHistorial.motor_id (guid) y se traduce por
--     v2.MapaLlaves (entidad 'Motor', guid_viejo -> num_nuevo). Las 59 filas de UbicacionesActivo no llevan inversor y quedan NULL (no aplica).
--     Las filas con motor_id viejo NULL que SI tienen movimiento (hoy 0: los 76 NULL de los 314 son los que V051 excluyo por equipo_id NULL) se
--     resuelven con la misma regla general de V052 (lineas ~408-437): en CERO doble con marcha, mayor corriente = bomba (funcion 1) y el otro =
--     agitador; sin marcha = funcion del siguiente tramo del mismo inversor que tenga motor; equipo de una sola funcion = esa funcion. Con la
--     funcion, el motor es el de v2.AsignacionesEquipo (motor del equipo con esa funcion, vigente en el tramo). Lo que no se resuelve queda NULL
--     y se informa por RAISERROR.
--     COMPROBACION: la funcion del motor de cada movimiento (v2.Motores.funcion_motor_id) frente a la funcion de la sonda que V052 puso en
--     v2.LecturasInversor5min para ese inversor y tramo (v2.AsignacionesEquipo.funcion_motor_id de la sonda): se cuentan las discrepancias y se informan.
-- D2. v2.LecturasNodo5min.piezas int NULL (piezas por ventana de 5 min; NULL = la caja no tiene sensor) y obs_suma_ms int NULL (ms de obstruccion
--     de la ventana). Se llenan con UPDATE desde dbo.LecturasPiezasNodo (nodo_num -> caja_num por MapaLlaves 'Nodo'; mismo instante), por lotes de
--     10 dias, cada uno en su transaccion y reanudable. Conteo final: filas con piezas = filas del origen (173.490) y sumas iguales.
--
-- IDEMPOTENTE: las columnas se agregan solo si faltan; los UPDATE solo tocan filas distintas del origen; la FK solo si falta.
-- No inserta en schema_migrations (lo decide A al cerrar el bloque v2).
--
-- REVERSA (en este orden):
--   ALTER TABLE v2.MovimientosEquipo DROP CONSTRAINT FK_v2_Mov_motor; ALTER TABLE v2.MovimientosEquipo DROP COLUMN motor_id;
--   ALTER TABLE v2.LecturasNodo5min DROP COLUMN piezas, obs_suma_ms;
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V055: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

-- ---------- A1. Columnas (lote aparte: el siguiente las usa) ----------
IF OBJECT_ID(N'v2.MovimientosEquipo', N'U') IS NULL OR OBJECT_ID(N'v2.LecturasNodo5min', N'U') IS NULL
    THROW 55001, N'V055: faltan v2.MovimientosEquipo o v2.LecturasNodo5min (aplicar V051 y V052 antes).', 1;
IF COL_LENGTH(N'v2.MovimientosEquipo', N'motor_id') IS NULL
    ALTER TABLE v2.MovimientosEquipo ADD motor_id smallint NULL;
IF COL_LENGTH(N'v2.LecturasNodo5min', N'piezas') IS NULL
    ALTER TABLE v2.LecturasNodo5min ADD piezas int NULL;
IF COL_LENGTH(N'v2.LecturasNodo5min', N'obs_suma_ms') IS NULL
    ALTER TABLE v2.LecturasNodo5min ADD obs_suma_ms int NULL;
GO

-- ---------- A2. D1: motor de cada movimiento (una transaccion) ----------
DECLARE @n int, @msg nvarchar(2000), @sin_motor int, @resueltas int, @quedan int, @disc int, @lect int, @movs int;

-- Comprobaciones previas
SELECT @n = COUNT(*) FROM v2.MovimientosEquipo v
WHERE v.inversor_num IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves k WHERE k.entidad = N'MovimientoEquipo' AND k.tabla_vieja = N'TomaInversorHistorial' AND k.num_nuevo = v.movimiento_num);
IF @n > 0
BEGIN
    SET @msg = CONCAT(N'V055: ', @n, N' movimientos con inversor sin fila en MapaLlaves (MovimientoEquipo / TomaInversorHistorial).');
    THROW 55002, @msg, 1;
END;

SELECT @n = COUNT(*)
FROM v2.MapaLlaves k
JOIN dbo.TomaInversorHistorial h ON h.historial_id = k.guid_viejo
WHERE k.entidad = N'MovimientoEquipo' AND k.tabla_vieja = N'TomaInversorHistorial' AND h.motor_id IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves mm JOIN v2.Motores mo ON mo.motor_id = mm.num_nuevo
                  WHERE mm.entidad = N'Motor' AND mm.guid_viejo = h.motor_id);
IF @n > 0
BEGIN
    SET @msg = CONCAT(N'V055: ', @n, N' historiales con motor_id viejo sin traduccion a v2.Motores (MapaLlaves Motor).');
    THROW 55003, @msg, 1;
END;

CREATE TABLE #pend (
    movimiento_num int NOT NULL PRIMARY KEY, equipo_num smallint NOT NULL, inversor_num smallint NOT NULL,
    ini datetime2(7) NOT NULL, fin datetime2(7) NOT NULL,
    multi bit NOT NULL, funcion smallint NULL,
    marcha int NULL, corr float NULL, par_n int NULL, par_marcha int NULL);

BEGIN TRY
    BEGIN TRAN;

    -- 1. Traduccion directa: motor del historial viejo -> motor_id nuevo (solo filas sin motor_id: reanudable)
    UPDATE v SET motor_id = CAST(mm.num_nuevo AS smallint)
    FROM v2.MovimientosEquipo v
    JOIN v2.MapaLlaves k  ON k.entidad = N'MovimientoEquipo' AND k.tabla_vieja = N'TomaInversorHistorial' AND k.num_nuevo = v.movimiento_num
    JOIN dbo.TomaInversorHistorial h ON h.historial_id = k.guid_viejo
    JOIN v2.MapaLlaves mm ON mm.entidad = N'Motor' AND mm.guid_viejo = h.motor_id
    WHERE v.motor_id IS NULL;
    SET @resueltas = @@ROWCOUNT;

    -- 2. Movimientos con inversor y sin motor: regla general de V052 (equipo de una funcion, o CERO doble por corriente / siguiente tramo)
    INSERT #pend (movimiento_num, equipo_num, inversor_num, ini, fin, multi)
    SELECT v.movimiento_num, v.equipo_num, v.inversor_num, v.desde, ISNULL(v.hasta, CAST('9999-12-31' AS datetime2(7))),
           CASE WHEN (SELECT COUNT(DISTINCT a.funcion_motor_id) FROM v2.AsignacionesEquipo a
                      WHERE a.equipo_num = v.equipo_num AND a.motor_id IS NOT NULL) > 1 THEN 1 ELSE 0 END
    FROM v2.MovimientosEquipo v
    WHERE v.inversor_num IS NOT NULL AND v.motor_id IS NULL;
    SELECT @sin_motor = COUNT(*) FROM #pend;

    IF @sin_motor > 0
    BEGIN
        -- equipo de una sola funcion: esa funcion
        UPDATE p SET funcion = (SELECT MIN(a.funcion_motor_id) FROM v2.AsignacionesEquipo a WHERE a.equipo_num = p.equipo_num AND a.motor_id IS NOT NULL)
        FROM #pend p WHERE p.multi = 0;

        -- marcha y corriente media del tramo, y el par (otro inversor del mismo equipo, tambien sin motor, que se solapa)
        UPDATE p SET marcha = s.marcha, corr = s.corr
        FROM #pend p
        CROSS APPLY (SELECT ISNULL(SUM(CAST(l.seg_marcha AS int)), 0) AS marcha, AVG(CAST(l.corr_prom_ca AS float)) AS corr
                     FROM v2.LecturasInversor5min l
                     WHERE l.inversor_num = p.inversor_num AND l.instante >= p.ini AND l.instante < p.fin) s
        WHERE p.multi = 1;
        UPDATE p SET par_n = (SELECT COUNT(*) FROM #pend o WHERE o.equipo_num = p.equipo_num AND o.inversor_num <> p.inversor_num AND o.ini < p.fin AND p.ini < o.fin),
                     par_marcha = (SELECT ISNULL(SUM(o.marcha), 0) FROM #pend o WHERE o.equipo_num = p.equipo_num AND o.inversor_num <> p.inversor_num AND o.ini < p.fin AND p.ini < o.fin)
        FROM #pend p WHERE p.multi = 1;

        -- a) con marcha en el par: mayor corriente media = bomba (1), menor = agitador (2)
        UPDATE p SET funcion = CASE WHEN p.corr > o.corr THEN 1 ELSE 2 END
        FROM #pend p
        CROSS APPLY (SELECT TOP (1) x.corr FROM #pend x
                     WHERE x.equipo_num = p.equipo_num AND x.inversor_num <> p.inversor_num AND x.ini < p.fin AND p.ini < x.fin ORDER BY x.ini) o
        WHERE p.multi = 1 AND p.par_n = 1 AND p.marcha + p.par_marcha > 0 AND p.corr IS NOT NULL AND o.corr IS NOT NULL AND p.corr <> o.corr;

        -- b) sin marcha: funcion del siguiente tramo del mismo inversor que tenga motor
        UPDATE p SET funcion = (SELECT TOP (1) mo.funcion_motor_id
                                FROM v2.MovimientosEquipo m2
                                JOIN v2.Motores mo ON mo.motor_id = m2.motor_id
                                WHERE m2.inversor_num = p.inversor_num AND m2.motor_id IS NOT NULL AND m2.desde >= p.fin
                                ORDER BY m2.desde)
        FROM #pend p
        WHERE p.multi = 1 AND p.funcion IS NULL AND p.marcha + ISNULL(p.par_marcha, 0) = 0;

        -- motor del equipo con esa funcion, vigente en el tramo
        UPDATE v SET motor_id = m.motor_id
        FROM v2.MovimientosEquipo v
        JOIN #pend p ON p.movimiento_num = v.movimiento_num
        CROSS APPLY (SELECT TOP (1) CAST(a.motor_id AS smallint) AS motor_id
                     FROM v2.AsignacionesEquipo a
                     WHERE a.equipo_num = p.equipo_num AND a.motor_id IS NOT NULL AND a.funcion_motor_id = p.funcion
                       AND a.desde < p.fin AND (a.hasta IS NULL OR a.hasta > p.ini)
                     ORDER BY a.desde DESC) m
        WHERE p.funcion IS NOT NULL;
    END;

    SELECT @quedan = COUNT(*) FROM v2.MovimientosEquipo WHERE inversor_num IS NOT NULL AND motor_id IS NULL;
    COMMIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;

SET @msg = CONCAT(N'V055 A2: motor_id traducido del historial viejo en ', @resueltas, N' movimientos; con inversor y sin motor tras la traduccion: ', @sin_motor,
                  N' (resueltos por la regla V052: ', @sin_motor - @quedan, N'); quedan NULL con inversor: ', @quedan, N'.');
RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
IF @quedan > 0
BEGIN
    DECLARE @lista nvarchar(1500) = N'';
    SELECT TOP (15) @lista = @lista + CONCAT(N'[mov ', movimiento_num, N' equipo ', equipo_num, N' inversor ', inversor_num, N' ', CONVERT(varchar(16), desde, 120), N'] ')
    FROM v2.MovimientosEquipo WHERE inversor_num IS NOT NULL AND motor_id IS NULL ORDER BY movimiento_num;
    SET @msg = CONCAT(N'V055 A2: movimientos sin motor (hasta 15): ', @lista);
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
END;

-- Comprobacion: la funcion del motor del movimiento = la de la sonda que V052 puso en las lecturas de ese inversor y tramo
SELECT @disc = SUM(CASE WHEN a.funcion_motor_id <> mo.funcion_motor_id THEN 1 ELSE 0 END),
       @lect = COUNT(*),
       @movs = COUNT(DISTINCT CASE WHEN a.funcion_motor_id <> mo.funcion_motor_id THEN v.movimiento_num END)
FROM v2.MovimientosEquipo v
JOIN v2.Motores mo ON mo.motor_id = v.motor_id
JOIN v2.LecturasInversor5min l ON l.inversor_num = v.inversor_num AND l.instante >= v.desde AND (v.hasta IS NULL OR l.instante < v.hasta)
                              AND l.sonda_id IS NOT NULL
JOIN v2.AsignacionesEquipo a ON a.sonda_id = l.sonda_id AND a.equipo_num = v.equipo_num AND a.desde <= l.instante AND (a.hasta IS NULL OR l.instante < a.hasta)
WHERE v.motor_id IS NOT NULL;
SET @msg = CONCAT(N'V055 A2: comprobacion funcion motor vs sonda: ', @lect, N' lecturas con sonda comparadas, ', ISNULL(@disc, 0), N' discrepancias en ', @movs, N' movimientos.');
RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
DROP TABLE #pend;
GO

-- ---------- B. D2: piezas y obs_suma_ms por lotes de 10 dias (cada uno su transaccion, TRY/CATCH, reanudable) ----------
DECLARE @a datetime2(0), @b datetime2(0), @fin datetime2(0), @ex int, @ya int, @rc int, @err nvarchar(2000), @lotes int = 0;

SELECT n.nodo_num, m.num_nuevo AS caja_num INTO #mNodo
FROM dbo.Nodos n JOIN v2.MapaLlaves m ON m.entidad = N'Nodo' AND m.guid_viejo = n.nodo_id;
CREATE UNIQUE CLUSTERED INDEX ix_mNodo ON #mNodo (nodo_num);

-- Origen traducido: nodo_num sin caja = error (las cajas con sensor existen en v2)
IF EXISTS (SELECT 1 FROM dbo.LecturasPiezasNodo p WHERE NOT EXISTS (SELECT 1 FROM #mNodo n WHERE n.nodo_num = p.nodo_num))
    THROW 55010, N'V055: LecturasPiezasNodo con nodo_num sin caja en MapaLlaves (Nodo).', 1;

SELECT @a = MIN(CAST(instante AS datetime2(0))), @fin = MAX(CAST(instante AS datetime2(0))) FROM dbo.LecturasPiezasNodo;
SET @a = CAST(CAST(@a AS date) AS datetime2(0));

WHILE @a <= @fin
BEGIN
    SET @b = DATEADD(DAY, 10, @a);
    BEGIN TRY
        -- filas del origen del lote que casan con una ventana de v2 y aun no estan iguales
        SELECT @ex = COUNT(*)
        FROM dbo.LecturasPiezasNodo p
        JOIN #mNodo n ON n.nodo_num = p.nodo_num
        JOIN v2.LecturasNodo5min v ON v.caja_num = n.caja_num AND v.instante = p.instante
        WHERE p.instante >= @a AND p.instante < @b
          AND (v.piezas IS NULL OR v.piezas <> p.piezas OR ISNULL(v.obs_suma_ms, -1) <> ISNULL(p.obs_suma_ms, -1));
        IF @ex > 0
        BEGIN
            BEGIN TRAN;
            UPDATE v SET piezas = p.piezas, obs_suma_ms = p.obs_suma_ms
            FROM dbo.LecturasPiezasNodo p
            JOIN #mNodo n ON n.nodo_num = p.nodo_num
            JOIN v2.LecturasNodo5min v ON v.caja_num = n.caja_num AND v.instante = p.instante
            WHERE p.instante >= @a AND p.instante < @b
              AND (v.piezas IS NULL OR v.piezas <> p.piezas OR ISNULL(v.obs_suma_ms, -1) <> ISNULL(p.obs_suma_ms, -1));
            SET @rc = @@ROWCOUNT;
            IF @rc <> @ex THROW 55011, N'V055: lote de piezas con filas distintas de las esperadas.', 1;
            COMMIT;
            SET @lotes = @lotes + 1;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @err = CONCAT(N'V055 lote de piezas ', CONVERT(varchar(19), @a, 120), N' a ', CONVERT(varchar(19), @b, 120), N': ', ERROR_MESSAGE());
        THROW 55012, @err, 1;
    END CATCH;
    SET @a = @b;
END;
SET @err = CONCAT(N'V055 B: lotes de piezas aplicados en esta corrida: ', @lotes, N'.');
RAISERROR(N'%s', 0, 1, @err) WITH NOWAIT;
DROP TABLE #mNodo;
GO

-- ---------- C. FK de motor_id y conteos origen = destino ----------
DECLARE @n int, @msg nvarchar(2000), @o_cnt int, @o_pz bigint, @o_obs bigint, @d_cnt int, @d_pz bigint, @d_obs bigint, @sinc int;

SELECT @n = COUNT(*) FROM v2.MovimientosEquipo v
WHERE v.motor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Motores m WHERE m.motor_id = v.motor_id);
IF @n > 0
BEGIN
    SET @msg = CONCAT(N'V055: ', @n, N' MovimientosEquipo.motor_id sin motor en v2.Motores.');
    THROW 55020, @msg, 1;
END;
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = N'FK_v2_Mov_motor' AND parent_object_id = OBJECT_ID(N'v2.MovimientosEquipo'))
    ALTER TABLE v2.MovimientosEquipo WITH CHECK ADD CONSTRAINT FK_v2_Mov_motor FOREIGN KEY (motor_id) REFERENCES v2.Motores (motor_id);

SELECT @o_cnt = COUNT(*), @o_pz = SUM(CAST(piezas AS bigint)), @o_obs = SUM(CAST(obs_suma_ms AS bigint)) FROM dbo.LecturasPiezasNodo;
SELECT @d_cnt = COUNT(*), @d_pz = SUM(CAST(piezas AS bigint)), @d_obs = SUM(CAST(obs_suma_ms AS bigint)) FROM v2.LecturasNodo5min WHERE piezas IS NOT NULL;
SELECT @sinc = COUNT(*) FROM dbo.LecturasPiezasNodo p
JOIN dbo.Nodos nd ON nd.nodo_num = p.nodo_num
JOIN v2.MapaLlaves m ON m.entidad = N'Nodo' AND m.guid_viejo = nd.nodo_id
WHERE NOT EXISTS (SELECT 1 FROM v2.LecturasNodo5min v WHERE v.caja_num = m.num_nuevo AND v.instante = p.instante);
IF @sinc > 0
BEGIN
    SET @msg = CONCAT(N'V055: ', @sinc, N' filas de LecturasPiezasNodo sin ventana en v2.LecturasNodo5min.');
    THROW 55021, @msg, 1;
END;
IF @o_cnt <> @d_cnt OR ISNULL(@o_pz, 0) <> ISNULL(@d_pz, 0) OR ISNULL(@o_obs, 0) <> ISNULL(@d_obs, 0)
BEGIN
    SET @msg = CONCAT(N'V055: piezas origen ', @o_cnt, N' filas / ', @o_pz, N' piezas / ', @o_obs, N' ms; destino ', @d_cnt, N' / ', @d_pz, N' / ', @d_obs, N'.');
    THROW 55022, @msg, 1;
END;

SET @msg = CONCAT(N'V055 OK. MovimientosEquipo con motor_id: ', (SELECT COUNT(*) FROM v2.MovimientosEquipo WHERE motor_id IS NOT NULL),
    N' de ', (SELECT COUNT(*) FROM v2.MovimientosEquipo WHERE inversor_num IS NOT NULL), N' con inversor (NULL con inversor: ',
    (SELECT COUNT(*) FROM v2.MovimientosEquipo WHERE inversor_num IS NOT NULL AND motor_id IS NULL), N'). LecturasNodo5min con piezas: ', @d_cnt,
    N' = origen ', @o_cnt, N'; suma de piezas ', @d_pz, N'; obs_suma_ms ', @d_obs, N'.');
RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
GO
SET NOEXEC OFF;
GO
