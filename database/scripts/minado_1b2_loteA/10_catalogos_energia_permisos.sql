-- 10_catalogos_energia_permisos.sql (minado 1b2, lote A): roles de los CEROS de L2, precios y costos, permisos por pestana, piezas de repuesto y lecturas de los 7 medidores.
-- TODO por procedimientos normales (sp_vx_equipo_rol_cambiar, sp_vx_precios_producto_sembrar, sp_vx_costo_unitario_guardar, sp_vx_tarifa_energia_guardar, sp_vx_permisos_pestana_guardar,
-- sp_vx_componente_guardar, sp_vx_medidor_lectura_registrar). Cada llamada va en TRY/CATCH: un rechazo se anota en #err_minado y se sigue. Re-ejecutable: cada bloque comprueba antes de llamar.
-- Determinista: sin NEWID()/RAND(); los «sorteos» salen de CHECKSUM(semilla, ...). Fechas dentro del lote A (leidas de ProduccionLotes, UTC).
SET NOCOUNT ON; SET XACT_ABORT OFF;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE errores_ini.inc.sql
DECLARE @seed INT = 20260701, @mes CHAR(7) = '2026-07';
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @a IS NULL THROW 50404, N'Falta el administrador.', 1;
DECLARE @lote INT, @A0 DATETIME2(0), @A1 DATETIME2(0);
SELECT @lote = lote_id, @A0 = CAST(inicio_real AS DATETIME2(0)), @A1 = CAST(fin_real AS DATETIME2(0)) FROM dbo.ProduccionLotes WHERE codigo = 'L2-2607-01' AND estado = 'TERMINADO';
IF @lote IS NULL OR @A0 IS NULL OR @A1 IS NULL THROW 50404, N'No esta el lote A (L2-2607-01 TERMINADO con inicio y fin reales).', 1;
DECLARE @em NVARCHAR(400), @n INT = 0;

-- 1) Roles de los 10 CEROS de L2: los 5 en marcha PRINCIPAL, los 5 apagados RESERVA (desde el inicio del lote)
CREATE TABLE #rol (cod VARCHAR(30) COLLATE DATABASE_DEFAULT PRIMARY KEY, rol VARCHAR(9) NOT NULL);
INSERT #rol (cod, rol) VALUES ('CERO-060', 'PRINCIPAL'), ('CERO-010', 'PRINCIPAL'), ('CERO-053', 'PRINCIPAL'), ('CERO-033', 'PRINCIPAL'), ('CERO-056', 'PRINCIPAL'),
                              ('CERO-058', 'RESERVA'), ('CERO-039', 'RESERVA'), ('CERO-029', 'RESERVA'), ('CERO-069', 'RESERVA'), ('CERO-021', 'RESERVA');
DECLARE @c VARCHAR(30), @rol VARCHAR(9);
DECLARE cr CURSOR LOCAL FAST_FORWARD FOR
    SELECT r.cod, r.rol FROM #rol r JOIN dbo.Equipos e ON e.codigo = r.cod WHERE NOT EXISTS (SELECT 1 FROM dbo.EquipoRolHistorial h WHERE h.equipo_id = e.equipo_id) ORDER BY r.cod;
OPEN cr; FETCH cr INTO @c, @rol;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        EXEC dbo.sp_vx_equipo_rol_cambiar @actor_id = @a, @equipo_codigo = @c, @rol = @rol, @linea_codigo = 'L2', @desde = @A0, @origen = 'MINADO',
             @motivo = N'Rol del CERO en la linea 2 durante el lote A (siembra 1b2).', @silencioso = 1;
        SET @n += 1;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @em = LEFT(CONCAT(N'sp_vx_equipo_rol_cambiar: ', ERROR_MESSAGE()), 400);
        INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'EquipoRolHistorial', @c, @mes, @A0, 'SIEMBRA_1B2_LOTE_A', @em);
    END CATCH
    FETCH cr INTO @c, @rol;
END
CLOSE cr; DEALLOCATE cr;
PRINT '# roles registrados ahora=' + CAST(@n AS VARCHAR(9));

-- 2) Precios de producto (sp_vx_precios_producto_sembrar), costos unitarios y tarifa de energia (solo si falta)
IF NOT EXISTS (SELECT 1 FROM dbo.PreciosProducto)
BEGIN TRY
    EXEC dbo.sp_vx_precios_producto_sembrar @actor_id = @a, @motivo = N'Precios de producto de partida para el lote A (siembra 1b2).', @desde = '2026-07-01';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'PreciosProducto', N'sembrar', @mes, @A0, 'SIEMBRA_1B2_LOTE_A', LEFT(CONCAT(N'sp_vx_precios_producto_sembrar: ', ERROR_MESSAGE()), 400));
END CATCH
IF NOT EXISTS (SELECT 1 FROM dbo.TarifasEnergia)
BEGIN TRY
    EXEC dbo.sp_vx_tarifa_energia_guardar @actor_id = @a, @desde = '2026-07-01', @cop_kwh = 650.00, @fuente = N'supuesto de demo, siembra 1b2 lote A', @motivo = N'Tarifa de energia del lote A (siembra 1b2).';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'TarifasEnergia', N'2026-07-01', @mes, @A0, 'SIEMBRA_1B2_LOTE_A', LEFT(CONCAT(N'sp_vx_tarifa_energia_guardar: ', ERROR_MESSAGE()), 400));
END CATCH
DECLARE @conc VARCHAR(30), @v DECIMAL(12, 2), @vmin DECIMAL(12, 2), @vmax DECIMAL(12, 2);
DECLARE cc CURSOR LOCAL FAST_FORWARD FOR
    SELECT x.concepto, x.v, x.vmin, x.vmax FROM (VALUES ('HORA_TECNICO', 32000.00, 26000.00, 42000.00), ('HORA_LINEA_PARADA', 1850000.00, 1500000.00, 2400000.00)) x(concepto, v, vmin, vmax)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.CostosUnitarios k JOIN dbo.CatalogosValores cv ON cv.valor_id = k.concepto_valor_id WHERE cv.catalogo = 'CONCEPTO_COSTO' AND cv.codigo = x.concepto);
OPEN cc; FETCH cc INTO @conc, @v, @vmin, @vmax;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        EXEC dbo.sp_vx_costo_unitario_guardar @actor_id = @a, @concepto = @conc, @desde = '2026-07-01', @fuente = N'supuesto de demo, siembra 1b2 lote A', @valor_cop = @v, @valor_min_cop = @vmin, @valor_max_cop = @vmax,
             @motivo = N'Costo unitario de partida para el lote A (siembra 1b2).';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'CostosUnitarios', @conc, @mes, @A0, 'SIEMBRA_1B2_LOTE_A', LEFT(CONCAT(N'sp_vx_costo_unitario_guardar: ', ERROR_MESSAGE()), 400));
    END CATCH
    FETCH cc INTO @conc, @v, @vmin, @vmax;
END
CLOSE cc; DEALLOCATE cc;

-- 3) Permisos por pestana (matriz por perfil de usuario; el administrador ve todo y no lleva fila). Orden de pestanas: DASHBOARD PLANTA EQUIPOS BANDEJA MANTENIMIENTO PRODUCCION ENERGIA RED ADMINISTRACION GRAFICAS
DECLARE @pest TABLE (n INT PRIMARY KEY, pestana VARCHAR(20) NOT NULL);
INSERT @pest (n, pestana) VALUES (1, 'DASHBOARD'), (2, 'PLANTA'), (3, 'EQUIPOS'), (4, 'BANDEJA'), (5, 'MANTENIMIENTO'), (6, 'PRODUCCION'), (7, 'ENERGIA'), (8, 'RED'), (9, 'ADMINISTRACION'), (10, 'GRAFICAS');
DECLARE @u UNIQUEIDENTIFIER, @un VARCHAR(100), @perfil CHAR(10), @json NVARCHAR(MAX);
DECLARE cu CURSOR LOCAL FAST_FORWARD FOR
    SELECT usuario_id, username FROM dbo.Usuarios u WHERE u.activo = 1 AND u.username <> 'admin' AND NOT EXISTS (SELECT 1 FROM dbo.PermisosPestana p WHERE p.usuario_id = u.usuario_id) ORDER BY username;
OPEN cu; FETCH cu INTO @u, @un;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @perfil = CASE WHEN @un LIKE 'director.%' THEN 'VVVVVEVNNV' WHEN @un LIKE 'ing.mant.%' THEN 'VVEEEVNVNV' WHEN @un LIKE 'tecnico.operativo%' THEN 'VVVEVVNNNN' ELSE 'VVVVENNNNN' END;
    SET @json = (SELECT p.pestana AS pestana, CASE SUBSTRING(@perfil, p.n, 1) WHEN 'E' THEN 'EDITAR' WHEN 'V' THEN 'VER' ELSE 'NO' END AS nivel FROM @pest p ORDER BY p.n FOR JSON PATH);
    BEGIN TRY
        EXEC dbo.sp_vx_permisos_pestana_guardar @actor_id = @a, @usuario_objetivo_id = @u, @motivo = N'Permisos de pestana por perfil de usuario (siembra 1b2).', @matriz_json = @json;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'PermisosPestana', @un, @mes, @A0, 'SIEMBRA_1B2_LOTE_A', LEFT(CONCAT(N'sp_vx_permisos_pestana_guardar: ', ERROR_MESSAGE()), 400));
    END CATCH
    FETCH cu INTO @u, @un;
END
CLOSE cu; DEALLOCATE cu;

-- 4) Piezas de repuesto en stock (sin equipo): 3 tipos x 3 series. Las que se instalan en los CEROS apagados las crea 20_ciclos_apagados.sql junto con su orden.
DECLARE @tc VARCHAR(30), @sr VARCHAR(50);
DECLARE cp CURSOR LOCAL FAST_FORWARD FOR
    SELECT t.tc, CONCAT('1B2-', t.tc, '-S', k.k) FROM (VALUES ('RODAMIENTO'), ('SELLO'), ('IMPELLER')) t(tc) CROSS JOIN (VALUES (1), (2), (3)) k(k)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Componentes c WHERE c.serie = CONCAT('1B2-', t.tc, '-S', k.k));
OPEN cp; FETCH cp INTO @tc, @sr;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        EXEC dbo.sp_vx_componente_guardar @actor_id = @a, @tipo_componente_codigo = @tc, @serie = @sr, @descripcion = N'Repuesto en bodega (siembra 1b2)', @motivo = N'Alta de repuesto en stock (siembra 1b2).';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'Componentes', @sr, @mes, @A0, 'SIEMBRA_1B2_LOTE_A', LEFT(CONCAT(N'sp_vx_componente_guardar: ', ERROR_MESSAGE()), 400));
    END CATCH
    FETCH cp INTO @tc, @sr;
END
CLOSE cp; DEALLOCATE cp;

-- 5) Contadores de energia (7 medidores): lecturas semanales dentro del lote. Linea con inversores = kWh de inversores (por dia de Colombia) / cobertura 0,60-0,74 (+-3 % semanal);
--    solo MED-L2 (linea minada). Planta al cierre del mes con todas las lineas minadas.
DECLARE @d0 DATE = CAST(DATEADD(HOUR, -5, @A0) AS DATE), @d1 DATE = CAST(DATEADD(HOUR, -5, @A1) AS DATE);
CREATE TABLE #dia (linea_id UNIQUEIDENTIFIER NOT NULL, dia DATE NOT NULL, wh BIGINT NOT NULL, PRIMARY KEY (linea_id, dia));
INSERT #dia (linea_id, dia, wh)
SELECT c.linea_id, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE), SUM(CAST(l.energia_wh AS BIGINT))
FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
WHERE l.instante > @A0 AND l.instante <= @A1 GROUP BY c.linea_id, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE);
-- semanas [d, h): 01/07-08/07, 08/07-15/07, 15/07-21/07; la ultima incluye el dia 21 (el lote cierra ese dia a las 08:00 de Colombia)
CREATE TABLE #sem (d DATE NOT NULL PRIMARY KEY, h DATE NOT NULL, hx DATE NOT NULL);
INSERT #sem (d, h, hx) VALUES (@d0, DATEADD(DAY, 7, @d0), DATEADD(DAY, 7, @d0)), (DATEADD(DAY, 7, @d0), DATEADD(DAY, 14, @d0), DATEADD(DAY, 14, @d0)), (DATEADD(DAY, 14, @d0), @d1, DATEADD(DAY, 1, @d1));
CREATE TABLE #zc (medidor_id INT NOT NULL, alc VARCHAR(10) NOT NULL, d DATE NOT NULL, h DATE NOT NULL, kwh DECIMAL(12, 1) NOT NULL, PRIMARY KEY (medidor_id, d));
INSERT #zc (medidor_id, alc, d, h, kwh)
SELECT m.medidor_id, 'LINEA', s.d, s.h,
       CASE WHEN ISNULL(x.wh, 0) > 0
            THEN ROUND(x.wh / 1000.0 / ((0.60 + (ABS(CHECKSUM(@seed, m.codigo, 7)) % 15) / 100.0) + ((ABS(CHECKSUM(@seed, m.codigo, CONVERT(CHAR(10), s.d, 23))) % 61) - 30) / 1000.0), 1)
            ELSE ROUND(DATEDIFF(DAY, s.d, s.hx) * (5.0 + (ABS(CHECKSUM(@seed, m.codigo, CONVERT(CHAR(10), s.d, 23))) % 31) / 10.0), 1) END
FROM dbo.MedidoresEnergia m CROSS JOIN #sem s
OUTER APPLY (SELECT SUM(q.wh) AS wh FROM #dia q WHERE q.linea_id = m.linea_id AND q.dia >= s.d AND q.dia < s.hx) x
WHERE m.alcance = 'LINEA' AND m.activo = 1 AND m.codigo = 'MED-L2'   -- [usuario 10/12] solo la linea minada; sin consumos inventados
  AND ISNULL(x.wh, 0) > 0;
-- [usuario 10/12] MED-PLANTA NO se graba aqui: se graba al final del mes, cuando ese mes este minado en TODAS las lineas
--   (si no, la planta quedaria por debajo de la suma de sus lineas al minar despues L1, L3...).
DECLARE @mid INT, @d DATE, @h DATE, @kwh DECIMAL(12, 1), @nm INT = 0;
DECLARE cm CURSOR LOCAL FAST_FORWARD FOR SELECT medidor_id, d, h, kwh FROM #zc z WHERE NOT EXISTS (SELECT 1 FROM dbo.LecturasMedidorEnergia l WHERE l.medidor_id = z.medidor_id AND l.periodo_desde = z.d) ORDER BY medidor_id, d;
OPEN cm; FETCH cm INTO @mid, @d, @h, @kwh;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        EXEC dbo.sp_vx_medidor_lectura_registrar @actor_id = @a, @medidor_id = @mid, @periodo_desde = @d, @periodo_hasta = @h, @kwh = @kwh, @fuente = 'MINADO',
             @motivo = N'Lectura semanal del contador del lote A (supuesto de demo, siembra 1b2).';
        SET @nm += 1;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'LecturasMedidorEnergia', CONCAT(@mid, N'|', CONVERT(CHAR(10), @d, 23)), @mes, @d, 'SIEMBRA_1B2_LOTE_A', LEFT(CONCAT(N'sp_vx_medidor_lectura_registrar: ', ERROR_MESSAGE()), 400));
    END CATCH
    FETCH cm INTO @mid, @d, @h, @kwh;
END
CLOSE cm; DEALLOCATE cm;
PRINT '# lecturas de contadores registradas ahora=' + CAST(@nm AS VARCHAR(9));
--#INCLUDE errores_fin.inc.sql
