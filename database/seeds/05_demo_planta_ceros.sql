SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- 05_demo_planta_ceros.sql
-- *** DATOS SOLO DE PRUEBA *** (F04, Etapa 2). Nunca en VERTEX_REAL.
-- Crea los 18 CEROS de prueba CERO-012 a CERO-029 (3 por linea, L1 = 012-014 ... L6 = 027-029)
-- con el area, tipo y perfil de CERO-010; un motor por CERO (MOT-CEROnnn-001) con su
-- EquipoMotorHistorial vigente desde 2026-09-20 00:00; un sensor de corriente por CERO
-- (como SEN-CORR-CERO010-M2); los coloca en tomas de cajas activas y registra/asigna
-- sondas ficticias (ROM 28FACE0000000nnn, nnn = numero del CERO) a CERO-010, CERO-011 y
-- 15 de los 18 nuevos. Quedan SIN sonda CERO-017 (L2), CERO-023 (L4) y CERO-029 (L6).
-- Variedad: se retira el nodo de L5-C08 y L2-C07 (cajas ACTIVA_SIN_NODO); las cajas apagadas
-- y las tomas con inversor sin CERO ya existen por la semilla 04.
-- Requiere antes: V008-V012 y la semilla 04_prueba_cajas_ensayo.sql (ENSAYO) o 04b_demo_cajas.sql (DEMO).
-- NO carga mediciones (eso lo hace otro script). No toca CERO-010 ni CERO-011 (solo les asigna sonda).
-- Escrituras de planta por los sp_vx_* (motivo 'DATOS DE PRUEBA', actor admin.vertex, o admin.demo en VERTEX_DEMO).
-- Re-ejecutable: si algo ya existe, no lo duplica.
-- Ejecutar con una cuenta con escritura:
--   sqlcmd -b -I -f 65001 -d VERTEX_ENSAYO -i 05_demo_planta_ceros.sql
-- Para quitarlo (con sus mediciones ya borradas, usando -I): dejar sin CERO sus tomas
--   (sp_vx_inversor_asignar_toma con @cero_codigo NULL), DELETE de AsignacionSondaCero de
--   esos CEROS, de Sensores / EquipoMotorHistorial / Motores / EquiposCero de CERO-012..029
--   y de Sondas con rom LIKE '28FACE00000%'; o restaurar el respaldo previo.
-- ============================================================

SET NOCOUNT ON;
GO

IF DB_NAME() NOT IN ('VERTEX_ENSAYO','VERTEX_DEMO')
    RAISERROR (N'Estos datos de prueba solo se aplican en VERTEX_ENSAYO o VERTEX_DEMO.', 20, 1) WITH LOG;
GO

DECLARE @admin UNIQUEIDENTIFIER = COALESCE(  -- en VERTEX_DEMO el administrador es admin.demo
    (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin.vertex' AND activo = 1),
    (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin.demo'   AND activo = 1));
IF @admin IS NULL THROW 51002, N'Falta el administrador (admin.vertex o admin.demo).', 1;
DECLARE @m NVARCHAR(300) = N'DATOS DE PRUEBA';

-- Plantilla: CERO-010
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

-- CERO, linea, caja, toma, con sonda (1/0)
DECLARE @plan TABLE (n INT, linea TINYINT, caja VARCHAR(8), toma TINYINT, sonda BIT);
INSERT @plan VALUES
 (12,1,'L1-C02',1,1),(13,1,'L1-C02',2,1),(14,1,'L1-C03',1,1),
 (15,2,'L2-C01',1,1),(16,2,'L2-C01',2,1),(17,2,'L2-C02',1,0),
 (18,3,'L3-C01',1,1),(19,3,'L3-C02',1,1),(20,3,'L3-C02',2,1),
 (21,4,'L4-C01',1,1),(22,4,'L4-C03',1,1),(23,4,'L4-C03',2,0),
 (24,5,'L5-C01',1,1),(25,5,'L5-C02',1,1),(26,5,'L5-C04',1,1),
 (27,6,'L6-C01',1,1),(28,6,'L6-C02',1,1),(29,6,'L6-C02',2,0);

DECLARE @n INT, @linea TINYINT, @caja VARCHAR(8), @toma TINYINT, @sonda BIT,
        @cod VARCHAR(30), @mot VARCHAR(30), @eq UNIQUEIDENTIFIER, @mid UNIQUEIDENTIFIER,
        @serie VARCHAR(50), @rom VARCHAR(16), @sen VARCHAR(50);

DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT n, linea, caja, toma, sonda FROM @plan ORDER BY n;
OPEN c; FETCH NEXT FROM c INTO @n, @linea, @caja, @toma, @sonda;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @cod = 'CERO-0' + CAST(@n AS VARCHAR(3));
    SET @mot = 'MOT-CERO0' + CAST(@n AS VARCHAR(3)) + '-001';
    SET @sen = 'SEN-CORR-CERO0' + CAST(@n AS VARCHAR(3)) + '-M1';

    IF NOT EXISTS (SELECT 1 FROM dbo.EquiposCero WHERE codigo = @cod)
        INSERT dbo.EquiposCero (equipo_id, codigo, nombre, descripcion, tipo_equipo_id, perfil_id, area_id, linea_id,
                                num_serie, fabricante, modelo, año_fabricacion, activo)
        VALUES (NEWID(), @cod, N'Aplicador CERO Línea ' + CAST(@linea AS NVARCHAR(2)) + N' - Esmaltado (' + @cod + N')',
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

    -- Toma (el inversor ficticio ya lo puso la semilla 04)
    SET @serie = 'FICT-GA500-' + REPLACE(@caja, '-', '') + '-T' + CAST(@toma AS VARCHAR(1));
    EXEC dbo.sp_vx_inversor_asignar_toma @admin, @serie, @caja, @toma, @cod, @m;

    FETCH NEXT FROM c INTO @n, @linea, @caja, @toma, @sonda;
END
CLOSE c; DEALLOCATE c;

-- Sondas: CERO-010, CERO-011 y los nuevos con sonda
DECLARE @s TABLE (cod VARCHAR(30), rom VARCHAR(16));
INSERT @s SELECT 'CERO-0' + CAST(n AS VARCHAR(3)), '28FACE0000000' + RIGHT('000' + CAST(n AS VARCHAR(3)), 3)
          FROM (SELECT 10 AS n UNION ALL SELECT 11) x;
INSERT @s SELECT 'CERO-0' + CAST(n AS VARCHAR(3)), '28FACE0000000' + RIGHT('000' + CAST(n AS VARCHAR(3)), 3)
          FROM @plan WHERE sonda = 1;

DECLARE @cd VARCHAR(30);
DECLARE c2 CURSOR LOCAL FAST_FORWARD FOR SELECT cod, rom FROM @s ORDER BY cod;
OPEN c2; FETCH NEXT FROM c2 INTO @cd, @rom;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.Sondas WHERE rom = @rom)
        EXEC dbo.sp_vx_sonda_registrar @admin, @rom, @cd;
    EXEC dbo.sp_vx_sonda_asignar @admin, @rom, @cd, @m;
    FETCH NEXT FROM c2 INTO @cd, @rom;
END
CLOSE c2; DEALLOCATE c2;

-- Variedad: cajas ACTIVA_SIN_NODO (sin CEROS; su linea conserva los 3 CEROS en otras cajas con nodo)
EXEC dbo.sp_vx_nodo_retirar_caja @admin, 'FACE00000508', @m;   -- L5-C08
EXEC dbo.sp_vx_nodo_retirar_caja @admin, 'FACE00000207', @m;   -- L2-C07
GO

-- Resumen
SELECT e.codigo, c.codigo AS caja, t.numero AS toma, s.rom AS sonda
FROM dbo.EquiposCero e
LEFT JOIN dbo.TomaInversorHistorial h ON h.equipo_id = e.equipo_id AND h.hasta IS NULL
LEFT JOIN dbo.Tomas t ON t.toma_id = h.toma_id
LEFT JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
LEFT JOIN dbo.AsignacionSondaCero sa ON sa.equipo_id = e.equipo_id AND sa.hasta IS NULL
LEFT JOIN dbo.Sondas s ON s.sonda_id = sa.sonda_id
ORDER BY e.codigo;
GO
