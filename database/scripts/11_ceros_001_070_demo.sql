SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- 11_ceros_001_070_demo.sql
-- *** DATOS SOLO DE PRUEBA *** (F04). Nunca en VERTEX_REAL.
-- Completa la planta de demostracion hasta 70 CEROS (CERO-001 a CERO-070) con los 50 que
-- faltan: CERO-001..009 y CERO-030..070. NO mueve ni toca los 20 existentes (CERO-010..029;
-- CERO-011 conserva sus lecturas reales).
--
-- Reparto (azar FIJO: lista mezclada una vez con semilla 20261130 y escrita abajo, no se
-- recalcula en cada corrida). Cada linea queda con exactamente 10 CEROS:
--   Linea 1 (+5): 008 035 056 067 068           (ya tenia 010 011 012 013 014)
--   Linea 2 (+7): 030 032 038 041 052 054 070   (ya tenia 015 016 017)
--   Linea 3 (+7): 002 044 048 050 051 055 063   (ya tenia 018 019 020)
--   Linea 4 (+7): 003 033 057 059 060 062 065   (ya tenia 021 022 023)
--   Linea 5 (+7): 005 037 039 046 047 049 053   (ya tenia 024 025 026)
--   Linea 6 (+7): 001 007 034 036 045 064 066   (ya tenia 027 028 029)
--   DISPONIBLES (10, sin toma/caja/linea; banco de mecanicos):
--                 004 006 009 031 040 042 043 058 061 069
--
-- Como se representa un CERO "disponible" en el modelo: es un dbo.EquiposCero activo SIN fila
-- vigente (hasta IS NULL) en dbo.TomaInversorHistorial. La linea y la caja de un CERO salen de
-- esa fila (toma -> caja -> linea); EquiposCero.linea_id es NULL en todos. Un CERO disponible
-- tiene motor, sensor y mediciones como cualquier otro.
--
-- Que hace (todo por conjuntos o por los sp_vx_*, re-ejecutable, no duplica):
--  1) Crea el CERO (mismos datos tecnicos que los demas: tipo/perfil/area de CERO-010,
--     'SN-CERO-nnn-2019', fabricante, modelo, anio), su motor MOT-CEROnnn-001, su historial de
--     motor desde 2026-09-20 y su sensor de corriente SEN-CORR-CEROnnn-M1.
--  2) Coloca los 40 de linea en tomas libres de cajas ACTIVAS con nodo de su linea (en orden de
--     caja y toma). Si a una linea le faltan tomas libres, activa la siguiente caja de esa linea
--     (nodo ficticio FACE0000LLPP + 2 inversores ficticios GA500, como 04b_demo_cajas.sql).
--     En la demo actual se activan L3-C04, L3-C05 y L6-C05. Los 10 disponibles no se colocan.
--  3) Mediciones: copia, CERO por CERO (una transaccion cada uno), las de un CERO demo fuente
--     (rota entre CERO-012..029 menos 020 y 026, que estan "desconectados" al final), con
--     desfase de 0 a 20 min hacia atras (multiplo de 5), factores propios por CERO (corriente y
--     vibracion +-3 %, temperatura -3..0 % solo en lecturas normales, voltaje +-1 %) para que no
--     sean identicas. Se conservan: la cadencia de 5 min, el periodo (desde 2026-09-20 00:00),
--     el ESTADO_MOTOR, las lecturas por encima de umbral (EVENTO) y el hueco de mantenimiento.
--     Tambien copia, desfasados, el mantenimiento 'SEED:', los 2 ciclos y los intervalos de
--     funcionamiento de la fuente.
--  4) Recalcula la cache de estados de los 50 (sp_vx_estados_recalcular) y deja una fila en Auditoria.
--
-- Requiere antes: V008-V013, 04b_demo_cajas.sql, 05_demo_planta_ceros.sql y 06_demo_mediciones_ceros.sql.
-- Solo VERTEX_DEMO (o su copia de pruebas VERTEX_PRUEBA_P2). Respaldar antes: cambia tablas.
-- La base debe estar en recuperacion SIMPLE (o hacer respaldos del log): se insertan ~5 millones de filas.
-- Ejecutar con una cuenta con escritura (hace falta -I por los indices de Mediciones):
--   sqlcmd -b -I -f 65001 -d VERTEX_DEMO -i 11_ceros_001_070_demo.sql
-- Para quitarlo: borrar por lotes las Mediciones, IntervalosFuncionamiento, ContadoresCicloMotor,
--   IntervencionesMantenimiento, EstadoCalculo/EstadoRegistros/EstadoTramos y Sensores/
--   EquipoMotorHistorial/Motores/EquiposCero de esos 50 CEROS (dejando antes sus tomas sin CERO con
--   sp_vx_inversor_asignar_toma y @cero_codigo NULL), o restaurar el respaldo previo.
-- ============================================================

SET NOCOUNT ON;
GO

IF DB_NAME() NOT IN ('VERTEX_DEMO', 'VERTEX_PRUEBA_P2')
    RAISERROR (N'Estos datos de prueba solo se aplican en VERTEX_DEMO (o VERTEX_PRUEBA_P2).', 20, 1) WITH LOG;
GO

SET XACT_ABORT ON;

-- ---------------- Plan fijo: CERO -> linea (NULL = disponible) ----------------
CREATE TABLE #plan (n INT PRIMARY KEY, linea TINYINT NULL);
INSERT #plan (n, linea) VALUES
 (8,1),(35,1),(56,1),(67,1),(68,1),
 (30,2),(32,2),(38,2),(41,2),(52,2),(54,2),(70,2),
 (2,3),(44,3),(48,3),(50,3),(51,3),(55,3),(63,3),
 (3,4),(33,4),(57,4),(59,4),(60,4),(62,4),(65,4),
 (5,5),(37,5),(39,5),(46,5),(47,5),(49,5),(53,5),
 (1,6),(7,6),(34,6),(36,6),(45,6),(64,6),(66,6),
 (4,NULL),(6,NULL),(9,NULL),(31,NULL),(40,NULL),(42,NULL),(43,NULL),(58,NULL),(61,NULL),(69,NULL);
IF (SELECT COUNT(*) FROM #plan) <> 50 THROW 51020, N'El plan debe tener 50 CEROS.', 1;

DECLARE @admin UNIQUEIDENTIFIER = COALESCE(
    (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin.vertex' AND activo = 1),
    (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin.demo'   AND activo = 1));
IF @admin IS NULL THROW 51002, N'Falta el administrador (admin.vertex o admin.demo).', 1;

-- Plantilla: CERO-010 (igual que 05_demo_planta_ceros.sql)
DECLARE @tipo UNIQUEIDENTIFIER, @perfil UNIQUEIDENTIFIER, @area UNIQUEIDENTIFIER, @linea_id UNIQUEIDENTIFIER,
        @fab NVARCHAR(200), @mod NVARCHAR(200), @anio SMALLINT;
SELECT @tipo = tipo_equipo_id, @perfil = perfil_id, @area = area_id, @linea_id = linea_id,
       @fab = fabricante, @mod = modelo, @anio = año_fabricacion
FROM dbo.EquiposCero WHERE codigo = 'CERO-010';
IF @area IS NULL THROW 51003, N'Falta CERO-010 (plantilla).', 1;

DECLARE @mfab NVARCHAR(200), @mmod NVARCHAR(200), @mkw DECIMAL(5,3), @mrpm DECIMAL(7,2);
SELECT @mfab = fabricante, @mmod = modelo, @mkw = potencia_kw, @mrpm = rpm_nominal FROM dbo.Motores WHERE codigo = 'MOT-CERO010-001';
DECLARE @disp UNIQUEIDENTIFIER = (SELECT dispositivo_id FROM dbo.Dispositivos WHERE codigo = 'SIM-CERO010');
DECLARE @var_corr UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Sensores WHERE codigo = 'SEN-CORR-CERO010-M2');

DECLARE @n INT, @linea TINYINT, @cod VARCHAR(30), @mot VARCHAR(30), @sen VARCHAR(50), @eq UNIQUEIDENTIFIER, @mid UNIQUEIDENTIFIER;
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT n, linea FROM #plan ORDER BY n;
OPEN c; FETCH NEXT FROM c INTO @n, @linea;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @cod = 'CERO-' + RIGHT('000' + CAST(@n AS VARCHAR(3)), 3);
    SET @mot = 'MOT-CERO' + RIGHT('000' + CAST(@n AS VARCHAR(3)), 3) + '-001';
    SET @sen = 'SEN-CORR-CERO' + RIGHT('000' + CAST(@n AS VARCHAR(3)), 3) + '-M1';

    IF NOT EXISTS (SELECT 1 FROM dbo.EquiposCero WHERE codigo = @cod)
        INSERT dbo.EquiposCero (equipo_id, codigo, nombre, descripcion, tipo_equipo_id, perfil_id, area_id, linea_id,
                                num_serie, fabricante, modelo, año_fabricacion, activo)
        VALUES (NEWID(), @cod,
                CASE WHEN @linea IS NULL THEN N'Aplicador CERO - Esmaltado (' + @cod + N')'
                     ELSE N'Aplicador CERO Línea ' + CAST(@linea AS NVARCHAR(2)) + N' - Esmaltado (' + @cod + N')' END,
                N'Equipo CERO de prueba (datos de demostración)', @tipo, @perfil, @area, @linea_id,
                'SN-' + @cod + '-2019', @fab, @mod, @anio, 1);
    SET @eq = (SELECT equipo_id FROM dbo.EquiposCero WHERE codigo = @cod);

    IF NOT EXISTS (SELECT 1 FROM dbo.Motores WHERE codigo = @mot)
        INSERT dbo.Motores (motor_id, codigo, nombre, descripcion, fabricante, modelo, potencia_kw, rpm_nominal, activo)
        VALUES (NEWID(), @mot, N'Motor Principal ' + @cod, N'Motor de prueba de ' + @cod, @mfab, @mmod, @mkw, @mrpm, 1);
    SET @mid = (SELECT motor_id FROM dbo.Motores WHERE codigo = @mot);

    IF NOT EXISTS (SELECT 1 FROM dbo.EquipoMotorHistorial WHERE equipo_id = @eq AND motor_id = @mid)
        INSERT dbo.EquipoMotorHistorial (historial_id, equipo_id, motor_id, fecha_inicio, fecha_fin, motivo, registrado_por)
        VALUES (NEWID(), @eq, @mid, '2026-09-20T00:00:00', NULL, N'Motor instalado (datos de prueba)', NULL);

    IF NOT EXISTS (SELECT 1 FROM dbo.Sensores WHERE codigo = @sen)
        INSERT dbo.Sensores (sensor_id, dispositivo_id, variable_id, equipo_id, motor_id, codigo, nombre, activo)
        VALUES (NEWID(), @disp, @var_corr, @eq, @mid, @sen, N'Sensor corriente motor ' + @cod, 1);

    FETCH NEXT FROM c INTO @n, @linea;
END
CLOSE c; DEALLOCATE c;
PRINT 'CEROS, motores y sensores listos.';
GO

-- ---------------- Colocacion en tomas (solo los 40 con linea) ----------------
DECLARE @admin UNIQUEIDENTIFIER = COALESCE(
    (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin.vertex' AND activo = 1),
    (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin.demo'   AND activo = 1));
DECLARE @m NVARCHAR(300) = N'DATOS DE PRUEBA';
DECLARE @l TINYINT, @need INT, @libres INT, @pos TINYINT, @caja VARCHAR(8), @mac VARCHAR(12), @t TINYINT, @serie VARCHAR(50), @ub NVARCHAR(200), @nom NVARCHAR(100), @ob NVARCHAR(500) = N'Caja de prueba (semilla)';

CREATE TABLE #libres (rn INT PRIMARY KEY, caja VARCHAR(8), toma TINYINT, serie VARCHAR(50));
CREATE TABLE #pend   (rn INT PRIMARY KEY, cero VARCHAR(30));

DECLARE @ln INT = 1;
WHILE @ln <= 6
BEGIN
    SET @l = @ln;
    -- CEROS de esta linea que aun no estan en ninguna toma
    DELETE FROM #pend;
    INSERT #pend (rn, cero)
    SELECT ROW_NUMBER() OVER (ORDER BY p.n), 'CERO-' + RIGHT('000' + CAST(p.n AS VARCHAR(3)), 3)
    FROM #plan p
    JOIN dbo.EquiposCero e ON e.codigo = 'CERO-' + RIGHT('000' + CAST(p.n AS VARCHAR(3)), 3)
    WHERE p.linea = @l
      AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h WHERE h.equipo_id = e.equipo_id AND h.hasta IS NULL);
    SET @need = (SELECT COUNT(*) FROM #pend);

    WHILE 1 = 1
    BEGIN
        -- Tomas libres: cajas activas de la linea, con nodo, toma activa con inversor y sin CERO
        DELETE FROM #libres;
        INSERT #libres (rn, caja, toma, serie)
        SELECT ROW_NUMBER() OVER (ORDER BY c.posicion, t.numero), c.codigo, t.numero, i.serie
        FROM dbo.CajasInversores c
        JOIN dbo.Tomas t ON t.caja_id = c.caja_id AND t.activa = 1
        JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id AND a.hasta IS NULL
        JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL AND h.equipo_id IS NULL
        JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id
        WHERE c.linea = @l AND c.activa = 1;
        SET @libres = (SELECT COUNT(*) FROM #libres);
        IF @libres >= @need BREAK;

        -- Faltan tomas: activar la siguiente caja de la linea (como 04b_demo_cajas.sql)
        SET @pos = (SELECT MIN(posicion) FROM dbo.CajasInversores WHERE linea = @l AND activa = 0);
        IF @pos IS NULL THROW 51021, N'La linea no tiene mas cajas para activar.', 1;
        SET @caja = 'L' + CAST(@l AS VARCHAR(2)) + '-C' + RIGHT('0' + CAST(@pos AS VARCHAR(2)), 2);
        SET @mac  = 'FACE0000' + RIGHT('00' + CAST(@l AS VARCHAR(2)), 2) + RIGHT('00' + CAST(@pos AS VARCHAR(2)), 2);
        EXEC dbo.sp_vx_caja_activar @admin, @caja, @m;
        SET @ub = N'Ubicacion ficticia ' + @caja; SET @nom = N'Nodo ficticio ' + @caja;
        EXEC dbo.sp_vx_caja_editar @admin, @caja, @ub, @ob, @m;
        EXEC dbo.sp_vx_nodo_registrar_editar @admin, @mac, @nom, NULL, 5, NULL, @m;
        EXEC dbo.sp_vx_nodo_asignar_caja @admin, @mac, @caja, @m;
        SET @t = 1;
        WHILE @t <= 2
        BEGIN
            SET @serie = 'FICT-GA500-' + REPLACE(@caja, '-', '') + '-T' + CAST(@t AS VARCHAR(1));
            EXEC dbo.sp_vx_inversor_registrar @admin, N'GA500', @serie, 'GA500', @m;
            EXEC dbo.sp_vx_inversor_asignar_toma @admin, @serie, @caja, @t, NULL, @m;
            SET @t += 1;
        END
        PRINT 'Caja activada: ' + @caja;
    END

    -- Asignar: el CERO rn va a la toma libre rn
    DECLARE @cero VARCHAR(30), @cj VARCHAR(8), @tm TINYINT, @se VARCHAR(50);
    DECLARE ca CURSOR LOCAL FAST_FORWARD FOR
        SELECT p.cero, f.caja, f.toma, f.serie FROM #pend p JOIN #libres f ON f.rn = p.rn ORDER BY p.rn;
    OPEN ca; FETCH NEXT FROM ca INTO @cero, @cj, @tm, @se;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        EXEC dbo.sp_vx_inversor_asignar_toma @admin, @se, @cj, @tm, @cero, @m;
        FETCH NEXT FROM ca INTO @cero, @cj, @tm, @se;
    END
    CLOSE ca; DEALLOCATE ca;
    SET @ln += 1;
END
PRINT 'CEROS colocados en tomas.';
GO

-- ---------------- Mediciones y datos de ciclo (copia con variaciones) ----------------
SET XACT_ABORT ON;
DECLARE @t0 DATETIME2(0) = '2026-09-20T00:00:00';

-- CEROS fuente (se excluyen 020 y 026, desconectados al final); se elige por n % 16
CREATE TABLE #fuente (i INT PRIMARY KEY, n INT);
INSERT #fuente (i, n) SELECT ROW_NUMBER() OVER (ORDER BY n) - 1, n
FROM (VALUES (12),(13),(14),(15),(16),(17),(18),(19),(21),(22),(23),(24),(25),(27),(28),(29)) f(n);

-- Parametros por CERO (deterministas): fuente, desfase (min) y factores
CREATE TABLE #cfg (n INT PRIMARY KEY, src_n INT, desfase INT, fc DECIMAL(9,5), ft DECIMAL(9,5), fv DECIMAL(9,5), fe DECIMAL(9,5));
INSERT #cfg (n, src_n, desfase, fc, ft, fv, fe)
SELECT p.n, f.n,
       5 * CAST(r.r1 * 4.99 AS INT),
       0.97 + 0.06 * r.r2, 0.97 + 0.03 * r.r3, 0.97 + 0.06 * r.r4, 0.99 + 0.02 * r.r5
FROM #plan p
JOIN #fuente f ON f.i = p.n % 16
CROSS APPLY (SELECT
    (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(p.n, '|', 201)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r1,
    (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(p.n, '|', 202)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r2,
    (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(p.n, '|', 203)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r3,
    (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(p.n, '|', 204)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r4,
    (CAST(SUBSTRING(HASHBYTES('SHA2_256', CONCAT(p.n, '|', 205)), 1, 4) AS INT) & 0x7FFFFFFF) / 2147483647.0 AS r5) r;

SELECT variable_id, codigo INTO #var FROM dbo.Variables
WHERE codigo IN ('CORRIENTE_MOTOR','TEMPERATURA_MOT','VIBRACION_MOT','VOLTAJE_MOTOR','ESTADO_MOTOR');
IF (SELECT COUNT(*) FROM #var) <> 5 THROW 51012, N'Faltan variables del catalogo.', 1;

DECLARE @n INT, @src_n INT, @d INT, @fc DECIMAL(9,5), @ft DECIMAL(9,5), @fv DECIMAL(9,5), @fe DECIMAL(9,5);
DECLARE @eq UNIQUEIDENTIFIER, @mot UNIQUEIDENTIFIER, @sen UNIQUEIDENTIFIER;
DECLARE @seq UNIQUEIDENTIFIER, @smot UNIQUEIDENTIFIER, @nid UNIQUEIDENTIFIER;
DECLARE @filas INT, @total BIGINT = 0, @hechos INT = 0;

DECLARE cm CURSOR LOCAL FAST_FORWARD FOR SELECT n, src_n, desfase, fc, ft, fv, fe FROM #cfg ORDER BY n;
OPEN cm; FETCH NEXT FROM cm INTO @n, @src_n, @d, @fc, @ft, @fv, @fe;
WHILE @@FETCH_STATUS = 0
BEGIN
    SELECT @eq = equipo_id FROM dbo.EquiposCero WHERE codigo = 'CERO-' + RIGHT('000' + CAST(@n AS VARCHAR(3)), 3);
    SELECT @mot = motor_id FROM dbo.Motores WHERE codigo = 'MOT-CERO' + RIGHT('000' + CAST(@n AS VARCHAR(3)), 3) + '-001';
    SELECT @sen = sensor_id FROM dbo.Sensores WHERE codigo = 'SEN-CORR-CERO' + RIGHT('000' + CAST(@n AS VARCHAR(3)), 3) + '-M1';
    SELECT @seq = equipo_id FROM dbo.EquiposCero WHERE codigo = 'CERO-' + RIGHT('000' + CAST(@src_n AS VARCHAR(3)), 3);
    SELECT @smot = motor_id FROM dbo.Motores WHERE codigo = 'MOT-CERO' + RIGHT('000' + CAST(@src_n AS VARCHAR(3)), 3) + '-001';

    -- Idempotente: si el CERO ya tiene mediciones, no se vuelve a copiar
    IF NOT EXISTS (SELECT 1 FROM dbo.Mediciones WHERE equipo_id = @eq)
    BEGIN
        BEGIN TRAN;
        INSERT dbo.Mediciones (medicion_id, variable_id, equipo_id, motor_id, sensor_id, registro_id, valor, unidad,
                               event_time, received_time, provenance, calidad, modificada)
        SELECT NEWID(), m.variable_id, @eq, @mot, CASE WHEN m.sensor_id IS NOT NULL THEN @sen END, NULL,
               CAST(CASE v.codigo
                    WHEN 'CORRIENTE_MOTOR' THEN ROUND(m.valor * @fc, 3)
                    WHEN 'TEMPERATURA_MOT' THEN CASE WHEN m.valor <= 64.5 THEN ROUND(m.valor * @ft, 3) ELSE m.valor END
                    WHEN 'VIBRACION_MOT'   THEN CASE WHEN m.valor <= 4.3  THEN ROUND(m.valor * @fv, 3) ELSE m.valor END
                    WHEN 'VOLTAJE_MOTOR'   THEN ROUND(m.valor * @fe, 3)
                    ELSE m.valor END AS DECIMAL(18,6)),
               m.unidad, DATEADD(MINUTE, -@d, m.event_time), DATEADD(MINUTE, -@d, m.received_time),
               m.provenance, m.calidad, 0
        FROM dbo.Mediciones m
        JOIN #var v ON v.variable_id = m.variable_id
        WHERE m.equipo_id = @seq AND m.event_time >= DATEADD(MINUTE, @d, @t0);
        SET @filas = @@ROWCOUNT;

        -- Mantenimiento 'SEED:' de la fuente, desfasado, y sus 2 ciclos
        SET @nid = NEWID();
        INSERT dbo.IntervencionesMantenimiento
            (intervencion_id, equipo_id, motor_id, tipo_mantenimiento, subtipo, fecha_inicio, fecha_fin,
             registrado_por, motivo, hallazgos, acciones, reinicia_ciclo, fecha_corte_ciclo, es_retroactivo)
        SELECT @nid, @eq, @mot, tipo_mantenimiento, subtipo, DATEADD(MINUTE, -@d, fecha_inicio), DATEADD(MINUTE, -@d, fecha_fin),
               registrado_por, motivo, hallazgos, acciones, reinicia_ciclo, DATEADD(MINUTE, -@d, fecha_corte_ciclo), es_retroactivo
        FROM dbo.IntervencionesMantenimiento WHERE equipo_id = @seq AND hallazgos LIKE N'SEED:%';

        INSERT dbo.ContadoresCicloMotor (motor_id, equipo_id, ciclo_numero, inicio_ciclo, fin_ciclo, horas_acumuladas, motivo_inicio, reiniciado_por, activo)
        SELECT @mot, @eq, ciclo_numero,
               CASE WHEN ciclo_numero = 1 THEN inicio_ciclo ELSE DATEADD(MINUTE, -@d, inicio_ciclo) END,
               DATEADD(MINUTE, -@d, fin_ciclo), horas_acumuladas, motivo_inicio,
               CASE WHEN reiniciado_por IS NOT NULL THEN @nid END, activo
        FROM dbo.ContadoresCicloMotor WHERE equipo_id = @seq AND motivo_inicio LIKE N'SEED:%';

        INSERT dbo.IntervalosFuncionamiento (motor_id, equipo_id, inicio, fin, duracion_min, tipo_cierre, provenance)
        SELECT @mot, @eq, CASE WHEN DATEADD(MINUTE, -@d, inicio) < @t0 THEN @t0 ELSE DATEADD(MINUTE, -@d, inicio) END,
               DATEADD(MINUTE, -@d, fin), duracion_min, tipo_cierre, provenance
        FROM dbo.IntervalosFuncionamiento WHERE equipo_id = @seq AND provenance = 'SIMULADA';
        COMMIT;

        SET @total += @filas; SET @hechos += 1;
        PRINT 'CERO-' + RIGHT('000' + CAST(@n AS VARCHAR(3)), 3) + ' <- fuente CERO-0' + CAST(@src_n AS VARCHAR(3))
            + ', desfase ' + CAST(@d AS VARCHAR(3)) + ' min: ' + CAST(@filas AS VARCHAR(20)) + ' filas (total ' + CAST(@total AS VARCHAR(20)) + ')';
    END
    FETCH NEXT FROM cm INTO @n, @src_n, @d, @fc, @ft, @fv, @fe;
END
CLOSE cm; DEALLOCATE cm;

INSERT dbo.Auditoria (usuario_id, username, accion, entidad, resultado, contexto_bd, detalle)
VALUES (NULL, LEFT(ORIGINAL_LOGIN(), 50), 'SEED_MEDICIONES', 'Mediciones', 'EXITO', 'DEMO',
        N'11_ceros_001_070_demo.sql: ' + CAST(@hechos AS NVARCHAR(10)) + N' CEROS, ' + CAST(@total AS NVARCHAR(20)) + N' mediciones.');
PRINT 'Mediciones insertadas: ' + CAST(@total AS VARCHAR(20)) + ' en ' + CAST(@hechos AS VARCHAR(10)) + ' CEROS.';
GO

-- ---------------- Cache de estados (solo los CEROS nuevos sin cache) ----------------
DECLARE @eqid UNIQUEIDENTIFIER;
DECLARE ce CURSOR LOCAL FAST_FORWARD FOR
    SELECT e.equipo_id FROM #plan p
    JOIN dbo.EquiposCero e ON e.codigo = 'CERO-' + RIGHT('000' + CAST(p.n AS VARCHAR(3)), 3)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.EstadoCalculo x WHERE x.equipo_id = e.equipo_id)
    ORDER BY p.n;
OPEN ce; FETCH NEXT FROM ce INTO @eqid;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_estados_recalcular @equipo_id = @eqid, @completo = 1;
    FETCH NEXT FROM ce INTO @eqid;
END
CLOSE ce; DEALLOCATE ce;
GO

-- Resumen: CEROS por linea y disponibles
SELECT COALESCE('Linea ' + CAST(c.linea AS VARCHAR(2)), 'DISPONIBLES') AS grupo, COUNT(*) AS ceros
FROM dbo.EquiposCero e
LEFT JOIN dbo.TomaInversorHistorial h ON h.equipo_id = e.equipo_id AND h.hasta IS NULL
LEFT JOIN dbo.Tomas t ON t.toma_id = h.toma_id
LEFT JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
WHERE e.activo = 1
GROUP BY c.linea ORDER BY c.linea;
GO
