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
-- V108__cargar_estacion_glp.sql
-- Ejecutar con login administrador, despues de V107:
--   sqlcmd -S localhost -C -d <BASE> -I -f 65001 -b -i V108__cargar_estacion_glp.sql
-- QUE HACE: 1 sistema (EST_GLP, area INSUMOS_GAS), 3 tipos de equipo (4 a 6) y 8 equipos (343 a 350): 5 tanques, 2 bombas y la cisterna.
--   Numero de sistema 7: varias consultas buscan la linea solo por numero y 1 a 6 son las lineas.
--   Va directo a las tablas: planta.guardar_equipo exige un tramo de correa a todo equipo fijo.
--   Una transaccion: si un codigo o numero ya existe, o si cambia una fila anterior, no guarda nada. No se puede correr dos veces.
-- DESPUES: aplicar R__graficas.listar_objetos_grafica.sql (sin el, Graficas muestra una "Linea 7").
-- REVERSA (mientras nada los use): DELETE sistema.MigracionesAplicadas version V108; DELETE planta.Equipos 343 a 350; DELETE planta.TiposEquipo 4 a 6; DELETE planta.Sistemas codigo EST_GLP.
-- ============================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;

DECLARE @seccion TINYINT = (SELECT seccion_id FROM planta.Secciones WHERE codigo = 'INSUMOS_GAS');
IF @seccion IS NULL THROW 50404, N'No existe el area INSUMOS_GAS.', 1;
IF EXISTS (SELECT 1 FROM planta.Sistemas WITH (UPDLOCK, HOLDLOCK) WHERE codigo = 'EST_GLP' OR numero = 7)
   OR EXISTS (SELECT 1 FROM planta.TiposEquipo WITH (UPDLOCK, HOLDLOCK) WHERE tipo_equipo_num BETWEEN 4 AND 6 OR codigo IN ('TANQUE_GLP', 'BOMBA_GLP', 'CISTERNA_GLP'))
   OR EXISTS (SELECT 1 FROM planta.Equipos WITH (UPDLOCK, HOLDLOCK) WHERE equipo_num BETWEEN 343 AND 350 OR codigo LIKE 'GLP-%')
    THROW 50409, N'Ya existe un sistema, tipo o equipo con ese codigo o numero.', 1;

DECLARE @n_eq INT, @h_eq INT, @n_si INT, @h_si INT, @n_ti INT, @h_ti INT;
SELECT @n_eq = COUNT(*), @h_eq = CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM planta.Equipos;
SELECT @n_si = COUNT(*), @h_si = CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM planta.Sistemas;
SELECT @n_ti = COUNT(*), @h_ti = CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM planta.TiposEquipo;

INSERT INTO planta.Sistemas (seccion_id, tipo, codigo, nombre, numero, activo)
VALUES (@seccion, 'almacenamiento', 'EST_GLP', N'Estación de GLP', 7, 1);
DECLARE @sistema SMALLINT = CAST(SCOPE_IDENTITY() AS SMALLINT);

INSERT INTO planta.TiposEquipo (tipo_equipo_num, codigo, grupo, nombre, descripcion, es_movil, usa_roles, prefijo_codigo, motores_esperados, sondas_esperadas, inversores_esperados, activo)
VALUES (4, 'TANQUE_GLP',   'TANQUE',   N'Tanque de GLP',   N'Tanque fijo de almacenamiento de GLP; sus lecturas las anota una persona', 0, 0, 'GLP-T', 0, 0, 0, 1),
       (5, 'BOMBA_GLP',    'BOMBA',    N'Bomba de GLP',    N'Bomba de líquido de la estación: descargue y recirculación',              0, 0, 'GLP-B', 1, 0, 0, 1),
       (6, 'CISTERNA_GLP', 'CISTERNA', N'Cisterna de GLP', N'Camión que trae el GLP; una sola fila para todas las cisternas',           0, 0, NULL,    0, 0, 0, 1);

INSERT INTO planta.Equipos (equipo_num, codigo, nombre, tipo_equipo_num, sistema_id, anio_fabricacion, tiene_postdata, revisar_antes_uso, activo)
VALUES (343, 'GLP-T1',  N'Tanque 1', 4, @sistema, NULL, 0, 0, 1),
       (344, 'GLP-T2',  N'Tanque 2', 4, @sistema, NULL, 0, 0, 1),
       (345, 'GLP-T3',  N'Tanque 3', 4, @sistema, 2007, 0, 0, 1),
       (346, 'GLP-T4',  N'Tanque 4', 4, @sistema, NULL, 0, 0, 1),
       (347, 'GLP-T5',  N'Tanque 5', 4, @sistema, NULL, 0, 0, 1),
       (348, 'GLP-B1',  N'Bomba 1',  5, @sistema, NULL, 0, 0, 1),
       (349, 'GLP-B2',  N'Bomba 2',  5, @sistema, NULL, 0, 0, 1),
       (350, 'GLP-CIS', N'Cisterna', 6, @sistema, NULL, 0, 0, 1);

IF NOT EXISTS (SELECT 1 FROM planta.Equipos WHERE equipo_num NOT BETWEEN 343 AND 350 HAVING COUNT(*) = @n_eq AND CHECKSUM_AGG(BINARY_CHECKSUM(*)) = @h_eq)
   OR NOT EXISTS (SELECT 1 FROM planta.Sistemas WHERE sistema_id <> @sistema HAVING COUNT(*) = @n_si AND CHECKSUM_AGG(BINARY_CHECKSUM(*)) = @h_si)
   OR NOT EXISTS (SELECT 1 FROM planta.TiposEquipo WHERE tipo_equipo_num NOT BETWEEN 4 AND 6 HAVING COUNT(*) = @n_ti AND CHECKSUM_AGG(BINARY_CHECKSUM(*)) = @h_ti)
    THROW 50409, N'Cambiaron filas anteriores: no se guarda nada.', 1;

IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V108')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V108', N'cargar_estacion_glp', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V108__cargar_estacion_glp'), 2)), 0);

COMMIT TRANSACTION;
SELECT e.equipo_num, e.codigo, e.nombre, t.codigo AS tipo, s.codigo AS sistema, e.anio_fabricacion
FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num JOIN planta.Sistemas s ON s.sistema_id = e.sistema_id
WHERE s.codigo = 'EST_GLP' ORDER BY e.equipo_num;
GO
