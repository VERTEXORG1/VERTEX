SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 16_revertir_V018.sql
-- Deja la base como estaba antes de V018 (equipos genericos, inversores por modelo, roles, placas, componentes).
-- Orden: revertir antes V020 y V019 (y las posteriores). Respaldar antes: borra roles, componentes, mapa y modelos.
-- Los valores de placa que V018 escribio en columnas que ya existian (Motores.modelo, potencia_kw, rpm_nominal) se ponen
-- en NULL: los valores anteriores no se pueden recuperar sin el respaldo.
-- Falla a proposito si hay equipos de otro tipo que CERO, o un CERO con dos sondas o dos tomas abiertas (cerrarlas antes).
-- TiposEquipo NO se borra (viene de V002). Re-ejecutable.
-- ============================================================
SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.UmbralesInversor', 'U') IS NOT NULL OR OBJECT_ID('dbo.LecturasInversor5min', 'U') IS NOT NULL
    THROW 50018, N'Revertir antes V019 y V020 (dependen de ModelosInversor, Inversores y Equipos).', 1;
GO
IF OBJECT_ID('dbo.Equipos', 'U') IS NOT NULL
   AND EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Equipos') AND name = 'tipo_equipo_num')
BEGIN
    DECLARE @otros INT;
    EXEC sp_executesql N'SELECT @n = COUNT(*) FROM dbo.Equipos e JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num WHERE t.codigo <> ''CERO''',
         N'@n INT OUTPUT', @n = @otros OUTPUT;
    IF @otros > 0
        THROW 50019, N'Hay equipos que no son CERO: restaurar el respaldo en vez de revertir.', 1;
END
GO

-- 1. Tablas nuevas de componentes y roles
DROP TRIGGER IF EXISTS dbo.TR_EqComp_no_borrar;
DROP TRIGGER IF EXISTS dbo.TR_EqRol_no_borrar;
DROP TABLE IF EXISTS dbo.EquipoComponenteHistorial;
DROP TABLE IF EXISTS dbo.Componentes;
DROP TABLE IF EXISTS dbo.TiposComponente;
DROP TABLE IF EXISTS dbo.EquipoRolHistorial;
GO

-- 2. TomaInversorHistorial, AsignacionSondaCero, EquipoMotorHistorial
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_TomaInv_equipo_motor_abierto' AND object_id = OBJECT_ID('dbo.TomaInversorHistorial'))
    DROP INDEX UX_TomaInv_equipo_motor_abierto ON dbo.TomaInversorHistorial;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_TomaInv_cero_abierto' AND object_id = OBJECT_ID('dbo.TomaInversorHistorial'))
    CREATE UNIQUE INDEX UX_TomaInv_cero_abierto ON dbo.TomaInversorHistorial (equipo_id) WHERE hasta IS NULL AND equipo_id IS NOT NULL;
GO
IF OBJECT_ID(N'dbo.FK_TomaInv_motor') IS NOT NULL ALTER TABLE dbo.TomaInversorHistorial DROP CONSTRAINT FK_TomaInv_motor;
GO
IF COL_LENGTH('dbo.TomaInversorHistorial', 'motor_id') IS NOT NULL ALTER TABLE dbo.TomaInversorHistorial DROP COLUMN motor_id;
GO
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_AsigSC_equipo_funcion_abierta' AND object_id = OBJECT_ID('dbo.AsignacionSondaCero'))
    DROP INDEX UX_AsigSC_equipo_funcion_abierta ON dbo.AsignacionSondaCero;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_AsigSC_cero_abierta' AND object_id = OBJECT_ID('dbo.AsignacionSondaCero'))
    CREATE UNIQUE INDEX UX_AsigSC_cero_abierta ON dbo.AsignacionSondaCero (equipo_id) WHERE hasta IS NULL;
GO
IF OBJECT_ID(N'dbo.FK_AsigSC_funcion') IS NOT NULL ALTER TABLE dbo.AsignacionSondaCero DROP CONSTRAINT FK_AsigSC_funcion;
GO
IF COL_LENGTH('dbo.AsignacionSondaCero', 'funcion_motor_id') IS NOT NULL ALTER TABLE dbo.AsignacionSondaCero DROP COLUMN funcion_motor_id;
GO
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_EMHist_equipo_funcion' AND object_id = OBJECT_ID('dbo.EquipoMotorHistorial'))
    DROP INDEX UX_EMHist_equipo_funcion ON dbo.EquipoMotorHistorial;
GO
IF OBJECT_ID(N'dbo.FK_EMHist_funcion') IS NOT NULL ALTER TABLE dbo.EquipoMotorHistorial DROP CONSTRAINT FK_EMHist_funcion;
GO
IF COL_LENGTH('dbo.EquipoMotorHistorial', 'funcion_motor_id') IS NOT NULL ALTER TABLE dbo.EquipoMotorHistorial DROP COLUMN funcion_motor_id;
GO

-- 3. Motores: valores de placa sembrados y columnas nuevas
IF COL_LENGTH('dbo.Motores', 'marca') IS NOT NULL
    EXEC (N'UPDATE dbo.Motores SET modelo = NULL, potencia_kw = NULL, rpm_nominal = NULL WHERE marca IN (N''Cemer'', N''Techtop'') AND placa_verificada = 1');
GO
IF OBJECT_ID(N'dbo.CK_Motores_placa')    IS NOT NULL ALTER TABLE dbo.Motores DROP CONSTRAINT CK_Motores_placa;
IF OBJECT_ID(N'dbo.CK_Motores_conexion') IS NOT NULL ALTER TABLE dbo.Motores DROP CONSTRAINT CK_Motores_conexion;
IF OBJECT_ID(N'dbo.FK_Motores_funcion')  IS NOT NULL ALTER TABLE dbo.Motores DROP CONSTRAINT FK_Motores_funcion;
IF OBJECT_ID(N'dbo.DF_Motores_reductor') IS NOT NULL ALTER TABLE dbo.Motores DROP CONSTRAINT DF_Motores_reductor;
IF OBJECT_ID(N'dbo.DF_Motores_placa')    IS NOT NULL ALTER TABLE dbo.Motores DROP CONSTRAINT DF_Motores_placa;
GO
DECLARE @sql NVARCHAR(MAX) = N'';
SELECT @sql += N'ALTER TABLE dbo.Motores DROP COLUMN ' + QUOTENAME(c.name) + N';'
FROM sys.columns c
WHERE c.object_id = OBJECT_ID('dbo.Motores')
  AND c.name IN (N'funcion_motor_id', N'tiene_reductor', N'corriente_nominal_a', N'voltaje_nominal_v', N'frecuencia_nominal_hz', N'polos',
                 N'factor_potencia', N'eficiencia_pct', N'factor_servicio', N'placa_verificada', N'conexion', N'regimen_alterno_json',
                 N'marca', N'corriente_nominal_alt_a', N'voltaje_trabajo_v', N'clase_eficiencia', N'montaje', N'ip', N'clase_aislamiento',
                 N'servicio', N'rodamiento_de', N'rodamiento_nde', N'peso_kg', N'fabricado');
EXEC (@sql);
GO

-- 4. Inversores y modelos: vuelven PerfilesRegistros / PerfilRegistroVariables y Inversores.perfil_id
DROP VIEW IF EXISTS dbo.PerfilRegistroVariables;
DROP VIEW IF EXISTS dbo.PerfilesRegistros;
GO
IF OBJECT_ID('dbo.PerfilesRegistros_V012', 'U') IS NOT NULL AND OBJECT_ID('dbo.PerfilesRegistros', 'U') IS NULL
    EXEC sp_rename 'dbo.PerfilesRegistros_V012', 'PerfilesRegistros';
IF OBJECT_ID('dbo.PerfilRegistroVariables_V012', 'U') IS NOT NULL AND OBJECT_ID('dbo.PerfilRegistroVariables', 'U') IS NULL
    EXEC sp_rename 'dbo.PerfilRegistroVariables_V012', 'PerfilRegistroVariables';
GO
IF COL_LENGTH('dbo.Inversores', 'perfil_id') IS NULL AND OBJECT_ID('dbo.PerfilesRegistros', 'U') IS NOT NULL
    ALTER TABLE dbo.Inversores ADD perfil_id UNIQUEIDENTIFIER NULL CONSTRAINT FK_Inv_perfil FOREIGN KEY REFERENCES dbo.PerfilesRegistros (perfil_id);
GO
IF COL_LENGTH('dbo.Inversores', 'modelo_inversor_id') IS NOT NULL AND COL_LENGTH('dbo.Inversores', 'perfil_id') IS NOT NULL
    EXEC (N'UPDATE i SET perfil_id = p.perfil_id
            FROM dbo.Inversores i
            JOIN dbo.ModelosInversor m ON m.modelo_inversor_id = i.modelo_inversor_id
            JOIN dbo.PerfilesRegistros p ON p.modelo_inversor = m.modelo
            WHERE i.perfil_id IS NULL');
GO
IF OBJECT_ID(N'dbo.FK_Inv_modelo') IS NOT NULL ALTER TABLE dbo.Inversores DROP CONSTRAINT FK_Inv_modelo;
IF OBJECT_ID(N'dbo.FK_Inv_motor')  IS NOT NULL ALTER TABLE dbo.Inversores DROP CONSTRAINT FK_Inv_motor;
IF OBJECT_ID(N'dbo.CK_Inv_modbus') IS NOT NULL ALTER TABLE dbo.Inversores DROP CONSTRAINT CK_Inv_modbus;
IF OBJECT_ID(N'dbo.UQ_Inv_num')    IS NOT NULL ALTER TABLE dbo.Inversores DROP CONSTRAINT UQ_Inv_num;
GO
DECLARE @sql NVARCHAR(MAX) = N'';
SELECT @sql += N'ALTER TABLE dbo.Inversores DROP COLUMN ' + QUOTENAME(c.name) + N';'
FROM sys.columns c
WHERE c.object_id = OBJECT_ID('dbo.Inversores')
  AND c.name IN (N'inversor_num', N'modelo_inversor_id', N'corriente_nominal_ca', N'corriente_motor_programada_ca', N'direccion_modbus',
                 N'potencia_kw', N'firmware', N'motor_id');
EXEC (@sql);
GO
DROP TRIGGER IF EXISTS dbo.TR_MapaReg_no_borrar;
DROP TABLE IF EXISTS dbo.CodigosFallaInversor;
DROP TABLE IF EXISTS dbo.MapaRegistrosInversor;
DROP TABLE IF EXISTS dbo.ModelosInversor;
GO

-- 5. Equipos -> EquiposCero
DROP TRIGGER IF EXISTS dbo.TR_EquiposCero_insertar;
DROP VIEW IF EXISTS dbo.EquiposCero;
GO
IF OBJECT_ID(N'dbo.FK_Equipos_tipo_num') IS NOT NULL ALTER TABLE dbo.Equipos DROP CONSTRAINT FK_Equipos_tipo_num;
IF OBJECT_ID(N'dbo.FK_Equipos_planta')   IS NOT NULL ALTER TABLE dbo.Equipos DROP CONSTRAINT FK_Equipos_planta;
IF OBJECT_ID(N'dbo.FK_Equipos_tramo')    IS NOT NULL ALTER TABLE dbo.Equipos DROP CONSTRAINT FK_Equipos_tramo;
IF OBJECT_ID(N'dbo.UQ_Equipos_num')      IS NOT NULL ALTER TABLE dbo.Equipos DROP CONSTRAINT UQ_Equipos_num;
IF OBJECT_ID(N'dbo.DF_EqCero_postdata')  IS NOT NULL ALTER TABLE dbo.Equipos DROP CONSTRAINT DF_EqCero_postdata;
GO
DECLARE @sql NVARCHAR(MAX) = N'';
SELECT @sql += N'ALTER TABLE dbo.Equipos DROP COLUMN ' + QUOTENAME(c.name) + N';'
FROM sys.columns c
WHERE c.object_id = OBJECT_ID('dbo.Equipos')
  AND c.name IN (N'tipo_equipo_num', N'planta_id', N'tramo_id', N'equipo_num', N'tiene_postdata');
EXEC (@sql);
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Equipos') AND name = 'perfil_id' AND is_nullable = 0)
    ALTER TABLE dbo.Equipos ALTER COLUMN perfil_id UNIQUEIDENTIFIER NULL;
GO
IF OBJECT_ID('dbo.Equipos', 'U') IS NOT NULL AND OBJECT_ID('dbo.EquiposCero', 'U') IS NULL
    EXEC sp_rename 'dbo.Equipos', 'EquiposCero';
GO

-- 6. Perfiles y funciones
DROP TABLE IF EXISTS dbo.PerfilesEquipoFuncion;
GO
DELETE FROM dbo.PerfilesEquipo WHERE codigo IN ('CERO_DOBLE', 'MOTOR_TRAMO');
UPDATE dbo.PerfilesEquipo SET codigo = 'CERO_ESTANDAR', nombre = N'CERO Est' + NCHAR(225) + N'ndar'
WHERE codigo = 'CERO_SIMPLE' AND perfil_id = '33333333-3333-3333-3333-333333333302';
GO
IF OBJECT_ID(N'dbo.FK_Perfiles_tipo_num')    IS NOT NULL ALTER TABLE dbo.PerfilesEquipo DROP CONSTRAINT FK_Perfiles_tipo_num;
IF OBJECT_ID(N'dbo.DF_Perfiles_motores')     IS NOT NULL ALTER TABLE dbo.PerfilesEquipo DROP CONSTRAINT DF_Perfiles_motores;
IF OBJECT_ID(N'dbo.DF_Perfiles_sondas')      IS NOT NULL ALTER TABLE dbo.PerfilesEquipo DROP CONSTRAINT DF_Perfiles_sondas;
IF OBJECT_ID(N'dbo.DF_Perfiles_tomas')       IS NOT NULL ALTER TABLE dbo.PerfilesEquipo DROP CONSTRAINT DF_Perfiles_tomas;
GO
DECLARE @sql NVARCHAR(MAX) = N'';
SELECT @sql += N'ALTER TABLE dbo.PerfilesEquipo DROP COLUMN ' + QUOTENAME(c.name) + N';'
FROM sys.columns c
WHERE c.object_id = OBJECT_ID('dbo.PerfilesEquipo')
  AND c.name IN (N'tipo_equipo_num', N'motores_esperados', N'sondas_esperadas', N'tomas_esperadas');
EXEC (@sql);
GO
DROP TABLE IF EXISTS dbo.FuncionesMotor;
GO

-- 7. TiposEquipo (la tabla se queda)
DELETE t FROM dbo.TiposEquipo t
WHERE t.codigo = 'MOTOR_TRAMO_CORREA' AND NOT EXISTS (SELECT 1 FROM dbo.EquiposCero e WHERE e.tipo_equipo_id = t.tipo_equipo_id);
GO
IF OBJECT_ID(N'dbo.UQ_TipEq_num')   IS NOT NULL ALTER TABLE dbo.TiposEquipo DROP CONSTRAINT UQ_TipEq_num;
IF OBJECT_ID(N'dbo.DF_TipEq_movil') IS NOT NULL ALTER TABLE dbo.TiposEquipo DROP CONSTRAINT DF_TipEq_movil;
IF OBJECT_ID(N'dbo.DF_TipEq_roles') IS NOT NULL ALTER TABLE dbo.TiposEquipo DROP CONSTRAINT DF_TipEq_roles;
GO
DECLARE @sql NVARCHAR(MAX) = N'';
SELECT @sql += N'ALTER TABLE dbo.TiposEquipo DROP COLUMN ' + QUOTENAME(c.name) + N';'
FROM sys.columns c
WHERE c.object_id = OBJECT_ID('dbo.TiposEquipo')
  AND c.name IN (N'tipo_equipo_num', N'es_movil', N'usa_roles', N'prefijo_codigo');
EXEC (@sql);
GO

-- [S2] etapa 3: quita las acciones de auditoria agregadas por esta migracion
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL DELETE FROM dbo.AuditoriaAcciones WHERE accion IN ('TIPO_EQUIPO_GUARDAR','FUNCION_MOTOR_GUARDAR','PERFIL_EQUIPO_GUARDAR','MODELO_INVERSOR_GUARDAR','MAPA_REGISTROS_GUARDAR','CODIGO_FALLA_GUARDAR','TIPO_COMPONENTE_GUARDAR','COMPONENTE_GUARDAR','EQUIPO_GUARDAR','MOTOR_GUARDAR','EQUIPO_ROL_CAMBIAR');
GO

DELETE FROM dbo.schema_migrations WHERE version = 'V018';
PRINT '-- V018 revertida.';
GO
