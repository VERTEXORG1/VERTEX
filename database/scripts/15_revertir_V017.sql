SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 15_revertir_V017.sql
-- Deja la base como estaba antes de V017 (plantas, lineas, jerarquia multiplanta).
-- Orden: revertir antes V018, V019 y V020 (dependen de las tablas de V017).
-- BORRA TramosLinea, PuntosAcceso, CatalogosValores y las filas de Lineas: respaldar antes.
-- Falla a proposito si ya hay mas de 6 lineas, 10 cajas por linea o 8 tomas por caja (restaurar el respaldo).
-- Areas.activo NO se quita (existe desde V002). Re-ejecutable.
-- Ejecutar con un login con escritura.
-- ============================================================
SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.Equipos', 'U') IS NOT NULL
    THROW 50017, N'Revertir antes V018 (la tabla Equipos depende de V017).', 1;
GO

-- 1. ProduccionLotes y GraficasMensuales: de linea_id a linea
IF COL_LENGTH('dbo.ProduccionLotes', 'linea_id') IS NOT NULL
BEGIN
    IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_ProdLotes_en_proceso' AND object_id = OBJECT_ID('dbo.ProduccionLotes'))
        DROP INDEX UX_ProdLotes_en_proceso ON dbo.ProduccionLotes;
    IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_ProdLotes_linea_estado' AND object_id = OBJECT_ID('dbo.ProduccionLotes'))
        DROP INDEX IX_ProdLotes_linea_estado ON dbo.ProduccionLotes;
    IF OBJECT_ID(N'dbo.FK_ProdLotes_linea') IS NOT NULL
        ALTER TABLE dbo.ProduccionLotes DROP CONSTRAINT FK_ProdLotes_linea;
    ALTER TABLE dbo.ProduccionLotes DROP COLUMN linea_id;
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'UX_ProdLotes_en_proceso' AND object_id = OBJECT_ID('dbo.ProduccionLotes'))
    CREATE UNIQUE INDEX UX_ProdLotes_en_proceso ON dbo.ProduccionLotes (linea) WHERE estado = 'EN_PROCESO';
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_ProdLotes_linea_estado' AND object_id = OBJECT_ID('dbo.ProduccionLotes'))
    CREATE INDEX IX_ProdLotes_linea_estado ON dbo.ProduccionLotes (linea, estado, inicio_prog);
IF OBJECT_ID(N'dbo.CK_ProdLotes_linea') IS NULL
    ALTER TABLE dbo.ProduccionLotes ADD CONSTRAINT CK_ProdLotes_linea CHECK (linea BETWEEN 1 AND 6);
GO
IF COL_LENGTH('dbo.GraficasMensuales', 'linea_id') IS NOT NULL
BEGIN
    IF OBJECT_ID(N'dbo.PK_GraficasMensuales') IS NOT NULL
        ALTER TABLE dbo.GraficasMensuales DROP CONSTRAINT PK_GraficasMensuales;
    IF OBJECT_ID(N'dbo.FK_GrafMens_linea') IS NOT NULL
        ALTER TABLE dbo.GraficasMensuales DROP CONSTRAINT FK_GrafMens_linea;
    ALTER TABLE dbo.GraficasMensuales DROP COLUMN linea_id;
END
GO
IF OBJECT_ID(N'dbo.PK_GraficasMensuales') IS NULL
    ALTER TABLE dbo.GraficasMensuales ADD CONSTRAINT PK_GraficasMensuales PRIMARY KEY (mes, linea);
IF OBJECT_ID(N'dbo.CK_GrafMensuales_linea') IS NULL
    ALTER TABLE dbo.GraficasMensuales ADD CONSTRAINT CK_GrafMensuales_linea CHECK (linea BETWEEN 1 AND 6);
GO

-- 2. Nodos y Dispositivos
IF OBJECT_ID(N'dbo.UQ_Nodos_dispositivo') IS NOT NULL
    ALTER TABLE dbo.Nodos DROP CONSTRAINT UQ_Nodos_dispositivo;
GO
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Nodos') AND name = 'dispositivo_id' AND is_nullable = 0)
    ALTER TABLE dbo.Nodos ALTER COLUMN dispositivo_id UNIQUEIDENTIFIER NULL;
GO
-- se sueltan los Dispositivos NODO; los que no tienen dependientes se borran, los demas quedan inactivos
UPDATE n SET dispositivo_id = NULL
FROM dbo.Nodos n JOIN dbo.Dispositivos d ON d.dispositivo_id = n.dispositivo_id
WHERE d.tipo = 'NODO';
GO
DELETE d FROM dbo.Dispositivos d
WHERE d.tipo = 'NODO'
  AND NOT EXISTS (SELECT 1 FROM dbo.PaquetesAdquisicion x WHERE x.dispositivo_id = d.dispositivo_id)
  AND NOT EXISTS (SELECT 1 FROM dbo.RegistrosOriginales x WHERE x.dispositivo_id = d.dispositivo_id)
  AND NOT EXISTS (SELECT 1 FROM dbo.Sensores x WHERE x.dispositivo_id = d.dispositivo_id);
UPDATE dbo.Dispositivos SET activo = 0 WHERE tipo = 'NODO';
GO
IF OBJECT_ID(N'dbo.CK_Disp_tipo') IS NOT NULL
    ALTER TABLE dbo.Dispositivos DROP CONSTRAINT CK_Disp_tipo;
GO
IF EXISTS (SELECT 1 FROM dbo.Dispositivos WHERE tipo = 'NODO')
    ALTER TABLE dbo.Dispositivos WITH NOCHECK ADD CONSTRAINT CK_Disp_tipo CHECK (tipo IN ('SIMULADOR', 'GATEWAY', 'PLC', 'SENSOR_STANDALONE'));
ELSE
    ALTER TABLE dbo.Dispositivos ADD CONSTRAINT CK_Disp_tipo CHECK (tipo IN ('SIMULADOR', 'GATEWAY', 'PLC', 'SENSOR_STANDALONE'));
GO
IF OBJECT_ID(N'dbo.CK_Nodos_tipo') IS NOT NULL ALTER TABLE dbo.Nodos DROP CONSTRAINT CK_Nodos_tipo;
IF OBJECT_ID(N'dbo.DF_Nodos_tipo') IS NOT NULL ALTER TABLE dbo.Nodos DROP CONSTRAINT DF_Nodos_tipo;
IF OBJECT_ID(N'dbo.UQ_Nodos_num')  IS NOT NULL ALTER TABLE dbo.Nodos DROP CONSTRAINT UQ_Nodos_num;
GO
IF COL_LENGTH('dbo.Nodos', 'tipo') IS NOT NULL ALTER TABLE dbo.Nodos DROP COLUMN tipo;
IF COL_LENGTH('dbo.Nodos', 'ultimo_contacto') IS NOT NULL ALTER TABLE dbo.Nodos DROP COLUMN ultimo_contacto;
IF COL_LENGTH('dbo.Nodos', 'nodo_num') IS NOT NULL ALTER TABLE dbo.Nodos DROP COLUMN nodo_num;
GO

-- 3. Tomas
IF OBJECT_ID(N'dbo.UQ_Tomas_num') IS NOT NULL ALTER TABLE dbo.Tomas DROP CONSTRAINT UQ_Tomas_num;
GO
IF COL_LENGTH('dbo.Tomas', 'toma_num') IS NOT NULL ALTER TABLE dbo.Tomas DROP COLUMN toma_num;
GO
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Tomas_numero' AND parent_object_id = OBJECT_ID('dbo.Tomas') AND definition NOT LIKE '%(8)%')
    ALTER TABLE dbo.Tomas DROP CONSTRAINT CK_Tomas_numero;
IF OBJECT_ID(N'dbo.CK_Tomas_numero') IS NULL
    ALTER TABLE dbo.Tomas ADD CONSTRAINT CK_Tomas_numero CHECK (numero BETWEEN 1 AND 8);
GO

-- 4. CajasInversores
IF OBJECT_ID(N'dbo.UQ_Cajas_linea_pos')    IS NOT NULL ALTER TABLE dbo.CajasInversores DROP CONSTRAINT UQ_Cajas_linea_pos;
IF OBJECT_ID(N'dbo.UQ_Cajas_linea_codigo') IS NOT NULL ALTER TABLE dbo.CajasInversores DROP CONSTRAINT UQ_Cajas_linea_codigo;
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Cajas_posicion' AND parent_object_id = OBJECT_ID('dbo.CajasInversores') AND definition NOT LIKE '%(10)%')
    ALTER TABLE dbo.CajasInversores DROP CONSTRAINT CK_Cajas_posicion;
GO
IF OBJECT_ID(N'dbo.UQ_Cajas_linea_posicion') IS NULL ALTER TABLE dbo.CajasInversores ADD CONSTRAINT UQ_Cajas_linea_posicion UNIQUE (linea, posicion);
IF OBJECT_ID(N'dbo.UQ_Cajas_codigo')         IS NULL ALTER TABLE dbo.CajasInversores ADD CONSTRAINT UQ_Cajas_codigo UNIQUE (codigo);
IF OBJECT_ID(N'dbo.CK_Cajas_linea')          IS NULL ALTER TABLE dbo.CajasInversores ADD CONSTRAINT CK_Cajas_linea CHECK (linea BETWEEN 1 AND 6);
IF OBJECT_ID(N'dbo.CK_Cajas_posicion')       IS NULL ALTER TABLE dbo.CajasInversores ADD CONSTRAINT CK_Cajas_posicion CHECK (posicion BETWEEN 1 AND 10);
GO
IF OBJECT_ID(N'dbo.FK_Cajas_tramo') IS NOT NULL ALTER TABLE dbo.CajasInversores DROP CONSTRAINT FK_Cajas_tramo;
IF OBJECT_ID(N'dbo.FK_Cajas_linea') IS NOT NULL ALTER TABLE dbo.CajasInversores DROP CONSTRAINT FK_Cajas_linea;
IF OBJECT_ID(N'dbo.UQ_Cajas_num')   IS NOT NULL ALTER TABLE dbo.CajasInversores DROP CONSTRAINT UQ_Cajas_num;
GO
IF COL_LENGTH('dbo.CajasInversores', 'tramo_id') IS NOT NULL ALTER TABLE dbo.CajasInversores DROP COLUMN tramo_id;
IF COL_LENGTH('dbo.CajasInversores', 'linea_id') IS NOT NULL ALTER TABLE dbo.CajasInversores DROP COLUMN linea_id;
IF COL_LENGTH('dbo.CajasInversores', 'caja_num') IS NOT NULL ALTER TABLE dbo.CajasInversores DROP COLUMN caja_num;
IF COL_LENGTH('dbo.CajasInversores', 'guardamotor_riel') IS NOT NULL ALTER TABLE dbo.CajasInversores DROP COLUMN guardamotor_riel;
GO

-- 5. Tablas nuevas
DROP TABLE IF EXISTS dbo.PuntosAcceso;
DROP TABLE IF EXISTS dbo.TramosLinea;
GO

-- 6. Lineas (se vacian)
IF OBJECT_ID(N'dbo.UQ_Lineas_planta_numero') IS NOT NULL ALTER TABLE dbo.Lineas DROP CONSTRAINT UQ_Lineas_planta_numero;
IF OBJECT_ID(N'dbo.UQ_Lineas_planta_codigo') IS NOT NULL ALTER TABLE dbo.Lineas DROP CONSTRAINT UQ_Lineas_planta_codigo;
IF OBJECT_ID(N'dbo.CK_Lineas_numero')        IS NOT NULL ALTER TABLE dbo.Lineas DROP CONSTRAINT CK_Lineas_numero;
GO
DELETE FROM dbo.Lineas;
GO
IF OBJECT_ID(N'dbo.UQ_Lineas_codigo') IS NULL ALTER TABLE dbo.Lineas ADD CONSTRAINT UQ_Lineas_codigo UNIQUE (codigo);
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Lineas') AND name = 'area_id' AND is_nullable = 0)
    ALTER TABLE dbo.Lineas ALTER COLUMN area_id UNIQUEIDENTIFIER NULL;
IF OBJECT_ID(N'dbo.FK_Lineas_planta') IS NOT NULL ALTER TABLE dbo.Lineas DROP CONSTRAINT FK_Lineas_planta;
IF OBJECT_ID(N'dbo.FK_Lineas_lado')   IS NOT NULL ALTER TABLE dbo.Lineas DROP CONSTRAINT FK_Lineas_lado;
IF OBJECT_ID(N'dbo.UQ_Lineas_num')    IS NOT NULL ALTER TABLE dbo.Lineas DROP CONSTRAINT UQ_Lineas_num;
GO
IF COL_LENGTH('dbo.Lineas', 'planta_id')     IS NOT NULL ALTER TABLE dbo.Lineas DROP COLUMN planta_id;
IF COL_LENGTH('dbo.Lineas', 'numero')        IS NOT NULL ALTER TABLE dbo.Lineas DROP COLUMN numero;
IF COL_LENGTH('dbo.Lineas', 'lado_valor_id') IS NOT NULL ALTER TABLE dbo.Lineas DROP COLUMN lado_valor_id;
IF COL_LENGTH('dbo.Lineas', 'centro_costo')  IS NOT NULL ALTER TABLE dbo.Lineas DROP COLUMN centro_costo;
IF COL_LENGTH('dbo.Lineas', 'linea_num')     IS NOT NULL ALTER TABLE dbo.Lineas DROP COLUMN linea_num;
GO

-- 7. Areas: nombres y estado anteriores; UQ global
UPDATE dbo.Areas SET codigo = 'SEL_AUTO', nombre = N'Selecci' + NCHAR(243) + N'n Autom' + NCHAR(225) + N'tica',
       descripcion = N'Clasificacion automatica de piezas'
WHERE codigo = 'SELECCION_EMPAQUE' AND area_id = '22222222-2222-2222-2222-222222222206';
UPDATE dbo.Areas SET activo = 1 WHERE codigo IN ('EMPACADO', 'TRANSPORTE');
DELETE a FROM dbo.Areas a
WHERE a.codigo IN ('SEMIELABORADOS', 'MANTENIMIENTO')
  AND NOT EXISTS (SELECT 1 FROM dbo.Lineas x WHERE x.area_id = a.area_id)
  AND NOT EXISTS (SELECT 1 FROM dbo.UsuarioAreas x WHERE x.area_id = a.area_id)
  AND NOT EXISTS (SELECT 1 FROM dbo.EquiposCero x WHERE x.area_id = a.area_id);
GO
IF OBJECT_ID(N'dbo.UQ_Areas_planta_codigo') IS NOT NULL ALTER TABLE dbo.Areas DROP CONSTRAINT UQ_Areas_planta_codigo;
GO
IF OBJECT_ID(N'dbo.UQ_Areas_codigo') IS NULL ALTER TABLE dbo.Areas ADD CONSTRAINT UQ_Areas_codigo UNIQUE (codigo);
IF OBJECT_ID(N'dbo.DF_Areas_totalizador') IS NOT NULL ALTER TABLE dbo.Areas DROP CONSTRAINT DF_Areas_totalizador;
GO
IF COL_LENGTH('dbo.Areas', 'tiene_totalizador') IS NOT NULL ALTER TABLE dbo.Areas DROP COLUMN tiene_totalizador;
GO

-- 8. Plantas: codigo y nombre originales; quitar columnas
UPDATE dbo.Plantas SET codigo = 'CI-BOG', nombre = N'Cer' + NCHAR(225) + N'mica Italia - Bogot' + NCHAR(225)
WHERE codigo = 'CI-CUC' AND planta_id = 'AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA';
GO
IF OBJECT_ID(N'dbo.UQ_Plantas_num')     IS NOT NULL ALTER TABLE dbo.Plantas DROP CONSTRAINT UQ_Plantas_num;
IF OBJECT_ID(N'dbo.DF_Plantas_tz')      IS NOT NULL ALTER TABLE dbo.Plantas DROP CONSTRAINT DF_Plantas_tz;
IF OBJECT_ID(N'dbo.DF_Plantas_moneda')  IS NOT NULL ALTER TABLE dbo.Plantas DROP CONSTRAINT DF_Plantas_moneda;
IF OBJECT_ID(N'dbo.DF_Plantas_247')     IS NOT NULL ALTER TABLE dbo.Plantas DROP CONSTRAINT DF_Plantas_247;
GO
IF COL_LENGTH('dbo.Plantas', 'planta_num')   IS NOT NULL ALTER TABLE dbo.Plantas DROP COLUMN planta_num;
IF COL_LENGTH('dbo.Plantas', 'ciudad')       IS NOT NULL ALTER TABLE dbo.Plantas DROP COLUMN ciudad;
IF COL_LENGTH('dbo.Plantas', 'zona_horaria') IS NOT NULL ALTER TABLE dbo.Plantas DROP COLUMN zona_horaria;
IF COL_LENGTH('dbo.Plantas', 'moneda')       IS NOT NULL ALTER TABLE dbo.Plantas DROP COLUMN moneda;
IF COL_LENGTH('dbo.Plantas', 'opera_24_7')   IS NOT NULL ALTER TABLE dbo.Plantas DROP COLUMN opera_24_7;
GO

-- 9. Catalogo
DROP TABLE IF EXISTS dbo.CatalogosValores;
GO

-- [S2] etapa 3: quita las acciones de auditoria agregadas por esta migracion
IF OBJECT_ID('dbo.AuditoriaAcciones', 'U') IS NOT NULL DELETE FROM dbo.AuditoriaAcciones WHERE accion IN ('PLANTA_GUARDAR','AREA_GUARDAR','LINEA_GUARDAR','TRAMO_GUARDAR','CAJA_GUARDAR','CATALOGO_VALOR_GUARDAR','PUNTO_ACCESO_GUARDAR');
GO

DELETE FROM dbo.schema_migrations WHERE version = 'V017';
PRINT '-- V017 revertida.';
GO
