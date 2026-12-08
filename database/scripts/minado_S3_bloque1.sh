#!/bin/bash
# minado_S3_bloque1.sh  (F07 / S3 / bloque 1: catalogo y ubicaciones)
# Corre EN EL SERVIDOR (bash + sqlcmd). Solo procedimientos sp_vx_* ; sin INSERT/UPDATE directos (excepcion autorizada unica: el ADMINISTRADOR inicial 'admin', paso 1).
# Aplica primero los R__ de sonda_asignar e inversor_asignar_toma con @desde (S3). Sin contrasenas reales: hash '$2b$SIN-CONTRASENA'.
# Uso:  mkdir -p /root/s3b1 ; copiar este archivo, verificar_S3_bloque1.sql, V029__guardamotor_por_toma.sql y los 7 R__ (sonda_asignar, inversor_asignar_toma, nodo_asignar_caja, toma_configurar, rol_guardar, usuario_area_asignar, caja_activar) a /root/s3b1 ; sed -i 's/\r$//' /root/s3b1/*.sh /root/s3b1/*.sql
#       nohup bash /root/s3b1/minado_S3_bloque1.sh > /root/s3b1/nohup.log 2>&1 &
# Idempotente: una segunda corrida no duplica nada. Aborta si las tablas del bloque tienen filas ajenas (no borra nada).
set -u
D=/root/s3b1; DB=VERTEX_PRUEBA; mkdir -p $D
LOG=$D/minado_$(date -u +%Y%m%d_%H%M%S).log; ln -sf $LOG $D/ultimo.log
exec > >(tee -a $LOG) 2>&1
P=$(cat /root/.vertex-sql-sa)
Q(){ /opt/mssql-tools18/bin/sqlcmd -C -S 127.0.0.1 -U sa -P "$P" -b -f 65001 -I -W "$@" < /dev/null; }
echo "== $(date -u +%FT%TZ) inicio minado S3 bloque 1 sobre $DB"

# --- Paso 0: base correcta y tablas del bloque limpias (o ya minadas por este mismo guion) ---
R=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT CAST((SELECT COUNT(*) FROM dbo.Equipos)+(SELECT COUNT(*) FROM dbo.Motores)+(SELECT COUNT(*) FROM dbo.EquipoMotorHistorial)+(SELECT COUNT(*) FROM dbo.Inversores)+(SELECT COUNT(*) FROM dbo.Sondas)+(SELECT COUNT(*) FROM dbo.AsignacionSondaCero)+(SELECT COUNT(*) FROM dbo.Balizas)+(SELECT COUNT(*) FROM dbo.AsignacionBalizaEquipo)+(SELECT COUNT(*) FROM dbo.TramosLinea)+(SELECT COUNT(*) FROM dbo.MedidoresEnergia)+(SELECT COUNT(*) FROM dbo.Nodos)+(SELECT COUNT(*) FROM dbo.UbicacionesActivo)+(SELECT COUNT(*) FROM dbo.TomaInversorHistorial) AS VARCHAR(12))+'|'+CAST((SELECT COUNT(*) FROM dbo.Equipos WHERE codigo='CERO-001') AS VARCHAR(2))" | tr -d '[:space:]')
echo "filas del bloque | marca CERO-001 = $R"
TOT=${R%%|*}; MARCA=${R##*|}
if [ "$TOT" != "0" ] && [ "$MARCA" != "1" ]; then echo "ABORTA: VERTEX_PRUEBA tiene filas ajenas en las tablas del bloque (no se borra nada)."; exit 2; fi
[ "$TOT" = "0" ] && echo "base limpia: corrida inicial" || echo "bloque ya minado: corrida idempotente (reanuda/repite)"

# --- Paso 0b: V029 y luego los R__ nuevos o modificados (en este orden) ---
for f in V029__guardamotor_por_toma.sql R__sp_vx_sonda_asignar.sql R__sp_vx_inversor_asignar_toma.sql R__sp_vx_nodo_asignar_caja.sql R__sp_vx_toma_configurar.sql R__sp_vx_rol_guardar.sql R__sp_vx_usuario_area_asignar.sql R__sp_vx_caja_activar.sql; do
  [ -f $D/$f ] || { echo "ABORTA: falta $D/$f"; exit 3; }
  Q -d $DB -i $D/$f > /dev/null || { echo "ABORTA: fallo al aplicar $f"; exit 3; }
  echo "aplicado $f"
done

# --- Paso 1 + minado: un solo lote SQL (las tablas temporales del plan viven en la sesion) ---
cat > $D/minado.sql <<'SQL'
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed VARCHAR(40) = 'S3B1-SEMILLA-2026';
DECLARE @a UNIQUEIDENTIFIER = 'A3B10000-0000-4000-8000-000000000001';   -- usuario 'admin' (ADMINISTRADOR inicial)
DECLARE @d0 DATETIME2(3) = '2026-07-01T00:00:00';
DECLARE @mot NVARCHAR(300) = N'Minado S3 bloque 1 (demo supuesto)';

-- Paso 1. ADMINISTRADOR inicial: no existe procedimiento para el primer administrador; unico alta directa (excepcion autorizada).
IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE usuario_id = @a)
BEGIN
    INSERT dbo.Usuarios (usuario_id, username, nombre, password_hash) VALUES (@a, 'admin', N'Administrador', '$2b$SIN-CONTRASENA');
    INSERT dbo.UsuarioRoles (usuario_id, rol_id) SELECT @a, rol_id FROM dbo.Roles WHERE codigo = 'ADMINISTRADOR';
    PRINT 'admin creado (hash no utilizable: la contrasena se define despues)';
END
-- Roles nuevos por sp_vx_rol_guardar (no se renombra ni desactiva ninguno existente)
EXEC dbo.sp_vx_rol_guardar @actor_id = @a, @codigo = 'ING_MANT_MECANICO', @nombre = N'Ingeniero de mantenimiento mecanico', @motivo = @mot;
EXEC dbo.sp_vx_rol_guardar @actor_id = @a, @codigo = 'ING_MANT_ELECTRICO', @nombre = N'Ingeniero de mantenimiento electrico', @motivo = @mot;
EXEC dbo.sp_vx_rol_guardar @actor_id = @a, @codigo = 'TECNICO_OPERATIVO', @nombre = N'Tecnico operativo', @motivo = @mot;
-- Los otros 10 usuarios, por el procedimiento normal (hash no utilizable)
DECLARE @u TABLE (username VARCHAR(50), nombre NVARCHAR(100), rol VARCHAR(50));
INSERT @u VALUES ('ing.mant.mecanico1', N'Ingeniero mantenimiento mecanico 1', 'ING_MANT_MECANICO'), ('ing.mant.electrico1', N'Ingeniero mantenimiento electrico 1', 'ING_MANT_ELECTRICO'),
  ('tecnico.mecanico1', N'Tecnico mecanico 1', 'TECNICO_MECANICO'), ('tecnico.mecanico2', N'Tecnico mecanico 2', 'TECNICO_MECANICO'),
  ('tecnico.electrico1', N'Tecnico electrico 1', 'TECNICO_ELECTRICO'), ('tecnico.electrico2', N'Tecnico electrico 2', 'TECNICO_ELECTRICO'),
  ('tecnico.operativo1', N'Tecnico operativo 1', 'TECNICO_OPERATIVO'), ('tecnico.operativo2', N'Tecnico operativo 2', 'TECNICO_OPERATIVO'), ('tecnico.operativo3', N'Tecnico operativo 3', 'TECNICO_OPERATIVO'),
  ('director.produccion1', N'Director de produccion 1', 'DIRECTOR_PRODUCCION');
DECLARE @un VARCHAR(50), @nn NVARCHAR(100), @rn VARCHAR(50);
DECLARE @em NVARCHAR(150);
DECLARE cu CURSOR LOCAL FAST_FORWARD FOR SELECT username, nombre, rol FROM @u;
OPEN cu; FETCH cu INTO @un, @nn, @rn;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @em = @un + N'@demo.vertex.local';
    IF NOT EXISTS (SELECT 1 FROM dbo.Usuarios WHERE username = @un)
        EXEC dbo.sp_vx_usuario_crear @actor_id = @a, @username = @un, @nombre = @nn, @rol_codigo = @rn, @email = @em, @password_hash = N'$2b$SIN-CONTRASENA';
    IF @rn = 'TECNICO_OPERATIVO'
        EXEC dbo.sp_vx_usuario_area_asignar @actor_id = @a, @username = @un, @area_codigo = 'LINEAS', @motivo = @mot;
    FETCH cu INTO @un, @nn, @rn;
END
CLOSE cu; DEALLOCATE cu;
PRINT 'roles, usuarios y areas listos';

-- Plan repetible (semilla fija)
CREATE TABLE #c (n INT PRIMARY KEY, cod VARCHAR(30), lin BIT NULL, dob BIT NULL, caja VARCHAR(8) NULL, toma1 TINYINT NULL);
;WITH x AS (SELECT TOP 70 n = ROW_NUMBER() OVER (ORDER BY (SELECT 1)) FROM sys.all_objects)
INSERT #c (n, cod) SELECT n, 'CERO-' + RIGHT('000' + CAST(n AS VARCHAR(3)), 3) FROM x;
;WITH r AS (SELECT n, rn = ROW_NUMBER() OVER (ORDER BY HASHBYTES('SHA2_256', @seed + '|lin|' + cod)) FROM #c)
UPDATE c SET lin = CASE WHEN r.rn <= 60 THEN 1 ELSE 0 END FROM #c c JOIN r ON r.n = c.n;
;WITH r AS (SELECT n, rn = ROW_NUMBER() OVER (ORDER BY HASHBYTES('SHA2_256', @seed + '|dob|' + cod)) FROM #c WHERE lin = 1)
UPDATE c SET dob = CASE WHEN r.rn <= 24 THEN 1 ELSE 0 END FROM #c c JOIN r ON r.n = c.n;
-- 10 CEROS Disponibles variados: 4 dobles + 6 simples (total 28 dobles, 42 simples)
;WITH r AS (SELECT n, rn = ROW_NUMBER() OVER (ORDER BY HASHBYTES('SHA2_256', @seed + '|dobd|' + cod)) FROM #c WHERE lin = 0)
UPDATE c SET dob = CASE WHEN r.rn <= 4 THEN 1 ELSE 0 END FROM #c c JOIN r ON r.n = c.n;
UPDATE #c SET dob = 0 WHERE dob IS NULL;
CREATE TABLE #k (caja VARCHAR(8) PRIMARY KEY, lnum TINYINT, pos TINYINT);
INSERT #k SELECT 'L' + CAST(l.v AS VARCHAR(1)) + '-C' + RIGHT('00' + CAST(p.v AS VARCHAR(2)), 2), l.v, p.v
FROM (VALUES (1),(2),(3),(4),(5),(6)) l(v) CROSS JOIN (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(10)) p(v);
;WITH k AS (SELECT caja, rk = ROW_NUMBER() OVER (ORDER BY HASHBYTES('SHA2_256', @seed + '|caja|' + caja)) FROM #k),
 d AS (SELECT n, rk = ROW_NUMBER() OVER (ORDER BY HASHBYTES('SHA2_256', @seed + '|par|' + cod)) FROM #c WHERE lin = 1 AND dob = 1),
 s AS (SELECT n, rk = 24 + ROW_NUMBER() OVER (ORDER BY HASHBYTES('SHA2_256', @seed + '|par|' + cod)) FROM #c WHERE lin = 1 AND dob = 0)
UPDATE c SET caja = k.caja FROM #c c JOIN (SELECT n, rk FROM d UNION ALL SELECT n, rk FROM s) q ON q.n = c.n JOIN k ON k.rk = q.rk;
UPDATE #c SET toma1 = CASE WHEN CAST(SUBSTRING(HASHBYTES('SHA2_256', @seed + '|toma|' + cod), 1, 1) AS INT) % 2 = 0 THEN 1 ELSE 2 END;
CREATE TABLE #m (idx INT IDENTITY(1,1) PRIMARY KEY, mcod VARCHAR(30), cero VARCHAR(30), fn VARCHAR(20), nom NVARCHAR(100));
INSERT #m (mcod, cero, fn, nom) SELECT 'M-' + cod + '-B', cod, 'BOMBA', N'Bomba ' + cod FROM #c ORDER BY n;
INSERT #m (mcod, cero, fn, nom) SELECT 'M-' + cod + '-A', cod, 'AGITADOR', N'Agitador ' + cod FROM #c WHERE dob = 1 ORDER BY n;
CREATE TABLE #t (caja VARCHAR(8), toma TINYINT, serie VARCHAR(50), cero VARCHAR(30) NULL, motor VARCHAR(30) NULL, prog SMALLINT NULL);
INSERT #t (caja, toma, serie) SELECT caja, v.t, 'GA500-' + REPLACE(caja, '-', '') + 'T' + CAST(v.t AS VARCHAR(1)) FROM #k CROSS JOIN (VALUES (1),(2)) v(t);
UPDATE t SET cero = c.cod, motor = 'M-' + c.cod + '-B', prog = 270 FROM #t t JOIN #c c ON c.caja = t.caja AND ((c.dob = 1 AND t.toma = 1) OR (c.dob = 0 AND t.toma = c.toma1));
UPDATE t SET cero = c.cod, motor = 'M-' + c.cod + '-A', prog = 149 FROM #t t JOIN #c c ON c.caja = t.caja AND c.dob = 1 AND t.toma = 2;
DECLARE @pl INT = (SELECT COUNT(*) FROM #c WHERE lin = 1), @pd INT = (SELECT COUNT(*) FROM #c WHERE dob = 1), @pt INT = (SELECT COUNT(*) FROM #t WHERE cero IS NOT NULL);
PRINT 'plan: en linea=' + CAST(@pl AS VARCHAR(4)) + ' dobles=' + CAST(@pd AS VARCHAR(4)) + ' tomas ocupadas=' + CAST(@pt AS VARCHAR(4));

DECLARE @cod VARCHAR(30), @mc VARCHAR(30), @fn VARCHAR(20), @nom NVARCHAR(100), @eq VARCHAR(30), @caja VARCHAR(8), @toma TINYINT, @serie VARCHAR(50), @prog SMALLINT, @i INT, @rom VARCHAR(16), @alias NVARCHAR(100), @l INT, @t INT, @tc VARCHAR(20), @lc VARCHAR(30);

-- Paso 2. 70 CEROS
DECLARE cu CURSOR LOCAL FAST_FORWARD FOR SELECT cod, CASE WHEN dob = 1 THEN 'CERO_DOBLE' ELSE 'CERO_SIMPLE' END FROM #c ORDER BY n;
DECLARE @perfil VARCHAR(30);
OPEN cu; FETCH cu INTO @cod, @perfil;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_equipo_guardar @actor_id = @a, @codigo = @cod, @tipo_equipo_codigo = 'CERO', @nombre = @cod, @perfil_codigo = @perfil, @motivo = @mot;
    FETCH cu INTO @cod, @perfil;
END
CLOSE cu; DEALLOCATE cu;
PRINT 'CEROS listos';

-- Paso 3. Motores de los CEROS con placa (Cemer en Y 480 V / 2,5 A; Techtop en Y 440 V / 1,49 A; ambos a 440 V)
DECLARE cu CURSOR LOCAL FAST_FORWARD FOR SELECT mcod, cero, fn, nom FROM #m ORDER BY idx;
OPEN cu; FETCH cu INTO @mc, @cod, @fn, @nom;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @eq = @cod;
    IF EXISTS (SELECT 1 FROM dbo.EquipoMotorHistorial h JOIN dbo.Motores m ON m.motor_id = h.motor_id WHERE m.codigo = @mc AND h.fecha_fin IS NULL) SET @eq = NULL;
    IF @fn = 'BOMBA'
        EXEC dbo.sp_vx_motor_guardar @actor_id = @a, @codigo = @mc, @nombre = @nom, @funcion_codigo = 'BOMBA', @tipo_equipo_codigo = 'CERO',
            @marca = N'Cemer', @modelo = N'IE1-MSE90S-4', @fabricante = N'Cemer', @potencia_kw = 1.32, @rpm_nominal = 1680, @tiene_reductor = 0,
            @corriente_nominal_a = 2.5, @voltaje_nominal_v = 480, @frecuencia_nominal_hz = 60, @polos = 4, @factor_potencia = 0.79, @eficiencia_pct = 81.5,
            @placa_verificada = 1, @conexion = 'Y',
            @regimen_alterno_json = N'[{"conexion":"D","v":275,"a":4.3},{"hz":50,"kw":1.1,"v":"230/400","a":"4.6/2.7","rpm":1400,"eta":75}]',
            @corriente_nominal_alt_a = 4.3, @voltaje_trabajo_v = 440, @clase_eficiencia = 'IE1', @montaje = 'VERTICAL', @grado_ip = 'IP55',
            @clase_aislamiento = 'F', @servicio = 'S3-75%', @rodamiento_de = '6205 2RS C3', @rodamiento_nde = '6205 2RS C3',
            @equipo_codigo = @eq, @desde = @d0, @motivo = @mot;
    ELSE
        EXEC dbo.sp_vx_motor_guardar @actor_id = @a, @codigo = @mc, @nombre = @nom, @funcion_codigo = 'AGITADOR', @tipo_equipo_codigo = 'CERO',
            @marca = N'Techtop', @modelo = N'T713-4', @fabricante = N'Techtop', @potencia_kw = 0.55, @rpm_nominal = 1715, @tiene_reductor = 1,
            @corriente_nominal_a = 1.49, @voltaje_nominal_v = 440, @frecuencia_nominal_hz = 60, @polos = 4, @factor_potencia = 0.66, @eficiencia_pct = 81.1,
            @placa_verificada = 1, @conexion = 'Y', @regimen_alterno_json = N'[{"conexion":"D","v":"220/380","a":"2.71/1.57"}]',
            @voltaje_trabajo_v = 440, @clase_eficiencia = 'IE3', @montaje = 'HORIZONTAL', @grado_ip = 'IP55', @clase_aislamiento = 'F',
            @servicio = 'S1', @rodamiento_de = '6202 2RZ C3', @rodamiento_nde = '6202 2RZ C3', @peso_kg = 8.2, @fabricado = '2023-03',
            @equipo_codigo = @eq, @desde = @d0, @motivo = @mot;
    FETCH cu INTO @mc, @cod, @fn, @nom;
END
CLOSE cu; DEALLOCATE cu;
PRINT 'motores de CEROS listos';

-- Paso 3b. Encender las 60 cajas desde julio (sp_vx_caja_activar con @desde)
DECLARE @cx VARCHAR(8);
DECLARE cx CURSOR LOCAL FAST_FORWARD FOR SELECT codigo FROM dbo.CajasInversores WHERE activa = 0 ORDER BY codigo;
OPEN cx; FETCH cx INTO @cx;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_caja_activar @actor_id = @a, @caja_codigo = @cx, @motivo = @mot, @desde = @d0;
    FETCH cx INTO @cx;
END
CLOSE cx; DEALLOCATE cx;
PRINT 'cajas encendidas';

-- Paso 4. 120 inversores de toma y su colocacion (84 con CERO y motor; 36 sin CERO)
DECLARE cu CURSOR LOCAL FAST_FORWARD FOR SELECT caja, toma, serie, cero, motor, prog FROM #t ORDER BY caja, toma;
OPEN cu; FETCH cu INTO @caja, @toma, @serie, @cod, @mc, @prog;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_inversor_registrar @actor_id = @a, @modelo = N'GA500', @marca = N'Yaskawa', @serie = @serie, @direccion_modbus = @toma,
        @corriente_motor_programada_ca = @prog, @motivo = @mot;
    EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = @serie, @caja_codigo = @caja, @toma_numero = @toma, @cero_codigo = @cod,
        @motor_codigo = @mc, @motivo = @mot, @silencioso = 1, @desde = @d0;
    FETCH cu INTO @caja, @toma, @serie, @cod, @mc, @prog;
END
CLOSE cu; DEALLOCATE cu;
PRINT 'inversores de toma listos';

-- Paso 5. Sondas de los motores de CERO (una por motor)
DECLARE cu CURSOR LOCAL FAST_FORWARD FOR SELECT idx, cero, fn, nom FROM #m ORDER BY idx;
OPEN cu; FETCH cu INTO @i, @cod, @fn, @nom;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @rom = '28' + FORMAT(@i, 'X14'); SET @alias = N'Sonda ' + @cod + N' ' + CAST(@fn AS NVARCHAR(20));
    IF NOT EXISTS (SELECT 1 FROM dbo.Sondas WHERE rom = @rom) EXEC dbo.sp_vx_sonda_registrar @actor_id = @a, @rom = @rom, @alias = @alias;
    EXEC dbo.sp_vx_sonda_asignar @actor_id = @a, @rom = @rom, @equipo_codigo = @cod, @motivo = @mot, @funcion_codigo = @fn, @desde = @d0;
    FETCH cu INTO @i, @cod, @fn, @nom;
END
CLOSE cu; DEALLOCATE cu;
PRINT 'sondas de CEROS listas';

-- Paso 6. Tramos de correa: 20 por linea, con motor, inversor (sin toma), sonda y velocidad fija
SET @l = 1;
WHILE @l <= 6
BEGIN
    SET @lc = 'L' + CAST(@l AS VARCHAR(1)); SET @t = 1;
    WHILE @t <= 20
    BEGIN
        SET @tc = 'T' + RIGHT('00' + CAST(@t AS VARCHAR(2)), 2);
        SET @i = (@l - 1) * 20 + @t;
        SET @cod = 'MT-' + RIGHT('000' + CAST(@i AS VARCHAR(3)), 3);
        SET @mc = 'M-' + @cod;
        DECLARE @nomT NVARCHAR(100) = N'Tramo ' + RIGHT('00' + CAST(@t AS NVARCHAR(2)), 2);
        EXEC dbo.sp_vx_tramo_guardar @actor_id = @a, @linea_codigo = @lc, @codigo = @tc, @nombre = @nomT,
            @orden = @t, @proceso = N'Transporte de piezas', @longitud_m = 1.85, @velocidad_nominal_m_min = 18.00, @m_min_por_hz = 0.3000, @motivo = @mot;
        EXEC dbo.sp_vx_equipo_guardar @actor_id = @a, @codigo = @cod, @tipo_equipo_codigo = 'MOTOR_TRAMO_CORREA', @nombre = @cod, @perfil_codigo = 'MOTOR_TRAMO',
            @linea_codigo = @lc, @tramo_codigo = @tc, @motivo = @mot;
        SET @eq = @cod;
        IF EXISTS (SELECT 1 FROM dbo.EquipoMotorHistorial h JOIN dbo.Motores m ON m.motor_id = h.motor_id WHERE m.codigo = @mc AND h.fecha_fin IS NULL) SET @eq = NULL;
        DECLARE @nomM NVARCHAR(100) = N'Motor de traccion ' + @cod;
        EXEC dbo.sp_vx_motor_guardar @actor_id = @a, @codigo = @mc, @nombre = @nomM, @funcion_codigo = 'TRACCION_CORREA',
            @tipo_equipo_codigo = 'MOTOR_TRAMO_CORREA',
            @marca = N'Cemer', @modelo = N'IE1-MSE90S-4', @fabricante = N'Cemer', @potencia_kw = 1.32, @rpm_nominal = 1680, @tiene_reductor = 0,
            @corriente_nominal_a = 2.5, @voltaje_nominal_v = 480, @frecuencia_nominal_hz = 60, @polos = 4, @factor_potencia = 0.79, @eficiencia_pct = 81.5,
            @placa_verificada = 1, @conexion = 'Y',
            @regimen_alterno_json = N'[{"conexion":"D","v":275,"a":4.3},{"hz":50,"kw":1.1,"v":"230/400","a":"4.6/2.7","rpm":1400,"eta":75}]',
            @corriente_nominal_alt_a = 4.3, @voltaje_trabajo_v = 440, @clase_eficiencia = 'IE1', @montaje = 'VERTICAL', @grado_ip = 'IP55',
            @clase_aislamiento = 'F', @servicio = 'S3-75%', @rodamiento_de = '6205 2RS C3', @rodamiento_nde = '6205 2RS C3',
            @equipo_codigo = @eq, @desde = @d0, @motivo = @mot;
        SET @serie = 'GA500-' + @lc + @tc;
        DECLARE @dirM INT = 10 + @t;
        EXEC dbo.sp_vx_inversor_registrar @actor_id = @a, @modelo = N'GA500', @marca = N'Yaskawa', @serie = @serie, @direccion_modbus = @dirM,
            @motor_codigo = @mc, @motivo = @mot;
        SET @rom = '28' + FORMAT(500 + @i, 'X14');
        IF NOT EXISTS (SELECT 1 FROM dbo.Sondas WHERE rom = @rom) EXEC dbo.sp_vx_sonda_registrar @actor_id = @a, @rom = @rom, @alias = N'Sonda tramo';
        EXEC dbo.sp_vx_sonda_asignar @actor_id = @a, @rom = @rom, @equipo_codigo = @cod, @motivo = @mot, @funcion_codigo = 'TRACCION_CORREA', @desde = @d0;
        SET @t += 1;
    END
    SET @l += 1;
END
PRINT 'tramos listos';

-- Paso 7. Lugares: coordenadas del plano (supuesto), receptor y baliza fija del banco, balizas de los 70 CEROS
DECLARE @banco1 INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = 'BANCO_1');
DECLARE @banco2 INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = 'BANCO_2');
DECLARE @disp INT = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = 'DISPONIBLES');
DECLARE @lid INT;
SET @l = 1;
WHILE @l <= 6
BEGIN
    SET @lid = (SELECT lugar_id FROM dbo.Lugares WHERE codigo = 'LINEA_' + CAST(@l AS VARCHAR(1)));
    DECLARE @yL DECIMAL(9,2) = (@l - 1) * 3.0;
    EXEC dbo.sp_vx_lugar_guardar @actor_id = @a, @lugar_id = @lid, @x_m = 0, @y_m = @yL, @ancho_m = 37, @alto_m = 1, @motivo = @mot;
    SET @l += 1;
END
EXEC dbo.sp_vx_lugar_guardar @actor_id = @a, @lugar_id = @banco1, @x_m = 47, @y_m = 12, @ancho_m = 5, @alto_m = 4, @motivo = @mot;
EXEC dbo.sp_vx_lugar_guardar @actor_id = @a, @lugar_id = @banco2, @x_m = 47, @y_m = -10, @ancho_m = 5, @alto_m = 4, @motivo = @mot;
EXEC dbo.sp_vx_lugar_guardar @actor_id = @a, @lugar_id = @disp, @x_m = 47, @y_m = 19, @ancho_m = 6, @alto_m = 4, @motivo = @mot;

EXEC dbo.sp_vx_nodo_registrar_editar @actor_id = @a, @mac = 'A4CF12B00001', @nombre = N'Receptor banco 1', @fecha_instalacion = '2026-06-15', @tipo = 'RECEPTOR_BANCO', @lugar_id = @banco1, @motivo = @mot;
EXEC dbo.sp_vx_baliza_guardar @actor_id = @a, @mac = 'E0A5B0F00001', @modelo = N'nRF52 BLE con acelerometro', @pila_tipo = 'CR2477', @pila_instalada_en = '2026-06-15',
    @estado = 'ACTIVA', @pila_pct = 90, @ultima_lectura_en = '2026-12-07T00:00:00', @es_referencia = 1, @lugar_id = @banco1, @motivo = @mot;
DECLARE @mac VARCHAR(17), @pila TINYINT;
DECLARE cu CURSOR LOCAL FAST_FORWARD FOR SELECT n, cod FROM #c ORDER BY n;
OPEN cu; FETCH cu INTO @i, @cod;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @mac = 'E0A5B0' + RIGHT('000000' + FORMAT(@i, 'X'), 6);
    SET @pila = 55 + CAST(SUBSTRING(HASHBYTES('SHA2_256', @seed + '|pila|' + @cod), 1, 1) AS INT) % 46;
    EXEC dbo.sp_vx_baliza_guardar @actor_id = @a, @mac = @mac, @modelo = N'nRF52 BLE con acelerometro', @pila_tipo = 'CR2477', @pila_instalada_en = '2026-06-15',
        @estado = 'ACTIVA', @pila_pct = @pila, @ultima_lectura_en = '2026-12-07T00:00:00', @es_referencia = 0, @motivo = @mot;
    EXEC dbo.sp_vx_baliza_asignar @actor_id = @a, @mac = @mac, @equipo_codigo = @cod, @desde = @d0, @motivo = @mot;
    FETCH cu INTO @i, @cod;
END
CLOSE cu; DEALLOCATE cu;
PRINT 'balizas y receptor listos';

-- Paso 7b. 60 nodos ESP32 (uno por caja, desde julio) y 120 guardamotores (uno por toma)
DECLARE cu CURSOR LOCAL FAST_FORWARD FOR SELECT caja, ROW_NUMBER() OVER (ORDER BY caja) FROM #k ORDER BY caja;
OPEN cu; FETCH cu INTO @caja, @i;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @mac = 'A4CF12' + RIGHT('000000' + FORMAT(@i, 'X'), 6);
    DECLARE @nomN NVARCHAR(100) = N'Nodo ' + @caja;
    EXEC dbo.sp_vx_nodo_registrar_editar @actor_id = @a, @mac = @mac, @nombre = @nomN, @fecha_instalacion = '2026-06-15', @tipo = 'CAJA', @motivo = @mot;
    EXEC dbo.sp_vx_nodo_asignar_caja @actor_id = @a, @mac = @mac, @caja_codigo = @caja, @motivo = @mot, @desde = @d0;
    FETCH cu INTO @caja, @i;
END
CLOSE cu; DEALLOCATE cu;
DECLARE @gm NVARCHAR(100);
DECLARE cu CURSOR LOCAL FAST_FORWARD FOR SELECT caja, toma, prog FROM #t ORDER BY caja, toma;
OPEN cu; FETCH cu INTO @caja, @toma, @prog;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @gm = CASE WHEN @prog = 149 THEN N'Guardamotor 1,0-1,6 A' ELSE N'Guardamotor 1,6-2,5 A' END;
    EXEC dbo.sp_vx_toma_configurar @actor_id = @a, @caja_codigo = @caja, @accion = 'AGREGAR', @numero = @toma, @motivo = @mot, @guardamotor = @gm;
    FETCH cu INTO @caja, @toma, @prog;
END
CLOSE cu; DEALLOCATE cu;
PRINT 'nodos y guardamotores listos';

-- Paso 8. Ubicacion de los 10 CEROS sin toma: historial BALIZA en Banco 1 y luego MANUAL en Disponibles
DECLARE cu CURSOR LOCAL FAST_FORWARD FOR SELECT cod FROM #c WHERE lin = 0 ORDER BY n;
OPEN cu; FETCH cu INTO @cod;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.UbicacionesActivo u JOIN dbo.Equipos e ON u.activo_id IN (e.codigo, CAST(e.equipo_id AS VARCHAR(40))) WHERE u.tipo_activo = 'EQUIPO' AND e.codigo = @cod)
    BEGIN
        EXEC dbo.sp_vx_equipo_mover @actor_id = @a, @tipo_activo = 'EQUIPO', @activo_id = @cod, @lugar_id = @banco1, @nota = N'Visto por la baliza fija del banco', @fuente = 'BALIZA', @confianza_pct = 80, @desde = '2026-07-01T08:00:00';
        EXEC dbo.sp_vx_equipo_mover @actor_id = @a, @tipo_activo = 'EQUIPO', @activo_id = @cod, @lugar_id = @disp, @nota = N'Sin toma ni mantenimiento: disponible', @fuente = 'MANUAL', @desde = '2026-07-10T08:00:00';
    END
    FETCH cu INTO @cod;
END
CLOSE cu; DEALLOCATE cu;
PRINT 'ubicaciones de Disponibles listas';

-- Paso 9. Medidores: 6 de linea + 1 de planta (solo los medidores)
SET @l = 1;
WHILE @l <= 6
BEGIN
    SET @cod = 'MED-L' + CAST(@l AS VARCHAR(1));
    IF NOT EXISTS (SELECT 1 FROM dbo.MedidoresEnergia WHERE codigo = @cod) EXEC dbo.sp_vx_medidor_guardar @actor_id = @a, @codigo = @cod, @alcance = 'LINEA', @linea = @l, @motivo = @mot;
    SET @l += 1;
END
IF NOT EXISTS (SELECT 1 FROM dbo.MedidoresEnergia WHERE codigo = 'MED-PLANTA') EXEC dbo.sp_vx_medidor_guardar @actor_id = @a, @codigo = 'MED-PLANTA', @alcance = 'PLANTA', @motivo = @mot;
PRINT 'medidores listos';
SQL

echo "== $(date -u +%FT%TZ) minado SQL"
Q -d $DB -h -1 -s"|" -i $D/minado.sql | grep -v -E '^\s*$' | grep -E "plan:|listos|listas|actor|Msg|Level|error|Error"
RC=${PIPESTATUS[0]}
echo "== $(date -u +%FT%TZ) fin minado RC=$RC"
[ "$RC" != "0" ] && { echo "FALLO en el minado (ver arriba)"; exit 1; }

# Sin verificacion aqui: verificar_S3_bloque1.sql lo corre otro agente, no el minero (regla de separacion, 08/12).
echo "== $(date -u +%FT%TZ) fin (la verificacion se corre aparte)"
