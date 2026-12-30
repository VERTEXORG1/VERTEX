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
-- V106__empresas_areas_y_punto.sql
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador, despues de V105 y ANTES de los procedimientos V106:
--   sqlcmd -S localhost -C -d <BASE> -I -f 65001 -b -i V106__empresas_areas_y_punto.sql
-- QUE HACE (idempotente, todo en una transaccion: si algo no cuadra no cambia nada):
--   1. planta.Empresas (fila 1: Ceramica Italia) y planta.Plantas.empresa_id NOT NULL con llave foranea.
--   2. Retira de planta.Secciones EMPACADO (repite SELECCION_EMPAQUE) y SEMIELABORADOS (solo agrupa PASTA y ESMALTE en pantalla), con los
--      permisos de ROL sobre ellas (se listan al correr). Se detiene si un sistema, una ubicacion o un permiso de USUARIO las usa.
--   3. Quita la columna de red.Inversores que repetia «activo» (nadie la leia) y los dos procedimientos y tres funciones con el nombre viejo de «punto».
--   4. «punto» en los datos: MovimientosEquipo.fuente, Variables.alcance, acciones de auditoria, notas y descripciones. La auditoria vieja no se toca.
-- DESPUES, enseguida: scripts/aplicar_funciones_vistas_y_procedimientos.ps1 -Base <BASE> -Aplicar (el servidor no funciona entre los dos pasos).
-- REVERSA: restaurar el respaldo previo, o a mano (los textos de notas no se devuelven):
--   los mismos UPDATE y CHECK del punto 4 al reves; reactivar las acciones de categoria TOMA y borrar las de categoria PUNTO;
--   ALTER TABLE red.Inversores ADD tiene_toma BIT NOT NULL CONSTRAINT DF_v2_Inversores_tiene_toma DEFAULT 1;  (valia 1 en las 240 filas)
--   SET IDENTITY_INSERT planta.Secciones ON (si la llave es IDENTITY) y volver a crear en la planta 1:
--     (1, EMPACADO, 'Empacado', orden 1, activa 0) y (9, SEMIELABORADOS, 'Semielaborados', orden 9, activa 1);
--   volver a dar EDITAR sobre SEMIELABORADOS a los 13 roles listados al correr;
--   ALTER TABLE planta.Plantas DROP CONSTRAINT FK_Plantas_Empresas; ALTER TABLE planta.Plantas DROP COLUMN empresa_id; DROP TABLE planta.Empresas;
--   DELETE sistema.MigracionesAplicadas WHERE version = N'V106';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY

IF DB_NAME() NOT IN (N'VERTEX_V2', N'VERTEX_DEMO')
    THROW 50899, N'V106: solo se ejecuta en VERTEX_V2 o VERTEX_DEMO.', 1;
IF OBJECT_ID(N'sistema.MigracionesAplicadas', N'U') IS NULL
   OR NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V105')
    THROW 50899, N'V106: falta V105 en sistema.MigracionesAplicadas (aplicar antes V105).', 1;

BEGIN TRANSACTION;

-- ---------- 1. Empresas ----------
IF OBJECT_ID(N'planta.Empresas', N'U') IS NULL
    CREATE TABLE planta.Empresas (
        empresa_id TINYINT       NOT NULL CONSTRAINT PK_Empresas PRIMARY KEY,
        codigo     VARCHAR(20)   NOT NULL CONSTRAINT UQ_Empresas_codigo UNIQUE,
        nombre     NVARCHAR(100) NOT NULL,
        nit        VARCHAR(20)   NULL,
        activa     BIT           NOT NULL CONSTRAINT DF_Empresas_activa DEFAULT 1);

EXEC sys.sp_executesql N'
IF NOT EXISTS (SELECT 1 FROM planta.Empresas)
    INSERT INTO planta.Empresas (empresa_id, codigo, nombre) VALUES (1, ''CI'', N''Cerámica Italia'');';

IF COL_LENGTH(N'planta.Plantas', N'empresa_id') IS NULL
BEGIN
    ALTER TABLE planta.Plantas ADD empresa_id TINYINT NULL;
    EXEC sys.sp_executesql N'UPDATE planta.Plantas SET empresa_id = 1;';
    EXEC sys.sp_executesql N'ALTER TABLE planta.Plantas ALTER COLUMN empresa_id TINYINT NOT NULL;';
    EXEC sys.sp_executesql N'ALTER TABLE planta.Plantas WITH CHECK ADD CONSTRAINT FK_Plantas_Empresas FOREIGN KEY (empresa_id) REFERENCES planta.Empresas (empresa_id);';
END

-- ---------- 2. Areas repetidas ----------
DECLARE @retirar TABLE (seccion_id INT NOT NULL PRIMARY KEY);
INSERT INTO @retirar SELECT seccion_id FROM planta.Secciones WHERE codigo IN ('EMPACADO', 'SEMIELABORADOS');

IF EXISTS (SELECT 1 FROM planta.Sistemas WHERE seccion_id IN (SELECT seccion_id FROM @retirar))
    THROW 50899, N'V106: hay sistemas en EMPACADO o SEMIELABORADOS; no se cambio nada.', 1;
IF EXISTS (SELECT 1 FROM planta.Ubicaciones WHERE seccion_id IN (SELECT seccion_id FROM @retirar))
    THROW 50899, N'V106: hay ubicaciones en EMPACADO o SEMIELABORADOS; no se cambio nada.', 1;
IF EXISTS (SELECT 1 FROM seguridad.Permisos WHERE usuario_id IS NOT NULL AND seccion_id IN (SELECT seccion_id FROM @retirar))
    THROW 50899, N'V106: hay permisos de usuario sobre EMPACADO o SEMIELABORADOS; no se cambio nada.', 1;

SELECT r.codigo AS rol, s.codigo AS area_retirada, p.nivel
FROM seguridad.Permisos p JOIN @retirar x ON x.seccion_id = p.seccion_id
JOIN planta.Secciones s ON s.seccion_id = p.seccion_id LEFT JOIN seguridad.Roles r ON r.rol_id = p.rol_id
ORDER BY r.codigo;

DELETE FROM seguridad.Permisos WHERE seccion_id IN (SELECT seccion_id FROM @retirar);
DELETE FROM planta.Secciones WHERE seccion_id IN (SELECT seccion_id FROM @retirar);

-- ---------- 3. Nombre viejo de «punto» ----------
IF COL_LENGTH(N'red.Inversores', N'tiene_toma') IS NOT NULL
BEGIN
    EXEC sys.sp_executesql N'
    IF EXISTS (SELECT 1 FROM red.Inversores WHERE tiene_toma <> activo)
        THROW 50899, N''V106: tiene_toma y activo no coinciden en algun inversor; no se cambio nada.'', 1;';
    IF OBJECT_ID(N'red.DF_v2_Inversores_tiene_toma', N'D') IS NOT NULL
        ALTER TABLE red.Inversores DROP CONSTRAINT DF_v2_Inversores_tiene_toma;
    ALTER TABLE red.Inversores DROP COLUMN tiene_toma;
END
DROP PROCEDURE IF EXISTS red.asignar_inversor_toma;
DROP PROCEDURE IF EXISTS red.configurar_toma;
DROP FUNCTION IF EXISTS red.conexion_en_instante_de_equipo;
DROP FUNCTION IF EXISTS red.conexiones_en_rango;
DROP FUNCTION IF EXISTS red.conexion_en_instante;

-- ---------- 4. «punto» en los datos ----------
ALTER TABLE planta.MovimientosEquipo DROP CONSTRAINT IF EXISTS CK_v2_Mov_fuente;
UPDATE planta.MovimientosEquipo SET fuente = 'PUNTO' WHERE fuente = 'TOMA';
ALTER TABLE planta.MovimientosEquipo WITH CHECK ADD CONSTRAINT CK_v2_Mov_fuente CHECK (fuente IN ('PUNTO', 'SONDA', 'BALIZA', 'MANUAL'));

ALTER TABLE red.Variables DROP CONSTRAINT IF EXISTS CK_v2_Variables_alcance;
UPDATE red.Variables SET alcance = 'PUNTO' WHERE alcance = 'TOMA';
ALTER TABLE red.Variables WITH CHECK ADD CONSTRAINT CK_v2_Variables_alcance CHECK (alcance IN ('LINEA', 'NODO', 'EQUIPO', 'MOTOR', 'PUNTO'));

-- Acciones de auditoria: nuevas con «punto»; las viejas quedan inactivas porque los registros antiguos las citan
INSERT INTO sistema.Catalogos (catalogo, codigo, nombre, orden, activo, categoria, area, origen)
SELECT c.catalogo, REPLACE(c.codigo, 'TOMA', 'PUNTO'), REPLACE(c.nombre, 'TOMA', 'PUNTO'), c.orden, 1, 'PUNTO', c.area, c.origen
FROM sistema.Catalogos c
WHERE c.catalogo = 'AUDITORIA_ACCION' AND c.categoria = 'TOMA'
  AND NOT EXISTS (SELECT 1 FROM sistema.Catalogos n WHERE n.catalogo = c.catalogo AND n.codigo = REPLACE(c.codigo, 'TOMA', 'PUNTO'));
UPDATE sistema.Catalogos SET activo = 0 WHERE catalogo = 'AUDITORIA_ACCION' AND categoria = 'TOMA' AND activo = 1;

-- Notas y descripciones (seguridad.Auditoria, sistema.EquivalenciasLlaves y sistema.MigracionesAplicadas son historial: no se tocan).
-- El disparador de Intervenciones se apaga solo aqui: cambiar un texto no debe marcar equipos para recalcular.
DECLARE @textos TABLE (n INT IDENTITY PRIMARY KEY, tabla NVARCHAR(100), columna SYSNAME);
INSERT INTO @textos (tabla, columna) VALUES
    (N'bandeja.AvisosBandeja', N'detalle'), (N'bandeja.CausasParo', N'firma'), (N'bandeja.Paros', N'nota'),
    (N'mantenimiento.CiclosMotor', N'motivo_inicio'), (N'mantenimiento.Intervenciones', N'motivo'), (N'planta.MovimientosEquipo', N'nota'),
    (N'planta.TiposEquipo', N'descripcion'), (N'planta.Ubicaciones', N'referencia'), (N'sistema.Parametros', N'descripcion');
DECLARE @i INT = 1, @sql NVARCHAR(MAX), @tabla NVARCHAR(100), @columna SYSNAME, @expr NVARCHAR(MAX);
ALTER TABLE mantenimiento.Intervenciones DISABLE TRIGGER TR_Intervenciones_estado_pendiente;
WHILE @i <= (SELECT MAX(n) FROM @textos)
BEGIN
    SELECT @tabla = tabla, @columna = columna FROM @textos WHERE n = @i;
    SET @expr = @columna + N' COLLATE Latin1_General_CS_AS';
    SET @expr = N'REPLACE(' + @expr + N', N''la misma toma'', N''el mismo punto'')';
    SET @expr = N'REPLACE(' + @expr + N', N''de la toma'', N''del punto'')';
    SET @expr = N'REPLACE(' + @expr + N', N''la toma'', N''el punto'')';
    SET @expr = N'REPLACE(' + @expr + N', N''una toma'', N''un punto'')';
    SET @expr = N'REPLACE(' + @expr + N', N''dos tomas'', N''dos puntos'')';
    SET @expr = N'REPLACE(' + @expr + N', N''su toma'', N''su punto'')';
    SET @expr = N'REPLACE(' + @expr + N', N''in toma'', N''in punto'')';
    SET @sql = N'UPDATE ' + @tabla + N' SET ' + @columna + N' = ' + @expr + N' WHERE ' + @columna + N' LIKE N''%toma%'' AND ' + @columna
             + N' COLLATE Latin1_General_CS_AS <> ' + @expr + N'; SELECT N''' + @tabla + N'.' + @columna + N''' AS texto_corregido, @@ROWCOUNT AS filas;';
    EXEC sys.sp_executesql @sql;
    SET @i += 1;
END
ALTER TABLE mantenimiento.Intervenciones ENABLE TRIGGER TR_Intervenciones_estado_pendiente;

IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V106')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V106', N'empresas_areas_y_punto', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V106__empresas_areas_y_punto'), 2)), 0);

COMMIT TRANSACTION;

SELECT codigo, nombre, orden, activa FROM planta.Secciones ORDER BY orden;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
