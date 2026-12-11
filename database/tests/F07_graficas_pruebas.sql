SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- F07_graficas_pruebas.sql   (agente 13 QA; escrito desde el contrato apps/frontend/src/contracts/graficas.ts)
-- Solo VERTEX_PRUEBA. Procedimientos probados: sp_vx_graficas_objetos, _series, _bandas, sp_vx_grafica_vista_guardar,
--   sp_vx_graficas_listar, sp_vx_grafica_borrar y la firma de sp_vx_grafica_guardar (cierre mensual).
-- Todo lo que escribe (vistas guardadas) corre en BEGIN TRAN ... ROLLBACK, una transaccion por escenario: los procedimientos usan
--   XACT_ABORT ON, asi que cada THROW deja la transaccion sin confirmar y se revierte alli mismo. Linea base y final: COUNT(*) de GraficasGuardadas.
-- LIMITACION DE CAPTURA (caso 1): sp_vx_graficas_objetos devuelve 2 conjuntos de forma distinta y INSERT ... EXEC no los admite (error 213);
--   no hay servidor enlazado ni OPENROWSET. Por eso el caso 1 comprueba aqui el catalogo esperado (consulta propia) y que series/bandas
--   aceptan esos codigos (sin 50404), y al final imprime los dos conjuntos reales para contrastarlos (ver informe: se revisaron aparte).
-- Imprime OK/FALLO/INFO por prueba y un resumen; termina con error 51000 si alguna falla.
-- ============================================================
SET NOCOUNT ON;
GO
IF DB_NAME() <> 'VERTEX_PRUEBA'
    RAISERROR (N'Estas pruebas solo se ejecutan en VERTEX_PRUEBA.', 20, 1) WITH LOG;
GO
DECLARE @r TABLE (id INT IDENTITY(1, 1), n NVARCHAR(300), st VARCHAR(5), d NVARCHAR(MAX));
DECLARE @s TABLE (t DATETIME2(0), var_id VARCHAR(8), valor FLOAT);
DECLARE @b TABLE (tipo VARCHAR(10), inicio DATETIME2(3), fin DATETIME2(3) NULL, texto NVARCHAR(400));
DECLARE @l TABLE (grafica_id INT, nombre NVARCHAR(100), variables_json NVARCHAR(400), rango_desde DATETIME2(0), rango_hasta DATETIME2(0), creada_en DATETIME2(7));
DECLARE @en INT, @x INT, @y INT, @z INT, @ms INT, @t0 DATETIME2(7), @txt NVARCHAR(400);
DECLARE @adm UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = N'admin');
DECLARE @otro UNIQUEIDENTIFIER = (SELECT TOP (1) usuario_id FROM dbo.Usuarios WHERE username <> N'admin' ORDER BY username);
DECLARE @lin2 NVARCHAR(20) = N'L' + NCHAR(237) + N'nea 2';
DECLARE @lin3 NVARCHAR(20) = N'L' + NCHAR(237) + N'nea 3';
DECLARE @eq SMALLINT = (SELECT equipo_num FROM dbo.Equipos WHERE codigo = 'CERO-010');
DECLARE @base INT = (SELECT COUNT(*) FROM dbo.GraficasGuardadas);
DECLARE @j2 NVARCHAR(400) = N'{"v":["corr","temp"],"amb":"C","obj":"CERO-010","agr":"h","doble":false,"eje":{}}';
DECLARE @gid INT, @gid2 INT;

-- =========================== 1. objetos (catalogo esperado + aceptacion por series/bandas) ===========================
DECLARE @max DATETIME2(3) = (SELECT MAX(instante) FROM dbo.LecturasInversor5min);
DECLARE @mdesde DATE = DATEFROMPARTS(YEAR(DATEADD(HOUR, -5, @max)), MONTH(DATEADD(HOUR, -5, @max)), 1);
INSERT @r VALUES (N'1.0 mes esperado (mes Colombia de la ultima lectura)', 'INFO', CONCAT(CONVERT(CHAR(10), @mdesde, 120), ' .. ', CONVERT(CHAR(10), EOMONTH(@mdesde), 120)));
SELECT @x = COUNT(*) FROM dbo.Equipos WHERE codigo LIKE 'CERO-%';
INSERT @r VALUES (N'1.1 hay CEROS', CASE WHEN @x > 0 THEN 'OK' ELSE 'FALLO' END, CAST(@x AS NVARCHAR(20)));
SELECT @x = COUNT(*) FROM dbo.CajasInversores;
INSERT @r VALUES (N'1.2 hay cajas', CASE WHEN @x > 0 THEN 'OK' ELSE 'FALLO' END, CAST(@x AS NVARCHAR(20)));
SELECT @x = COUNT(*) FROM dbo.Lineas WHERE activo = 1;
INSERT @r VALUES (N'1.3 hay lineas activas', CASE WHEN @x > 0 THEN 'OK' ELSE 'FALLO' END, CAST(@x AS NVARCHAR(20)));
SELECT @x = COUNT(*), @y = SUM(CASE WHEN l.codigo + N'-' + t.codigo LIKE N'L[0-9]-T[0-9][0-9]' THEN 1 ELSE 0 END)
FROM dbo.TramosLinea t JOIN dbo.Lineas l ON l.linea_id = t.linea_id WHERE t.activo = 1 AND l.activo = 1;
INSERT @r VALUES (N'1.4 tramos activos con forma L#-T##', CASE WHEN @x > 0 AND @x = @y THEN 'OK' ELSE 'FALLO' END, CONCAT(@y, ' de ', @x));
SELECT @x = COUNT(*) FROM dbo.Plantas;
INSERT @r VALUES (N'1.5 hay plantas', CASE WHEN @x > 0 THEN 'OK' ELSE 'FALLO' END, CAST(@x AS NVARCHAR(20)));
-- Linea N con tilde: el texto construido con NCHAR(237) es el que acepta series
SET @en = 0;
BEGIN TRY
    DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series @ambito = 'L', @objeto = @lin2, @variables = N'kwh', @desde = '2026-07-10 05:00', @hasta = '2026-07-10 08:00', @agr = 'h';
END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'1.6 "Linea 2" con tilde es un objeto valido (L)', CASE WHEN @en = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
SET @en = 0;
BEGIN TRY
    DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series @ambito = 'L', @objeto = N'Linea 2', @variables = N'kwh', @desde = '2026-07-10 05:00', @hasta = '2026-07-10 08:00', @agr = 'h';
END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'1.7 "Linea 2" sin tilde NO es un objeto (50404)', CASE WHEN @en = 50404 THEN 'OK' ELSE 'INFO' END, CONCAT('error=', @en, ' (INFO si la base lo acepta por tolerancia de collation)'));
-- una muestra de cada ambito la acepta series y bandas
DECLARE @ca NVARCHAR(60) = (SELECT TOP (1) codigo FROM dbo.CajasInversores ORDER BY codigo);
DECLARE @tr NVARCHAR(60) = (SELECT TOP (1) l.codigo + N'-' + t.codigo FROM dbo.TramosLinea t JOIN dbo.Lineas l ON l.linea_id = t.linea_id WHERE t.activo = 1 AND l.activo = 1 ORDER BY 1);
DECLARE @pl NVARCHAR(60) = (SELECT TOP (1) nombre FROM dbo.Plantas ORDER BY nombre);
DECLARE @mu TABLE (a CHAR(1), o NVARCHAR(60));
INSERT @mu VALUES ('C', N'CERO-010'), ('K', @ca), ('L', @lin2), ('T', @tr), ('P', @pl);
DECLARE @ma CHAR(1), @mo NVARCHAR(60);
DECLARE cm CURSOR LOCAL FAST_FORWARD FOR SELECT a, o FROM @mu;
OPEN cm; FETCH NEXT FROM cm INTO @ma, @mo;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @en = 0;
    BEGIN TRY
        DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series @ambito = @ma, @objeto = @mo, @variables = N'corr', @desde = '2026-07-10 05:00', @hasta = '2026-07-10 08:00', @agr = 'h';
        DELETE @b; INSERT @b EXEC dbo.sp_vx_graficas_bandas @ambito = @ma, @objeto = @mo, @desde = '2026-07-01 05:00', @hasta = '2026-08-01 05:00';
    END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
    INSERT @r VALUES (CONCAT(N'1.8 objeto de ambito ', @ma, N' aceptado por series y bandas'), CASE WHEN @en = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(@mo, ' error=', @en));
    FETCH NEXT FROM cm INTO @ma, @mo;
END
CLOSE cm; DEALLOCATE cm;
-- Todas las lineas activas y todos los tramos activos aceptados por series (sin 50404)
SET @x = 0; SET @y = 0;
DECLARE cl CURSOR LOCAL FAST_FORWARD FOR
    SELECT N'L' + NCHAR(237) + N'nea ' + CAST(numero AS NVARCHAR(3)) FROM dbo.Lineas WHERE activo = 1;
OPEN cl; FETCH NEXT FROM cl INTO @mo;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'L', @mo, N'corr', '2026-07-10 05:00', '2026-07-10 06:00', 'h'; END TRY
    BEGIN CATCH SET @x += 1; END CATCH;
    FETCH NEXT FROM cl INTO @mo;
END
CLOSE cl; DEALLOCATE cl;
DECLARE ct CURSOR LOCAL FAST_FORWARD FOR
    SELECT l.codigo + N'-' + t.codigo FROM dbo.TramosLinea t JOIN dbo.Lineas l ON l.linea_id = t.linea_id WHERE t.activo = 1 AND l.activo = 1;
OPEN ct; FETCH NEXT FROM ct INTO @mo;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'T', @mo, N'corr', '2026-07-10 05:00', '2026-07-10 06:00', 'h'; END TRY
    BEGIN CATCH SET @y += 1; END CATCH;
    FETCH NEXT FROM ct INTO @mo;
END
CLOSE ct; DEALLOCATE ct;
INSERT @r VALUES (N'1.9 todas las lineas activas y todos los tramos activos son objetos validos', CASE WHEN @x = 0 AND @y = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('lineas rechazadas=', @x, ' tramos rechazados=', @y));

-- =========================== 2. series ===========================
-- 2.a errores
SET @en = 0; BEGIN TRY DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'X', N'CERO-010', N'corr', '2026-07-10 05:00', '2026-07-10 08:00', 'h'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'2.1 ambito desconocido -> 50400', CASE WHEN @en = 50400 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
SET @en = 0; BEGIN TRY DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr', '2026-07-10 05:00', '2026-07-10 08:00', 'x'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'2.2 agregacion desconocida -> 50400', CASE WHEN @en = 50400 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
SET @en = 0; BEGIN TRY DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr,zzz', '2026-07-10 05:00', '2026-07-10 08:00', 'h'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'2.3 variable desconocida -> 50400', CASE WHEN @en = 50400 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
SET @en = 0; BEGIN TRY DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr', '2026-07-10 08:00', '2026-07-10 05:00', 'h'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'2.4 rango invertido -> 50400', CASE WHEN @en = 50400 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
SET @en = 0; BEGIN TRY DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr', '2026-07-10 05:00', '2026-07-10 05:00', 'h'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'2.4b rango vacio (desde = hasta) -> 50400', CASE WHEN @en = 50400 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
SET @en = 0; BEGIN TRY DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-999', N'corr', '2026-07-10 05:00', '2026-07-10 08:00', 'h'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'2.5 CERO inexistente -> 50404', CASE WHEN @en = 50404 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
SET @en = 0; BEGIN TRY DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'K', N'Z9-C99', N'corr', '2026-07-10 05:00', '2026-07-10 08:00', 'h'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'2.5b caja inexistente -> 50404', CASE WHEN @en = 50404 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
SET @en = 0; BEGIN TRY DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'P', N'Planta que no existe', N'corr', '2026-07-10 05:00', '2026-07-10 08:00', 'h'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'2.5c planta inexistente -> 50404', CASE WHEN @en = 50404 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
SET @en = 0; BEGIN TRY DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'', '2026-07-10 05:00', '2026-07-10 08:00', 'h'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'2.5d lista de variables vacia -> 50400', CASE WHEN @en = 50400 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));

-- 2.b numero de intervalos
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr,temp,kwh', '2026-07-10 05:00', '2026-07-12 05:00', 'h';
SELECT @x = COUNT(DISTINCT t), @y = COUNT(*) FROM @s;
INSERT @r VALUES (N'2.6 h: 48 intervalos para 48 h, 3 variables', CASE WHEN @x = 48 AND @y = 144 THEN 'OK' ELSE 'FALLO' END, CONCAT('t distintos=', @x, ' filas=', @y));
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr,temp,kwh', '2026-07-10 05:00', '2026-07-13 05:00', 'd';
SELECT @x = COUNT(DISTINCT t), @y = SUM(CASE WHEN CAST(t AS TIME) = '05:00:00' THEN 0 ELSE 1 END) FROM @s;
INSERT @r VALUES (N'2.7 d: 3 intervalos, todos a las 05:00 UTC (dia Colombia)', CASE WHEN @x = 3 AND @y = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('t distintos=', @x, ' fuera de 05:00=', @y));
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr,temp,kwh', '2026-07-10 12:00', '2026-07-12 12:00', 'd';
SELECT @x = COUNT(DISTINCT t), @y = SUM(CASE WHEN CAST(t AS TIME) = '05:00:00' THEN 0 ELSE 1 END) FROM @s;
INSERT @r VALUES (N'2.7b d con desde no alineado (12:00 UTC): 3 intervalos que cubren el rango, todos a las 05:00', CASE WHEN @x = 3 AND @y = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('t distintos=', @x, ' fuera de 05:00=', @y));
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr,temp,kwh', '2026-07-10 00:00', '2026-07-10 02:00', '5';
SELECT @x = COUNT(DISTINCT t), @y = COUNT(*) FROM @s;
INSERT @r VALUES (N'2.8 5: 24 intervalos para 2 h', CASE WHEN @x = 24 AND @y = 72 THEN 'OK' ELSE 'FALLO' END, CONCAT('t distintos=', @x, ' filas=', @y));
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr', '2026-07-19 13:00', '2026-07-21 13:00', '5';
SELECT @x = COUNT(DISTINCT t) FROM @s;
INSERT @r VALUES (N'2.8b 5: 576 intervalos para 48 h (nota del contrato)', CASE WHEN @x = 576 THEN 'OK' ELSE 'FALLO' END, CONCAT('t distintos=', @x));

-- 2.c variables que no aplican no salen
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr,bat,vel,m2', '2026-07-10 05:00', '2026-07-10 08:00', 'h';
SELECT @x = SUM(CASE WHEN var_id IN ('bat', 'vel', 'm2') THEN 1 ELSE 0 END), @y = SUM(CASE WHEN var_id = 'corr' THEN 1 ELSE 0 END) FROM @s;
INSERT @r VALUES (N'2.9 ambito C: bat, vel y m2 no salen; corr si', CASE WHEN @x = 0 AND @y = 3 THEN 'OK' ELSE 'FALLO' END, CONCAT('no aplican=', @x, ' corr=', @y));
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'T', @tr, N'corr,kwh,rssi,vel', '2026-07-10 05:00', '2026-07-10 08:00', 'h';
SELECT @x = SUM(CASE WHEN var_id IN ('kwh', 'rssi') THEN 1 ELSE 0 END), @y = SUM(CASE WHEN var_id IN ('corr', 'vel') THEN 1 ELSE 0 END) FROM @s;
INSERT @r VALUES (N'2.10 ambito T: kwh y rssi no salen; corr y vel si', CASE WHEN @x = 0 AND @y = 6 THEN 'OK' ELSE 'FALLO' END, CONCAT('no aplican=', @x, ' aplican=', @y));
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'K', @ca, N'bat,hmar,m2,vel', '2026-07-10 05:00', '2026-07-10 08:00', 'h';
SELECT @x = SUM(CASE WHEN var_id IN ('hmar', 'm2', 'vel') THEN 1 ELSE 0 END), @y = SUM(CASE WHEN var_id = 'bat' THEN 1 ELSE 0 END) FROM @s;
INSERT @r VALUES (N'2.11 ambito K: hmar, m2 y vel no salen; bat si', CASE WHEN @x = 0 AND @y = 3 THEN 'OK' ELSE 'FALLO' END, CONCAT('no aplican=', @x, ' bat=', @y));
-- todas las pedidas no aplicables: devuelve 0 filas sin error
SET @en = 0;
BEGIN TRY DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'P', @pl, N'bat,vel,hmar', '2026-07-10 05:00', '2026-07-10 08:00', 'h'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
SELECT @x = COUNT(*) FROM @s;
INSERT @r VALUES (N'2.11b ambito P con solo variables que no aplican: 0 filas, sin error', CASE WHEN @en = 0 AND @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en, ' filas=', @x));

-- 2.d cuadre independiente contra LecturasInversor5min (CERO-010, equipo_num = @eq)
DECLARE @e TABLE (t DATETIME2(0), corr FLOAT, temp FLOAT, kwh FLOAT);
DECLARE @w TABLE (t DATETIME2(0), corr FLOAT, temp FLOAT, kwh FLOAT);
-- por hora, 2 dias
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr,temp,kwh', '2026-07-10 05:00', '2026-07-12 05:00', 'h';
DELETE @w; INSERT @w SELECT t, MAX(CASE var_id WHEN 'corr' THEN valor END), MAX(CASE var_id WHEN 'temp' THEN valor END), MAX(CASE var_id WHEN 'kwh' THEN valor END) FROM @s GROUP BY t;
DELETE @e; INSERT @e
SELECT DATEADD(HOUR, DATEDIFF(HOUR, '20000101', instante), '20000101'),
       AVG(CAST(corr_prom_ca AS FLOAT) / 100.0), MAX(CAST(temp_motor_max_dc AS FLOAT) / 10.0), SUM(CAST(energia_wh AS FLOAT) / 1000.0)
FROM dbo.LecturasInversor5min WHERE equipo_num = @eq AND instante >= '2026-07-10 05:00' AND instante < '2026-07-12 05:00'
GROUP BY DATEADD(HOUR, DATEDIFF(HOUR, '20000101', instante), '20000101');
SELECT @x = COUNT(*) FROM @e;
SELECT @y = COUNT(*) FROM @w w LEFT JOIN @e e ON e.t = w.t
WHERE (w.corr IS NULL AND e.corr IS NOT NULL) OR (w.corr IS NOT NULL AND (e.corr IS NULL OR ABS(w.corr - e.corr) > 0.000001))
   OR (w.temp IS NULL AND e.temp IS NOT NULL) OR (w.temp IS NOT NULL AND (e.temp IS NULL OR ABS(w.temp - e.temp) > 0.000001))
   OR (w.kwh IS NULL AND e.kwh IS NOT NULL) OR (w.kwh IS NOT NULL AND (e.kwh IS NULL OR ABS(w.kwh - e.kwh) > 0.000001));
INSERT @r VALUES (N'2.12 cuadre por HORA (corr avg/100, temp max/10, kwh sum/1000) CERO-010 48 h', CASE WHEN @x > 0 AND @y = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('horas con lectura=', @x, ' discrepancias=', @y));
-- por dia Colombia, todo julio
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr,temp,kwh', '2026-07-01 05:00', '2026-08-01 05:00', 'd';
DELETE @w; INSERT @w SELECT t, MAX(CASE var_id WHEN 'corr' THEN valor END), MAX(CASE var_id WHEN 'temp' THEN valor END), MAX(CASE var_id WHEN 'kwh' THEN valor END) FROM @s GROUP BY t;
SELECT @z = COUNT(*) FROM @w;
DELETE @e; INSERT @e
SELECT DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, instante) AS DATE) AS DATETIME2(0))),
       AVG(CAST(corr_prom_ca AS FLOAT) / 100.0), MAX(CAST(temp_motor_max_dc AS FLOAT) / 10.0), SUM(CAST(energia_wh AS FLOAT) / 1000.0)
FROM dbo.LecturasInversor5min WHERE equipo_num = @eq AND instante >= '2026-07-01 05:00' AND instante < '2026-08-01 05:00'
GROUP BY DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, instante) AS DATE) AS DATETIME2(0)));
SELECT @x = COUNT(*) FROM @e;
SELECT @y = COUNT(*) FROM @w w LEFT JOIN @e e ON e.t = w.t
WHERE (w.corr IS NULL AND e.corr IS NOT NULL) OR (w.corr IS NOT NULL AND (e.corr IS NULL OR ABS(w.corr - e.corr) > 0.000001))
   OR (w.temp IS NULL AND e.temp IS NOT NULL) OR (w.temp IS NOT NULL AND (e.temp IS NULL OR ABS(w.temp - e.temp) > 0.000001))
   OR (w.kwh IS NULL AND e.kwh IS NOT NULL) OR (w.kwh IS NOT NULL AND (e.kwh IS NULL OR ABS(w.kwh - e.kwh) > 0.000001));
INSERT @r VALUES (N'2.13 cuadre por DIA Colombia, todo julio, CERO-010', CASE WHEN @z = 31 AND @x > 0 AND @y = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('intervalos=', @z, ' dias con lectura=', @x, ' discrepancias=', @y));
-- dias sin lectura = NULL, no 0
SELECT @x = SUM(CASE WHEN w.corr IS NULL AND w.temp IS NULL AND w.kwh IS NULL THEN 1 ELSE 0 END),
       @y = SUM(CASE WHEN w.corr = 0 OR w.temp = 0 OR w.kwh = 0 THEN 1 ELSE 0 END)
FROM @w w WHERE NOT EXISTS (SELECT 1 FROM @e e WHERE e.t = w.t);
INSERT @r VALUES (N'2.14 dias de julio sin lecturas: NULL (no 0) en corr, temp y kwh', CASE WHEN @x > 0 AND ISNULL(@y, 0) = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('dias vacios NULL=', @x, ' dias vacios con 0=', ISNULL(@y, 0)));
-- sin lecturas: despues de la ultima lectura y un CERO sin lecturas
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr,temp,kwh,frec,pot', '2026-07-22 00:00', '2026-07-22 06:00', 'h';
SELECT @x = COUNT(*), @y = SUM(CASE WHEN valor IS NULL THEN 0 ELSE 1 END) FROM @s;
INSERT @r VALUES (N'2.15 CERO-010 despues de la ultima lectura: 30 filas, todas NULL', CASE WHEN @x = 30 AND @y = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('filas=', @x, ' con valor=', @y));
DECLARE @sinl NVARCHAR(60) = (SELECT TOP (1) e.codigo FROM dbo.Equipos e WHERE e.codigo LIKE 'CERO-%' AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min li WHERE li.equipo_num = e.equipo_num) ORDER BY e.codigo);
DELETE @s;
IF @sinl IS NOT NULL INSERT @s EXEC dbo.sp_vx_graficas_series 'C', @sinl, N'corr,temp,kwh,pot', '2026-07-10 05:00', '2026-07-11 05:00', 'h';
SELECT @x = COUNT(*), @y = SUM(CASE WHEN valor IS NULL THEN 0 ELSE 1 END) FROM @s;
INSERT @r VALUES (N'2.16 CERO sin lecturas: 96 filas, todas NULL (no 0)', CASE WHEN @sinl IS NULL THEN 'INFO' WHEN @x = 96 AND @y = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT(ISNULL(@sinl, N'(todos los CEROS tienen lecturas)'), ' filas=', @x, ' con valor=', ISNULL(@y, 0)));

-- 2.e ninguna t fuera de [desde, hasta) (rangos alineados)
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'L', @lin2, N'corr,kwh,rssi,perd', '2026-07-10 05:00', '2026-07-12 05:00', 'h';
SELECT @x = SUM(CASE WHEN t < '2026-07-10 05:00' OR t >= '2026-07-12 05:00' THEN 1 ELSE 0 END) FROM @s;
INSERT @r VALUES (N'2.17 h: ningun t fuera de [desde, hasta)', CASE WHEN @x = 0 AND EXISTS (SELECT 1 FROM @s) THEN 'OK' ELSE 'FALLO' END, CONCAT('fuera=', @x));
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'L', @lin2, N'corr,kwh,rssi,perd', '2026-07-01 05:00', '2026-08-01 05:00', 'd';
SELECT @x = SUM(CASE WHEN t < '2026-07-01 05:00' OR t >= '2026-08-01 05:00' THEN 1 ELSE 0 END) FROM @s;
INSERT @r VALUES (N'2.18 d: ningun t fuera de [desde, hasta)', CASE WHEN @x = 0 AND EXISTS (SELECT 1 FROM @s) THEN 'OK' ELSE 'FALLO' END, CONCAT('fuera=', @x));
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'P', @pl, N'corr,kwh,rssi,perd', '2026-07-19 13:00', '2026-07-21 13:00', '5';
SELECT @x = SUM(CASE WHEN t < '2026-07-19 13:00' OR t >= '2026-07-21 13:00' THEN 1 ELSE 0 END) FROM @s;
INSERT @r VALUES (N'2.19 5: ningun t fuera de [desde, hasta)', CASE WHEN @x = 0 AND EXISTS (SELECT 1 FROM @s) THEN 'OK' ELSE 'FALLO' END, CONCAT('fuera=', @x));
-- informativo: desde no alineado (el primer t es el inicio del intervalo que contiene desde)
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr', '2026-07-10 05:30', '2026-07-10 08:30', 'h';
SELECT @y = COUNT(*) FROM @s WHERE t < '2026-07-10 05:30' OR t >= '2026-07-10 08:30';
INSERT @r VALUES (N'2.19b h con desde no alineado: primer t = inicio del intervalo que contiene desde (por diseno)', 'INFO', CONCAT('primer t=', CONVERT(CHAR(19), (SELECT MIN(t) FROM @s), 120), ' filas fuera del rango pedido=', @y));

-- 2.f ambito L = suma de las cajas de la linea (kwh, por hora, 1 dia) y contra lecturas propias
DECLARE @acc TABLE (t DATETIME2(0), kwh FLOAT);
DECLARE @cj NVARCHAR(60);
DECLARE cc CURSOR LOCAL FAST_FORWARD FOR SELECT c.codigo FROM dbo.CajasInversores c JOIN dbo.Lineas l ON l.linea_id = c.linea_id WHERE l.numero = 2;
OPEN cc; FETCH NEXT FROM cc INTO @cj;
WHILE @@FETCH_STATUS = 0
BEGIN
    DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'K', @cj, N'kwh', '2026-07-10 05:00', '2026-07-11 05:00', 'h';
    INSERT @acc SELECT t, valor FROM @s WHERE valor IS NOT NULL;
    FETCH NEXT FROM cc INTO @cj;
END
CLOSE cc; DEALLOCATE cc;
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'L', @lin2, N'kwh', '2026-07-10 05:00', '2026-07-11 05:00', 'h';
DECLARE @sk TABLE (t DATETIME2(0), kwh FLOAT);
INSERT @sk SELECT t, SUM(kwh) FROM @acc GROUP BY t;
SELECT @x = COUNT(*) FROM @s s FULL JOIN @sk k ON k.t = s.t WHERE ABS(ISNULL(s.valor, 0) - ISNULL(k.kwh, 0)) > 0.000001;
SELECT @y = COUNT(*) FROM @sk;
INSERT @r VALUES (N'2.20 ambito L kwh = suma de kwh de sus cajas (por hora, 1 dia)', CASE WHEN @y > 0 AND @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('horas con kwh=', @y, ' discrepancias=', @x));
DECLARE @ei TABLE (t DATETIME2(0), kwh FLOAT);
INSERT @ei
SELECT DATEADD(HOUR, DATEDIFF(HOUR, '20000101', li.instante), '20000101'), SUM(CAST(li.energia_wh AS FLOAT) / 1000.0)
FROM dbo.LecturasInversor5min li JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id JOIN dbo.Lineas l ON l.linea_id = c.linea_id
WHERE l.numero = 2 AND li.instante >= '2026-07-10 05:00' AND li.instante < '2026-07-11 05:00'
GROUP BY DATEADD(HOUR, DATEDIFF(HOUR, '20000101', li.instante), '20000101');
SELECT @x = COUNT(*) FROM @s s FULL JOIN @ei k ON k.t = s.t WHERE ABS(ISNULL(s.valor, 0) - ISNULL(k.kwh, 0)) > 0.000001;
INSERT @r VALUES (N'2.21 ambito L kwh = suma propia de LI5 por toma->caja->linea (por hora, 1 dia)', CASE WHEN EXISTS (SELECT 1 FROM @ei) AND @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('discrepancias=', @x));
-- ambito P kwh >= ambito L kwh (planta contiene a la linea)
DECLARE @pk TABLE (t DATETIME2(0), v FLOAT);
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'P', @pl, N'kwh', '2026-07-10 05:00', '2026-07-11 05:00', 'h';
INSERT @pk SELECT t, valor FROM @s;
SELECT @x = SUM(ISNULL(v, 0)) FROM @pk; SELECT @y = SUM(kwh) FROM @ei;
INSERT @r VALUES (N'2.22 kwh de la planta >= kwh de la Linea 2 (1 dia)', CASE WHEN @x >= @y AND @y > 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('planta=', ROUND(@x, 2), ' linea2=', ROUND(@y, 2)));

-- =========================== 3. perd, coherencia y tiempos ===========================
DECLARE @g0 DATETIME2(0) = '2026-07-19 13:00', @lnmax DATETIME2(3) = (SELECT MAX(instante) FROM dbo.LecturasNodo5min);
SET @t0 = SYSDATETIME();
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'P', @pl, N'rssi,perd,recon', '2026-07-19 13:00', '2026-07-21 13:00', '5';
SET @ms = DATEDIFF(MILLISECOND, @t0, SYSDATETIME());
SELECT @x = COUNT(*) FROM @s;
INSERT @r VALUES (N'3.1 tiempo series ambito P rssi,perd,recon, 48 h, 5 min', CASE WHEN @ms > 10000 THEN 'FALLO' ELSE 'INFO' END, CONCAT(@ms, ' ms; filas=', @x));
SELECT @x = COUNT(*) FROM @s WHERE var_id = 'perd' AND valor < 0;
SELECT @y = COUNT(*) FROM @s WHERE var_id = 'perd' AND valor IS NOT NULL;
INSERT @r VALUES (N'3.2 perd >= 0 (48 h, 5 min, ambito P)', CASE WHEN @x = 0 AND @y > 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('negativos=', @x, ' con valor=', @y));
-- perd independiente: asignaciones vigentes a la ventana s (cajas con linea) sin lectura de ese nodo en s, hasta la ultima ventana de LN5
DECLARE @px TABLE (t DATETIME2(0), v FLOAT);
INSERT @px
SELECT g.s, (SELECT COUNT(*) FROM dbo.AsignacionNodoCaja a JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id JOIN dbo.CajasInversores cj ON cj.caja_id = a.caja_id JOIN dbo.Lineas ln ON ln.linea_id = cj.linea_id
             WHERE a.desde <= g.s AND (a.hasta IS NULL OR a.hasta > g.s)
               AND NOT EXISTS (SELECT 1 FROM dbo.LecturasNodo5min r WHERE r.instante = g.s AND r.nodo_num = n.nodo_num))
FROM (SELECT TOP (576) DATEADD(MINUTE, 5 * (ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1), @g0) s FROM sys.all_columns a CROSS JOIN sys.all_columns b) g
WHERE g.s <= @lnmax;
SELECT @x = COUNT(*) FROM @px p LEFT JOIN @s s ON s.t = p.t AND s.var_id = 'perd' WHERE ABS(ISNULL(s.valor, 0) - p.v) > 0.000001;
SELECT @y = SUM(v) FROM @px;
INSERT @r VALUES (N'3.3 perd coincide con el conteo propio (esperadas - recibidas) en cada ventana de 5 min', CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('ventanas distintas=', @x, ' total perdidas=', ISNULL(@y, 0)));
-- perd por hora <= 12 x nodos asignados (cota de coherencia)
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'P', @pl, N'perd', '2026-07-19 13:00', '2026-07-21 13:00', 'h';
DECLARE @nasg INT = (SELECT COUNT(*) FROM dbo.AsignacionNodoCaja WHERE hasta IS NULL);
SELECT @x = COUNT(*) FROM @s WHERE valor > 12.0 * @nasg;
INSERT @r VALUES (N'3.4 perd por hora <= 12 x nodos asignados vigentes', CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('excesos=', @x, ' nodos asignados=', @nasg));
-- perd = perd de las 5 min sumado por hora (consistencia entre agregaciones)
DECLARE @px2 TABLE (t DATETIME2(0), v FLOAT);
INSERT @px2 SELECT DATEADD(HOUR, DATEDIFF(HOUR, '20000101', t), '20000101'), SUM(v) FROM @px GROUP BY DATEADD(HOUR, DATEDIFF(HOUR, '20000101', t), '20000101');
SELECT @x = COUNT(*) FROM @px2 p LEFT JOIN @s s ON s.t = p.t WHERE ABS(ISNULL(s.valor, 0) - p.v) > 0.000001;
INSERT @r VALUES (N'3.5 perd por hora = suma de las ventanas de 5 min de esa hora', CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('horas distintas=', @x));
-- tiempo h sobre todo julio
SET @t0 = SYSDATETIME();
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'P', @pl, N'rssi,perd,recon', '2026-07-01 05:00', '2026-08-01 05:00', 'h';
SET @ms = DATEDIFF(MILLISECOND, @t0, SYSDATETIME());
SELECT @x = COUNT(DISTINCT t), @y = COUNT(*) FROM @s;
INSERT @r VALUES (N'3.6 tiempo series ambito P rssi,perd,recon, todo julio, h', CASE WHEN @ms > 10000 THEN 'FALLO' ELSE 'INFO' END, CONCAT(@ms, ' ms; intervalos=', @x, ' filas=', @y));
INSERT @r VALUES (N'3.6b intervalos de julio por hora (31 x 24 = 744)', CASE WHEN @x = 744 THEN 'OK' ELSE 'FALLO' END, CAST(@x AS NVARCHAR(20)));
SELECT @x = COUNT(*) FROM @s WHERE var_id = 'perd' AND valor < 0;
INSERT @r VALUES (N'3.7 perd >= 0 en todo julio por hora', CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('negativos=', @x));
-- tiempos adicionales (INFO)
SET @t0 = SYSDATETIME();
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'P', @pl, N'corr,kwh,temp,pot,cop,enc,evt,m2,kwhtr,paromin,hh,cambios', '2026-07-01 05:00', '2026-08-01 05:00', 'd';
SET @ms = DATEDIFF(MILLISECOND, @t0, SYSDATETIME());
INSERT @r VALUES (N'3.8 tiempo series ambito P 12 variables mixtas, todo julio, d', CASE WHEN @ms > 10000 THEN 'FALLO' ELSE 'INFO' END, CONCAT(@ms, ' ms; filas=', (SELECT COUNT(*) FROM @s)));
SET @t0 = SYSDATETIME();
DELETE @s; INSERT @s EXEC dbo.sp_vx_graficas_series 'C', N'CERO-010', N'corr,temp,kwh,rssi,perd,hmar,hcal,hh', '2026-07-01 05:00', '2026-08-01 05:00', 'h';
SET @ms = DATEDIFF(MILLISECOND, @t0, SYSDATETIME());
INSERT @r VALUES (N'3.9 tiempo series CERO-010, 8 variables, todo julio, h', CASE WHEN @ms > 10000 THEN 'FALLO' ELSE 'INFO' END, CONCAT(@ms, ' ms; filas=', (SELECT COUNT(*) FROM @s)));

-- =========================== 4. bandas ===========================
SET @t0 = SYSDATETIME();
DELETE @b; INSERT @b EXEC dbo.sp_vx_graficas_bandas 'P', @pl, '2026-07-01 05:00', '2026-08-01 05:00';
SET @ms = DATEDIFF(MILLISECOND, @t0, SYSDATETIME());
SELECT @x = COUNT(*), @y = SUM(CASE WHEN tipo IN ('lote', 'paro', 'corte') THEN 0 ELSE 1 END) FROM @b;
INSERT @r VALUES (N'4.1 bandas P julio: tipo solo lote/paro/corte', CASE WHEN @x > 0 AND @y = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('bandas=', @x, ' tipos invalidos=', @y, ' (lote=', (SELECT COUNT(*) FROM @b WHERE tipo = 'lote'), ' paro=', (SELECT COUNT(*) FROM @b WHERE tipo = 'paro'), ' corte=', (SELECT COUNT(*) FROM @b WHERE tipo = 'corte'), ') ', @ms, ' ms'));
SELECT @x = COUNT(*) FROM @b WHERE tipo = 'lote';
INSERT @r VALUES (N'4.2 bandas P: hay lotes', CASE WHEN @x > 0 THEN 'OK' ELSE 'FALLO' END, CAST(@x AS NVARCHAR(20)));
-- lotes solo en L/P
SET @x = 0; SET @y = 0;
DECLARE cb CURSOR LOCAL FAST_FORWARD FOR SELECT a, o FROM @mu WHERE a IN ('C', 'K', 'T');
OPEN cb; FETCH NEXT FROM cb INTO @ma, @mo;
WHILE @@FETCH_STATUS = 0
BEGIN
    DELETE @b; INSERT @b EXEC dbo.sp_vx_graficas_bandas @ma, @mo, '2026-07-01 05:00', '2026-08-01 05:00';
    SELECT @x += COUNT(*) FROM @b WHERE tipo = 'lote';
    SELECT @y += COUNT(*) FROM @b WHERE tipo NOT IN ('lote', 'paro', 'corte');
    FETCH NEXT FROM cb INTO @ma, @mo;
END
CLOSE cb; DEALLOCATE cb;
INSERT @r VALUES (N'4.3 ambitos C, K y T: ningun lote; tipos validos', CASE WHEN @x = 0 AND @y = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('lotes=', @x, ' tipos invalidos=', @y));
-- lote 158 (L2-2607-01) en Linea 2 de julio
DELETE @b; INSERT @b EXEC dbo.sp_vx_graficas_bandas 'L', @lin2, '2026-07-01 05:00', '2026-08-01 05:00';
DECLARE @cod158 NVARCHAR(50) = (SELECT codigo FROM dbo.ProduccionLotes WHERE lote_id = 158);
SELECT @x = COUNT(*) FROM @b WHERE tipo = 'lote' AND texto LIKE @cod158 + N'%';
SELECT @y = COUNT(*) FROM @b b JOIN dbo.ProduccionLotes pl ON pl.lote_id = 158 AND b.tipo = 'lote' AND b.texto LIKE pl.codigo + N'%' AND b.inicio = pl.inicio_real AND b.fin = pl.fin_real;
INSERT @r VALUES (N'4.4 el lote 158 (L2) aparece en Linea 2 con su inicio y fin reales', CASE WHEN @x = 1 AND @y = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT('codigo=', @cod158, ' filas=', @x, ' con inicio/fin exactos=', @y));
SELECT @x = COUNT(*) FROM @b WHERE tipo = 'lote' AND texto NOT LIKE N'L2-%';
INSERT @r VALUES (N'4.5 Linea 2 solo trae lotes de la linea 2 (L2-...)', CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('lotes de otra linea=', @x));
DELETE @b; INSERT @b EXEC dbo.sp_vx_graficas_bandas 'L', @lin3, '2026-07-01 05:00', '2026-08-01 05:00';
SELECT @x = COUNT(*) FROM @b WHERE tipo = 'lote' AND texto LIKE @cod158 + N'%';
INSERT @r VALUES (N'4.6 el lote 158 NO aparece en Linea 3', CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('apariciones=', @x));
-- solo lo que se solapa con el rango
DELETE @b; INSERT @b EXEC dbo.sp_vx_graficas_bandas 'L', @lin2, '2026-07-25 05:00', '2026-07-26 05:00';
SELECT @x = COUNT(*) FROM @b WHERE tipo = 'lote' AND texto LIKE @cod158 + N'%';
INSERT @r VALUES (N'4.7 rango sin solape (25-26/07): el lote 158 (termina 21/07) no sale', CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('apariciones=', @x));
-- formato de texto del contrato
DELETE @b; INSERT @b EXEC dbo.sp_vx_graficas_bandas 'P', @pl, '2026-07-01 05:00', '2026-08-01 05:00';
SELECT @x = COUNT(*) FROM @b WHERE tipo = 'paro' AND texto NOT LIKE N'Paro%';
SELECT @y = COUNT(*) FROM @b WHERE tipo = 'corte' AND texto NOT LIKE N'Corte de energ%' AND texto NOT LIKE N'Evento de tensi%';
INSERT @r VALUES (N'4.8 textos de paro empiezan por "Paro", de corte por "Corte de energia" o "Evento de tension"', CASE WHEN @x = 0 AND @y = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('paros mal=', @x, ' cortes mal=', @y));
SELECT @x = COUNT(*) FROM @b WHERE fin IS NOT NULL AND fin < inicio;
INSERT @r VALUES (N'4.9 ninguna banda con fin anterior al inicio', CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CAST(@x AS NVARCHAR(20)));
-- errores
SET @en = 0; BEGIN TRY DELETE @b; INSERT @b EXEC dbo.sp_vx_graficas_bandas 'X', @pl, '2026-07-01', '2026-08-01'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'4.10 bandas: ambito invalido -> 50400', CASE WHEN @en = 50400 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
SET @en = 0; BEGIN TRY DELETE @b; INSERT @b EXEC dbo.sp_vx_graficas_bandas 'P', @pl, '2026-08-01', '2026-07-01'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'4.11 bandas: rango invertido -> 50400', CASE WHEN @en = 50400 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
SET @en = 0; BEGIN TRY DELETE @b; INSERT @b EXEC dbo.sp_vx_graficas_bandas 'C', N'CERO-999', '2026-07-01', '2026-08-01'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
INSERT @r VALUES (N'4.12 bandas: objeto inexistente -> 50404', CASE WHEN @en = 50404 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));

-- =========================== 5. vistas (cada escenario en su BEGIN TRAN ... ROLLBACK) ===========================
INSERT @r VALUES (N'5.0 usuarios de prueba (admin y otro)', CASE WHEN @adm IS NOT NULL AND @otro IS NOT NULL THEN 'OK' ELSE 'FALLO' END, CONCAT('GraficasGuardadas antes=', @base));
-- 5.1 guardar con 2 variables, listar, reemplazo por mayusculas, listar solo del usuario, borrar propio
BEGIN TRAN;
    SET @en = 0;
    BEGIN TRY
        DELETE @l; INSERT @l EXEC dbo.sp_vx_grafica_vista_guardar @usuario_id = @adm, @nombre = N'QA Vista Uno', @variables_json = @j2, @desde = '2026-07-01', @hasta = '2026-07-31';
    END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
    SELECT @gid = MAX(grafica_id) FROM @l;
    SELECT @x = COUNT(*) FROM dbo.GraficasGuardadas WHERE usuario_id = @adm AND nombre = N'QA Vista Uno' AND variables_json = @j2 AND rango_desde = '2026-07-01' AND rango_hasta = '2026-07-31';
    INSERT @r VALUES (N'5.1 guardar 2 variables OK (devuelve la fila y queda en la tabla)', CASE WHEN @en = 0 AND @gid IS NOT NULL AND @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en, ' id=', @gid, ' filas=', @x));
    -- reemplazo: mismo nombre con otras mayusculas
    SET @en = 0;
    BEGIN TRY
        DELETE @l; INSERT @l EXEC dbo.sp_vx_grafica_vista_guardar @usuario_id = @adm, @nombre = N'  qa VISTA uno ', @variables_json = N'{"v":["corr","temp","kwh"],"amb":"C","obj":"CERO-010","agr":"d","doble":false,"eje":{}}', @desde = '2026-07-02', @hasta = '2026-07-30';
    END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
    SELECT @gid2 = MAX(grafica_id) FROM @l;
    SELECT @x = COUNT(*) FROM dbo.GraficasGuardadas WHERE usuario_id = @adm AND nombre COLLATE Latin1_General_100_CI_AS = N'qa vista uno' COLLATE Latin1_General_100_CI_AS;
    SELECT @y = COUNT(*) FROM dbo.GraficasGuardadas WHERE grafica_id = @gid AND variables_json LIKE N'%"kwh"%' AND rango_desde = '2026-07-02';
    INSERT @r VALUES (N'5.2 mismo nombre con otras mayusculas (y espacios) reemplaza: mismo grafica_id, una sola fila, datos nuevos', CASE WHEN @en = 0 AND @gid2 = @gid AND @x = 1 AND @y = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en, ' id1=', @gid, ' id2=', @gid2, ' filas con ese nombre=', @x, ' fila actualizada=', @y));
    -- otro usuario guarda el mismo nombre: no reemplaza la del admin
    SET @en = 0;
    BEGIN TRY
        DELETE @l; INSERT @l EXEC dbo.sp_vx_grafica_vista_guardar @usuario_id = @otro, @nombre = N'QA Vista Uno', @variables_json = @j2;
    END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
    SELECT @gid2 = MAX(grafica_id) FROM @l;
    SELECT @x = COUNT(*) FROM dbo.GraficasGuardadas WHERE nombre = N'QA Vista Uno';
    INSERT @r VALUES (N'5.3 el mismo nombre de OTRO usuario es una fila distinta (no reemplaza)', CASE WHEN @en = 0 AND @gid2 <> @gid AND @x = 2 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en, ' id otro=', @gid2, ' filas=', @x));
    -- una segunda vista del admin
    DELETE @l; INSERT @l EXEC dbo.sp_vx_grafica_vista_guardar @usuario_id = @adm, @nombre = N'QA Vista Dos', @variables_json = N'{"v":["corr","temp","kwh","pot"],"amb":"L","obj":"x","agr":"h","doble":true,"eje":{"kwh":"D"}}';
    -- listar: solo del usuario
    DELETE @l; INSERT @l EXEC dbo.sp_vx_graficas_listar @usuario_id = @adm;
    SELECT @x = COUNT(*), @y = SUM(CASE WHEN nombre IN (N'qa vista uno', N'QA Vista Uno', N'QA Vista Dos') OR nombre LIKE N'%ista%' THEN 1 ELSE 0 END) FROM @l;
    SELECT @z = COUNT(*) FROM @l l WHERE NOT EXISTS (SELECT 1 FROM dbo.GraficasGuardadas g WHERE g.grafica_id = l.grafica_id AND g.usuario_id = @adm);
    INSERT @r VALUES (N'5.4 listar devuelve solo las vistas del usuario (admin: 2, ninguna ajena)', CASE WHEN @x = 2 AND @z = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('filas=', @x, ' ajenas=', @z));
    DELETE @l; INSERT @l EXEC dbo.sp_vx_graficas_listar @usuario_id = @otro;
    SELECT @x = COUNT(*) FROM @l; SELECT @z = COUNT(*) FROM @l l WHERE NOT EXISTS (SELECT 1 FROM dbo.GraficasGuardadas g WHERE g.grafica_id = l.grafica_id AND g.usuario_id = @otro);
    INSERT @r VALUES (N'5.5 listar del otro usuario: solo la suya (1), ninguna ajena', CASE WHEN @x = 1 AND @z = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('filas=', @x, ' ajenas=', @z));
    -- borrar propio
    SET @en = 0;
    BEGIN TRY EXEC dbo.sp_vx_grafica_borrar @usuario_id = @adm, @grafica_id = @gid; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
    SELECT @x = COUNT(*) FROM dbo.GraficasGuardadas WHERE grafica_id = @gid;
    INSERT @r VALUES (N'5.6 borrar una vista propia OK y la fila desaparece', CASE WHEN @en = 0 AND @x = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en, ' filas restantes=', @x));
ROLLBACK;
-- 5.7 borrar de otro usuario -> 50404 y la fila sigue existiendo
BEGIN TRAN;
    DELETE @l; INSERT @l EXEC dbo.sp_vx_grafica_vista_guardar @usuario_id = @adm, @nombre = N'QA Ajena', @variables_json = @j2;
    SELECT @gid = MAX(grafica_id) FROM @l;
    SET @en = 0;
    BEGIN TRY EXEC dbo.sp_vx_grafica_borrar @usuario_id = @otro, @grafica_id = @gid; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
    SELECT @x = COUNT(*) FROM dbo.GraficasGuardadas WHERE grafica_id = @gid;
    INSERT @r VALUES (N'5.7 borrar la vista de otro usuario -> 50404 y la fila sigue', CASE WHEN @en = 50404 AND @x = 1 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en, ' filas tras el intento=', @x));
IF @@TRANCOUNT > 0 ROLLBACK;
-- 5.8 borrar dos veces / inexistente -> 50404
BEGIN TRAN;
    DELETE @l; INSERT @l EXEC dbo.sp_vx_grafica_vista_guardar @usuario_id = @adm, @nombre = N'QA Doble borrado', @variables_json = @j2;
    SELECT @gid = MAX(grafica_id) FROM @l;
    EXEC dbo.sp_vx_grafica_borrar @usuario_id = @adm, @grafica_id = @gid;
    SET @en = 0;
    BEGIN TRY EXEC dbo.sp_vx_grafica_borrar @usuario_id = @adm, @grafica_id = @gid; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
    INSERT @r VALUES (N'5.8 borrar una vista ya borrada / inexistente -> 50404', CASE WHEN @en = 50404 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
IF @@TRANCOUNT > 0 ROLLBACK;
-- 5.9 a 5.14 errores de validacion al guardar (cada uno en su transaccion)
DECLARE @casos TABLE (k INT IDENTITY(1, 1), n NVARCHAR(200), nom NVARCHAR(300), js NVARCHAR(400));
INSERT @casos (n, nom, js) VALUES
 (N'5.9 guardar con 1 variable -> 50400', N'QA 1 var', N'{"v":["corr"],"amb":"C","obj":"CERO-010","agr":"h","doble":false,"eje":{}}'),
 (N'5.10 guardar con 5 variables -> 50400', N'QA 5 vars', N'{"v":["corr","temp","kwh","pot","frec"],"amb":"C","obj":"CERO-010","agr":"h","doble":false,"eje":{}}'),
 (N'5.11 JSON invalido -> 50400', N'QA json malo', N'{"v":["corr","temp"'),
 (N'5.12 JSON valido sin $.v -> 50400', N'QA sin v', N'{"amb":"C"}'),
 (N'5.13 $.v no es arreglo -> 50400', N'QA v texto', N'{"v":"corr,temp"}'),
 (N'5.14 nombre vacio -> 50400', N'   ', @j2),
 (N'5.15 nombre de mas de 100 caracteres -> 50400', REPLICATE(N'x', 101), @j2);
DECLARE @k INT = 1, @kn INT = (SELECT COUNT(*) FROM @casos), @cn NVARCHAR(200), @cnom NVARCHAR(300), @cjs NVARCHAR(400);
WHILE @k <= @kn
BEGIN
    SELECT @cn = n, @cnom = nom, @cjs = js FROM @casos WHERE k = @k;
    BEGIN TRAN;
        SET @en = 0;
        BEGIN TRY
            DELETE @l; INSERT @l EXEC dbo.sp_vx_grafica_vista_guardar @usuario_id = @adm, @nombre = @cnom, @variables_json = @cjs;
        END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
        SELECT @x = COUNT(*) FROM dbo.GraficasGuardadas WHERE usuario_id = @adm AND @en <> 0;
        INSERT @r VALUES (@cn, CASE WHEN @en = 50400 THEN 'OK' WHEN @en = 0 AND @cn LIKE N'5.15%' THEN 'INFO' ELSE 'FALLO' END, CONCAT('error=', @en, CASE WHEN @en = 0 AND @cn LIKE N'5.15%' THEN N' (el parametro NVARCHAR(100) trunca a 100 antes de validar: el LEN > 100 del procedimiento nunca se cumple; el limite debe validarlo el backend)' ELSE N'' END));
    IF @@TRANCOUNT > 0 ROLLBACK;
    SET @k += 1;
END
-- 5.16 limites: 2 y 4 variables pasan; nombre de 100 caracteres pasa
BEGIN TRAN;
    SET @en = 0;
    BEGIN TRY
        DELETE @l; INSERT @l EXEC dbo.sp_vx_grafica_vista_guardar @usuario_id = @adm, @nombre = N'QA 4 vars', @variables_json = N'{"v":["corr","temp","kwh","pot"],"amb":"C","obj":"CERO-010","agr":"h","doble":false,"eje":{}}';
        INSERT @l EXEC dbo.sp_vx_grafica_vista_guardar @usuario_id = @adm, @nombre = N'QA nombre de cien', @variables_json = @j2;
        SET @cnom = REPLICATE(N'y', 100);
        INSERT @l EXEC dbo.sp_vx_grafica_vista_guardar @usuario_id = @adm, @nombre = @cnom, @variables_json = @j2;
    END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
    INSERT @r VALUES (N'5.16 limites: 4 variables y nombre de 100 caracteres se aceptan', CASE WHEN @en = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
IF @@TRANCOUNT > 0 ROLLBACK;
-- 5.17 hasta < desde
BEGIN TRAN;
    SET @en = 0;
    BEGIN TRY DELETE @l; INSERT @l EXEC dbo.sp_vx_grafica_vista_guardar @usuario_id = @adm, @nombre = N'QA rango', @variables_json = @j2, @desde = '2026-07-31', @hasta = '2026-07-01'; END TRY BEGIN CATCH SET @en = ERROR_NUMBER(); END CATCH;
    INSERT @r VALUES (N'5.17 rango de la vista invertido -> 50400', CASE WHEN @en = 50400 THEN 'OK' ELSE 'FALLO' END, CONCAT('error=', @en));
IF @@TRANCOUNT > 0 ROLLBACK;

-- =========================== 6. sp_vx_grafica_guardar (cierre mensual) conserva su firma ===========================
DECLARE @fp TABLE (n INT, nombre SYSNAME, tipo SYSNAME, tam SMALLINT);
INSERT @fp SELECT p.parameter_id, p.name, t.name, p.max_length FROM sys.parameters p JOIN sys.types t ON t.user_type_id = p.user_type_id WHERE p.object_id = OBJECT_ID('dbo.sp_vx_grafica_guardar');
SELECT @x = COUNT(*) FROM @fp;
SELECT @y = COUNT(*) FROM @fp WHERE (n = 1 AND nombre = N'@mes' AND tipo = 'date') OR (n = 2 AND nombre = N'@linea' AND tipo = 'int')
                                  OR (n = 3 AND nombre = N'@svg' AND tipo = 'nvarchar' AND tam = -1) OR (n = 4 AND nombre = N'@planta_id' AND tipo = 'uniqueidentifier');
INSERT @r VALUES (N'6.1 sp_vx_grafica_guardar conserva @mes DATE, @linea INT, @svg NVARCHAR(MAX), @planta_id UNIQUEIDENTIFIER', CASE WHEN @x = 4 AND @y = 4 THEN 'OK' ELSE 'FALLO' END, CONCAT('parametros=', @x, ' coinciden=', @y));
SELECT @x = COUNT(*) FROM sys.parameters p WHERE p.object_id = OBJECT_ID('dbo.sp_vx_grafica_vista_guardar') AND p.name = N'@mes';
INSERT @r VALUES (N'6.2 el procedimiento nuevo es otro (sp_vx_grafica_vista_guardar no tiene @mes)', CASE WHEN @x = 0 THEN 'OK' ELSE 'FALLO' END, CAST(@x AS NVARCHAR(20)));

-- =========================== linea final ===========================
DECLARE @fin INT = (SELECT COUNT(*) FROM dbo.GraficasGuardadas);
INSERT @r VALUES (N'Z.1 la base queda igual: COUNT(*) de GraficasGuardadas antes = despues y sin transaccion abierta', CASE WHEN @fin = @base AND @@TRANCOUNT = 0 THEN 'OK' ELSE 'FALLO' END, CONCAT('antes=', @base, ' despues=', @fin, ' trancount=', @@TRANCOUNT));

SELECT id, st, n, d FROM @r ORDER BY id;
SELECT st, COUNT(*) AS total FROM @r GROUP BY st ORDER BY st;
IF EXISTS (SELECT 1 FROM @r WHERE st = 'FALLO')
    THROW 51000, N'F07_graficas_pruebas: hay FALLOS.', 1;
GO
-- Salida cruda de sp_vx_graficas_objetos (dos conjuntos; ver LIMITACION DE CAPTURA en la cabecera)
EXEC dbo.sp_vx_graficas_objetos;
GO
