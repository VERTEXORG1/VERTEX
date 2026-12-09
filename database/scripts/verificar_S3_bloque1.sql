/* ============================================================
   verificar_S3_bloque1.sql  (F07 / S3 / bloque 1: catalogo y ubicaciones)
   Solo LEE. Compara filas esperadas contra filas en VERTEX_PRUEBA y revisa las reglas del bloque.
   Salida: PASS|FALLO | chequeo | esperado | real. Si algo falla termina con error (sqlcmd -b => codigo != 0).
   Uso (servidor): sqlcmd -C -S 127.0.0.1 -U sa -P ... -d VERTEX_PRUEBA -b -f 65001 -h -1 -W -s"|" -i verificar_S3_bloque1.sql
   Solo ASCII.
   ============================================================ */
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo se verifica VERTEX_PRUEBA.', 1;

CREATE TABLE #r (orden INT IDENTITY(1,1), chk VARCHAR(90), esperado INT, real INT);
DECLARE @vig TABLE (equipo_id UNIQUEIDENTIFIER, motor_id UNIQUEIDENTIFIER, inversor_id UNIQUEIDENTIFIER);

-- ---------- Estructura sembrada (catalogo) ----------
INSERT #r (chk, esperado, real) SELECT 'Lineas', 6, COUNT(*) FROM dbo.Lineas;
INSERT #r (chk, esperado, real) SELECT 'Cajas (6 x 10)', 60, COUNT(*) FROM dbo.CajasInversores;
INSERT #r (chk, esperado, real) SELECT 'Tomas de CERO (puntos 1-2, 2 por caja)', 120, COUNT(*) FROM dbo.Tomas WHERE numero IN (1,2);
INSERT #r (chk, esperado, real) SELECT 'Usuarios (admin + 10)', 11, COUNT(*) FROM dbo.Usuarios;
INSERT #r (chk, esperado, real) SELECT 'admin ADMINISTRADOR con hash no utilizable', 1, COUNT(*) FROM dbo.Usuarios u JOIN dbo.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN dbo.Roles r ON r.rol_id = ur.rol_id WHERE u.username = 'admin' AND r.codigo = 'ADMINISTRADOR' AND u.password_hash = '$2b$SIN-CONTRASENA';
INSERT #r (chk, esperado, real) SELECT 'Usuarios ' + x.rol, x.n, (SELECT COUNT(*) FROM dbo.Usuarios u JOIN dbo.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN dbo.Roles r ON r.rol_id = ur.rol_id WHERE r.codigo = x.rol)
FROM (VALUES ('ADMINISTRADOR',1),('ING_MANT_MECANICO',1),('ING_MANT_ELECTRICO',1),('TECNICO_MECANICO',2),('TECNICO_ELECTRICO',2),('TECNICO_OPERATIVO',3),('DIRECTOR_PRODUCCION',1)) x(rol, n);
INSERT #r (chk, esperado, real) SELECT 'TECNICO_OPERATIVO con area LINEAS', 3, COUNT(*) FROM dbo.UsuarioAreas ua JOIN dbo.Areas a ON a.area_id = ua.area_id JOIN dbo.UsuarioRoles ur ON ur.usuario_id = ua.usuario_id JOIN dbo.Roles r ON r.rol_id = ur.rol_id WHERE a.codigo = 'LINEAS' AND r.codigo = 'TECNICO_OPERATIVO';
INSERT #r (chk, esperado, real) SELECT 'Roles nuevos activos (3)', 3, COUNT(*) FROM dbo.Roles WHERE codigo IN ('ING_MANT_MECANICO','ING_MANT_ELECTRICO','TECNICO_OPERATIVO') AND activo = 1;
INSERT #r (chk, esperado, real) SELECT 'Roles existentes intactos y activos (' + x.c + ')', 1, (SELECT COUNT(*) FROM dbo.Roles WHERE codigo = x.c AND activo = 1)
FROM (VALUES ('ADMINISTRADOR'),('AUDITOR'),('CONSULTA'),('CONTABILIDAD'),('DIRECTOR_PRODUCCION'),('ING_MANTENIMIENTO'),('TECNICO'),('TECNICO_ELECTRICO'),('TECNICO_MECANICO')) x(c);
INSERT #r (chk, esperado, real) SELECT 'Guardamotores en tomas de CERO (120)', 120, COUNT(*) FROM dbo.Tomas WHERE numero IN (1,2) AND guardamotor IS NOT NULL;
INSERT #r (chk, esperado, real) SELECT 'Nodos de caja (60)', 60, COUNT(*) FROM dbo.Nodos WHERE tipo = 'CAJA';
INSERT #r (chk, esperado, real) SELECT 'Nodos asignados a caja vigentes, desde julio 2026 (60)', 60, COUNT(*) FROM dbo.AsignacionNodoCaja WHERE hasta IS NULL AND desde >= '2026-07-01' AND desde < '2026-08-01';
INSERT #r (chk, esperado, real) SELECT 'Repuestos rodamiento 6205 y 6202', 2, COUNT(*) FROM dbo.Repuestos WHERE codigo IN ('RODAMIENTO_6205_2RS_C3', 'RODAMIENTO_6202_2RZ_C3');
INSERT #r (chk, esperado, real) SELECT 'Funciones de motor BOMBA/AGITADOR/TRACCION_CORREA', 3, COUNT(*) FROM dbo.FuncionesMotor WHERE codigo IN ('BOMBA', 'AGITADOR', 'TRACCION_CORREA');

-- ---------- CEROS ----------
INSERT #r (chk, esperado, real) SELECT 'CEROS (CERO-001..070)', 70, COUNT(*) FROM dbo.Equipos WHERE codigo LIKE 'CERO-[0-9][0-9][0-9]';
INSERT #r (chk, esperado, real) SELECT 'CEROS dobles (perfil CERO_DOBLE: 24 en linea + 4 Disponibles)', 28, COUNT(*) FROM dbo.Equipos e JOIN dbo.PerfilesEquipo p ON p.perfil_id = e.perfil_id WHERE e.codigo LIKE 'CERO-[0-9][0-9][0-9]' AND p.codigo = 'CERO_DOBLE';
INSERT #r (chk, esperado, real) SELECT 'CEROS simples (perfil CERO_SIMPLE: 36 en linea + 6 Disponibles)', 42, COUNT(*) FROM dbo.Equipos e JOIN dbo.PerfilesEquipo p ON p.perfil_id = e.perfil_id WHERE e.codigo LIKE 'CERO-[0-9][0-9][0-9]' AND p.codigo = 'CERO_SIMPLE';

-- ---------- Motores y placas por funcion ----------
INSERT #r (chk, esperado, real) SELECT 'Motores BOMBA (uno por CERO)', 70, COUNT(*) FROM dbo.Motores m JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = m.funcion_motor_id WHERE f.codigo = 'BOMBA';
INSERT #r (chk, esperado, real) SELECT 'Motores AGITADOR (uno por CERO doble)', 28, COUNT(*) FROM dbo.Motores m JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = m.funcion_motor_id WHERE f.codigo = 'AGITADOR';
INSERT #r (chk, esperado, real) SELECT 'Motores TRACCION_CORREA (uno por tramo)', 120, COUNT(*) FROM dbo.Motores m JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = m.funcion_motor_id WHERE f.codigo = 'TRACCION_CORREA';
INSERT #r (chk, esperado, real) SELECT 'BOMBA Cemer, Y, placa 480 V / 2,5 A, trabajo 440 V', 70, COUNT(*) FROM dbo.Motores m JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = m.funcion_motor_id
    WHERE f.codigo = 'BOMBA' AND m.marca = N'Cemer' AND m.conexion = 'Y' AND m.voltaje_nominal_v = 480 AND m.corriente_nominal_a = 2.5 AND m.voltaje_trabajo_v = 440 AND m.placa_verificada = 1;
INSERT #r (chk, esperado, real) SELECT 'AGITADOR Techtop, Y, 440 V / 1,49 A, trabajo 440 V', 28, COUNT(*) FROM dbo.Motores m JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = m.funcion_motor_id
    WHERE f.codigo = 'AGITADOR' AND m.marca = N'Techtop' AND m.conexion = 'Y' AND m.voltaje_nominal_v = 440 AND m.corriente_nominal_a = 1.49 AND m.voltaje_trabajo_v = 440 AND m.placa_verificada = 1;
INSERT #r (chk, esperado, real) SELECT 'Motores de tramo: Cemer, Y, placa 480 V / 2,5 A, trabajo 440 V', 120, COUNT(*) FROM dbo.Motores m JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = m.funcion_motor_id
    WHERE f.codigo = 'TRACCION_CORREA' AND m.marca = N'Cemer' AND m.conexion = 'Y' AND m.voltaje_nominal_v = 480 AND m.corriente_nominal_a = 2.5 AND m.voltaje_trabajo_v = 440 AND m.placa_verificada = 1;
INSERT #r (chk, esperado, real) SELECT 'Montajes vigentes de motor (98 de CERO + 120 de tramo)', 218, COUNT(*) FROM dbo.EquipoMotorHistorial WHERE fecha_fin IS NULL;
INSERT #r (chk, esperado, real) SELECT 'CEROS dobles con 2 motores vigentes', 28, COUNT(*) FROM (SELECT h.equipo_id FROM dbo.EquipoMotorHistorial h JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id WHERE h.fecha_fin IS NULL AND e.codigo LIKE 'CERO-%' GROUP BY h.equipo_id HAVING COUNT(*) = 2) x;

-- ---------- Tomas, inversores ----------
INSERT #r (chk, esperado, real) SELECT 'Inversores (120 tomas + 120 tramos)', 240, COUNT(*) FROM dbo.Inversores;
INSERT #r (chk, esperado, real) SELECT 'Tomas de CERO con inversor vigente', 120, COUNT(*) FROM (SELECT h.* FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores v ON v.inversor_id = h.inversor_id WHERE v.serie NOT LIKE 'GA500-L_T__') t WHERE t.hasta IS NULL;
INSERT #r (chk, esperado, real) SELECT 'Tomas OCUPADAS por un CERO (24x2 + 36)', 84, COUNT(*) FROM (SELECT h.* FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores v ON v.inversor_id = h.inversor_id WHERE v.serie NOT LIKE 'GA500-L_T__') t WHERE t.hasta IS NULL AND t.equipo_id IS NOT NULL;
INSERT #r (chk, esperado, real) SELECT 'Tomas ocupadas con motor (cada toma = un motor)', 84, COUNT(*) FROM (SELECT h.* FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores v ON v.inversor_id = h.inversor_id WHERE v.serie NOT LIKE 'GA500-L_T__') t WHERE t.hasta IS NULL AND t.equipo_id IS NOT NULL AND t.motor_id IS NOT NULL;
INSERT #r (chk, esperado, real) SELECT 'CEROS en linea (dobles 2 tomas, simples 1)', 60, COUNT(*) FROM (SELECT equipo_id FROM (SELECT h.* FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores v ON v.inversor_id = h.inversor_id WHERE v.serie NOT LIKE 'GA500-L_T__') t WHERE t.hasta IS NULL AND t.equipo_id IS NOT NULL GROUP BY equipo_id) x;
INSERT #r (chk, esperado, real) SELECT 'CEROS dobles con exactamente 2 tomas', 24, COUNT(*) FROM (SELECT equipo_id FROM (SELECT h.* FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores v ON v.inversor_id = h.inversor_id WHERE v.serie NOT LIKE 'GA500-L_T__') t WHERE t.hasta IS NULL AND t.equipo_id IS NOT NULL GROUP BY equipo_id HAVING COUNT(*) = 2) x;
INSERT #r (chk, esperado, real) SELECT 'CEROS simples con exactamente 1 toma', 36, COUNT(*) FROM (SELECT equipo_id FROM (SELECT h.* FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores v ON v.inversor_id = h.inversor_id WHERE v.serie NOT LIKE 'GA500-L_T__') t WHERE t.hasta IS NULL AND t.equipo_id IS NOT NULL GROUP BY equipo_id HAVING COUNT(*) = 1) x;
INSERT #r (chk, esperado, real) SELECT 'Tomas libres (con inversor, sin CERO)', 36, COUNT(*) FROM (SELECT h.* FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores v ON v.inversor_id = h.inversor_id WHERE v.serie NOT LIKE 'GA500-L_T__') t WHERE t.hasta IS NULL AND t.equipo_id IS NULL;

-- ---------- CEROS fuera de linea (Disponibles) ----------
INSERT #r (chk, esperado, real) SELECT 'CEROS sin toma (Disponibles)', 10, COUNT(*) FROM dbo.Equipos e WHERE e.codigo LIKE 'CERO-[0-9][0-9][0-9]'
    AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial t WHERE t.equipo_id = e.equipo_id AND t.hasta IS NULL);
INSERT #r (chk, esperado, real) SELECT 'Ubicacion vigente MANUAL en Disponibles', 10, COUNT(*) FROM dbo.UbicacionesActivo u JOIN dbo.Lugares l ON l.lugar_id = u.lugar_id
    WHERE u.hasta IS NULL AND u.tipo_activo = 'EQUIPO' AND u.fuente = 'MANUAL' AND l.codigo = 'DISPONIBLES';
INSERT #r (chk, esperado, real) SELECT 'Ubicaciones por BALIZA (historial de los 10)', 10, COUNT(*) FROM dbo.UbicacionesActivo WHERE tipo_activo = 'EQUIPO' AND fuente = 'BALIZA';
INSERT #r (chk, esperado, real) SELECT 'Lugares con coordenadas (6 lineas, 2 bancos, Disponibles)', 9, COUNT(*) FROM dbo.Lugares
    WHERE codigo IN ('LINEA_1','LINEA_2','LINEA_3','LINEA_4','LINEA_5','LINEA_6','BANCO_1','BANCO_2','DISPONIBLES') AND x_m IS NOT NULL AND y_m IS NOT NULL AND ancho_m IS NOT NULL AND alto_m IS NOT NULL;

-- ---------- Balizas, receptor ----------
INSERT #r (chk, esperado, real) SELECT 'Balizas (70 moviles + 1 fija)', 71, COUNT(*) FROM dbo.Balizas;
INSERT #r (chk, esperado, real) SELECT 'Balizas moviles ACTIVAS', 70, COUNT(*) FROM dbo.Balizas WHERE es_referencia = 0 AND estado = 'ACTIVA';
INSERT #r (chk, esperado, real) SELECT 'Baliza fija del banco (es_referencia, lugar BANCO_1)', 1, COUNT(*) FROM dbo.Balizas b JOIN dbo.Lugares l ON l.lugar_id = b.lugar_id WHERE b.es_referencia = 1 AND l.codigo = 'BANCO_1';
INSERT #r (chk, esperado, real) SELECT 'Asignaciones baliza-CERO vigentes', 70, COUNT(*) FROM dbo.AsignacionBalizaEquipo WHERE hasta IS NULL;
INSERT #r (chk, esperado, real) SELECT 'Receptor de banco (Nodos.tipo RECEPTOR_BANCO con lugar)', 1, COUNT(*) FROM dbo.Nodos WHERE tipo = 'RECEPTOR_BANCO' AND lugar_id IS NOT NULL;

-- ---------- Tramos ----------
INSERT #r (chk, esperado, real) SELECT 'Tramos de correa', 120, COUNT(*) FROM dbo.TramosLinea;
INSERT #r (chk, esperado, real) SELECT 'Lineas con 20 tramos', 6, COUNT(*) FROM (SELECT linea_id FROM dbo.TramosLinea GROUP BY linea_id HAVING COUNT(*) = 20) x;
INSERT #r (chk, esperado, real) SELECT 'Tramos con velocidad_nominal_m_min fija', 120, COUNT(*) FROM dbo.TramosLinea WHERE velocidad_nominal_m_min IS NOT NULL;
INSERT #r (chk, esperado, real) SELECT 'Tramos con motor montado vigente', 120, COUNT(DISTINCT e.tramo_id) FROM dbo.Equipos e JOIN dbo.EquipoMotorHistorial h ON h.equipo_id = e.equipo_id AND h.fecha_fin IS NULL WHERE e.tramo_id IS NOT NULL;
INSERT #r (chk, esperado, real) SELECT 'Tramos con inversor (Inversores.motor_id)', 120, COUNT(*) FROM dbo.Inversores WHERE motor_id IS NOT NULL;
INSERT #r (chk, esperado, real) SELECT 'Inversores de tramo SIN toma (tras el bloque 1b: 0)', 0, COUNT(*) FROM dbo.Inversores i WHERE i.motor_id IS NOT NULL
    AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial t WHERE t.inversor_id = i.inversor_id AND t.hasta IS NULL);
INSERT #r (chk, esperado, real) SELECT 'Tramos con sonda vigente (TRACCION_CORREA)', 120, COUNT(*) FROM dbo.AsignacionSondaCero a JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = a.funcion_motor_id WHERE a.hasta IS NULL AND f.codigo = 'TRACCION_CORREA';

-- ---------- Sondas ----------
INSERT #r (chk, esperado, real) SELECT 'Sondas (98 CERO + 120 tramo)', 218, COUNT(*) FROM dbo.Sondas;
INSERT #r (chk, esperado, real) SELECT 'Sondas vigentes BOMBA', 70, COUNT(*) FROM dbo.AsignacionSondaCero a JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = a.funcion_motor_id WHERE a.hasta IS NULL AND f.codigo = 'BOMBA';
INSERT #r (chk, esperado, real) SELECT 'Sondas vigentes AGITADOR', 28, COUNT(*) FROM dbo.AsignacionSondaCero a JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = a.funcion_motor_id WHERE a.hasta IS NULL AND f.codigo = 'AGITADOR';

-- ---------- Vigencias con desde en julio 2026 ----------
INSERT #r (chk, esperado, real) SELECT 'Vigencias de toma de CERO con desde en julio 2026 (120)', 120, COUNT(*) FROM (SELECT h.* FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores v ON v.inversor_id = h.inversor_id WHERE v.serie NOT LIKE 'GA500-L_T__') t WHERE t.hasta IS NULL AND t.desde >= '2026-07-01' AND t.desde < '2026-08-01';
INSERT #r (chk, esperado, real) SELECT 'Vigencias de sonda con desde en julio 2026 (218)', 218, COUNT(*) FROM dbo.AsignacionSondaCero WHERE hasta IS NULL AND desde >= '2026-07-01' AND desde < '2026-08-01';
INSERT #r (chk, esperado, real) SELECT 'Montajes de motor con inicio en julio 2026 (218)', 218, COUNT(*) FROM dbo.EquipoMotorHistorial WHERE fecha_fin IS NULL AND fecha_inicio >= '2026-07-01' AND fecha_inicio < '2026-08-01';
INSERT #r (chk, esperado, real) SELECT 'Asignaciones de baliza con desde en julio 2026 (70)', 70, COUNT(*) FROM dbo.AsignacionBalizaEquipo WHERE hasta IS NULL AND desde >= '2026-07-01' AND desde < '2026-08-01';

-- ---------- Medidores (solo los medidores; sus lecturas son del bloque 6) ----------
INSERT #r (chk, esperado, real) SELECT 'Medidores de energia', 7, COUNT(*) FROM dbo.MedidoresEnergia;
INSERT #r (chk, esperado, real) SELECT 'Medidores de LINEA (una por linea)', 6, COUNT(DISTINCT linea_id) FROM dbo.MedidoresEnergia WHERE alcance = 'LINEA';
INSERT #r (chk, esperado, real) SELECT 'Medidor de PLANTA', 1, COUNT(*) FROM dbo.MedidoresEnergia WHERE alcance = 'PLANTA';

-- ---------- Vacios a proposito (deben seguir en 0) ----------
INSERT #r (chk, esperado, real) SELECT 'CostosUnitarios vacia', 0, COUNT(*) FROM dbo.CostosUnitarios;
INSERT #r (chk, esperado, real) SELECT 'PreciosRepuesto vacia', 0, COUNT(*) FROM dbo.PreciosRepuesto;
-- Desde el bloque 3 (julio) hay lecturas de inversor: aqui solo se exige que ninguna caiga fuera de julio (01/07 05:05 - 01/08 05:00 UTC); su contenido lo prueba verificar_S3_bloque3.sql
INSERT #r (chk, esperado, real) SELECT 'LecturasInversor5min fuera de julio (el bloque 1 no mina lecturas; el 3 solo julio)', 0, COUNT(*) FROM dbo.LecturasInversor5min WHERE instante < '2026-07-01T05:05:00' OR instante > '2026-08-01T05:00:00';
INSERT #r (chk, esperado, real) SELECT 'LecturasMedidorEnergia sin lecturas (bloque 6)', 0, COUNT(*) FROM dbo.LecturasMedidorEnergia;
INSERT #r (chk, esperado, real) SELECT 'Areas distintas de LINEAS sin equipos', 0, COUNT(*) FROM dbo.Equipos e JOIN dbo.Areas a ON a.area_id = e.area_id WHERE a.codigo <> 'LINEAS';

SELECT CASE WHEN esperado = real THEN 'PASS' ELSE 'FALLO' END + '|' + chk + '|esperado=' + CAST(esperado AS VARCHAR(12)) + '|real=' + CAST(real AS VARCHAR(12))
FROM #r ORDER BY orden;

DECLARE @fallos INT = (SELECT COUNT(*) FROM #r WHERE esperado <> real);
SELECT 'RESUMEN|chequeos=' + CAST(COUNT(*) AS VARCHAR(8)) + '|fallos=' + CAST(@fallos AS VARCHAR(8)) FROM #r;
IF @fallos > 0 THROW 50001, N'Verificacion S3 bloque 1 con fallos.', 1;
