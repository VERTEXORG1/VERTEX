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
-- V110__operacion_y_equipos_glp.sql
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador, despues de V109 y ANTES de V111:
--   sqlcmd -S localhost -C -d <BASE> -I -f 65001 -b -i V110__operacion_y_equipos_glp.sql
-- QUE HACE (una sola transaccion: si algo no cuadra no cambia nada; no se puede correr dos veces):
--   1. gas.LecturasTanque.solo_compara (lectura que solo se compara, no es base del calculo) y
--      gas.LecturasTanque.del_operario (la leyo el operario).
--   2. planta.EstadosEquipo: consumo, porcentaje, caudal, correccion (reemplaza_a) y anulacion; los indices de «abierto» excluyen las anuladas.
--   3. 3 sistemas (ATOMIZADORES, HORNOS_COCCION, SECADEROS; numeros 8 a 10, tipo proceso: 1 a 6 son las lineas y 7 la estacion),
--      3 tipos de equipo (7 a 9) y 11 equipos (351 a 361).
--   4. Catalogo TIPO_EVENTO (RECIBE_LIQUIDO, RECIRCULA) y 6 acciones de auditoria.
-- DESPUES: V111 y los R__gas.*.sql.
-- REVERSA (mientras nada use lo nuevo; con los R__gas.* anteriores aplicados despues):
--   DELETE planta.Equipos WHERE equipo_num BETWEEN 351 AND 361; DELETE planta.TiposEquipo WHERE tipo_equipo_num BETWEEN 7 AND 9;
--   DELETE planta.Sistemas WHERE codigo IN ('ATOMIZADORES', 'HORNOS_COCCION', 'SECADEROS');
--   DROP INDEX UX_EstadosEquipo_reemplaza, UX_EstadosEquipo_abierto, UX_EstadosEquipo_evento_abierto ON planta.EstadosEquipo (recrear los dos de V107);
--   ALTER TABLE planta.EstadosEquipo DROP CONSTRAINT CK_EstadosEquipo_consumo, CK_EstadosEquipo_porcentaje, CK_EstadosEquipo_caudal,
--     CK_EstadosEquipo_anulada, FK_EstadosEquipo_reemplaza, FK_EstadosEquipo_anulador;
--   ALTER TABLE planta.EstadosEquipo DROP COLUMN consumo_m3h, porcentaje, caudal_gal_h, reemplaza_a, anulada_en, anulada_por;
--   ALTER TABLE gas.LecturasTanque DROP CONSTRAINT DF_LecturasTanque_solo_compara; ALTER TABLE gas.LecturasTanque DROP COLUMN solo_compara;
--   ALTER TABLE gas.LecturasTanque DROP CONSTRAINT DF_LecturasTanque_del_operario; ALTER TABLE gas.LecturasTanque DROP COLUMN del_operario;
--   DELETE sistema.Catalogos WHERE catalogo = 'TIPO_EVENTO' OR (catalogo = 'AUDITORIA_ACCION' AND (codigo LIKE 'GAS[_]ESTADO[_]%' OR codigo LIKE 'GAS[_]DESCARGUE[_]%'));
--   DELETE sistema.MigracionesAplicadas WHERE version = N'V110';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY

IF DB_NAME() NOT IN (N'VERTEX_V2', N'VERTEX_DEMO')
    THROW 50899, N'V110: solo se ejecuta en VERTEX_V2 o VERTEX_DEMO.', 1;
IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V109')
    THROW 50899, N'V110: falta V109 en sistema.MigracionesAplicadas (aplicar antes V109).', 1;
IF COL_LENGTH(N'gas.LecturasTanque', N'solo_compara') IS NOT NULL OR COL_LENGTH(N'gas.LecturasTanque', N'del_operario') IS NOT NULL OR COL_LENGTH(N'planta.EstadosEquipo', N'anulada_en') IS NOT NULL
    THROW 50409, N'V110: las columnas nuevas ya existen; no se cambio nada.', 1;

BEGIN TRANSACTION;

-- ---------- 1. Lecturas que solo se comparan y lecturas del operario ----------
ALTER TABLE gas.LecturasTanque ADD solo_compara BIT NOT NULL CONSTRAINT DF_LecturasTanque_solo_compara DEFAULT 0;
ALTER TABLE gas.LecturasTanque ADD del_operario BIT NOT NULL CONSTRAINT DF_LecturasTanque_del_operario DEFAULT 0;

-- ---------- 2. Operacion de los equipos ----------
ALTER TABLE planta.EstadosEquipo ADD
    consumo_m3h  DECIMAL(6, 1)    NULL CONSTRAINT CK_EstadosEquipo_consumo CHECK (consumo_m3h BETWEEN 1 AND 2000),
    porcentaje   DECIMAL(4, 1)    NULL,   -- NULL = 100 %
    caudal_gal_h DECIMAL(7, 1)    NULL CONSTRAINT CK_EstadosEquipo_caudal CHECK (caudal_gal_h > 0),
    reemplaza_a  INT              NULL CONSTRAINT FK_EstadosEquipo_reemplaza REFERENCES planta.EstadosEquipo (estado_id),
    anulada_en   DATETIME2(3)     NULL,
    anulada_por  UNIQUEIDENTIFIER NULL CONSTRAINT FK_EstadosEquipo_anulador REFERENCES seguridad.Usuarios (usuario_id);

-- Las columnas nuevas no existen al compilar este lote: cada sentencia que las usa va aparte
EXEC (N'ALTER TABLE planta.EstadosEquipo ADD
    CONSTRAINT CK_EstadosEquipo_porcentaje CHECK (porcentaje IS NULL OR (estado = 1 AND porcentaje BETWEEN 1 AND 99.9)),
    CONSTRAINT CK_EstadosEquipo_anulada CHECK ((anulada_en IS NULL AND anulada_por IS NULL) OR (anulada_en IS NOT NULL AND anulada_por IS NOT NULL));');

DROP INDEX UX_EstadosEquipo_abierto ON planta.EstadosEquipo;
DROP INDEX UX_EstadosEquipo_evento_abierto ON planta.EstadosEquipo;
EXEC (N'CREATE UNIQUE INDEX UX_EstadosEquipo_abierto ON planta.EstadosEquipo (equipo_num) WHERE fin IS NULL AND estado <> 3 AND anulada_en IS NULL;');
EXEC (N'CREATE UNIQUE INDEX UX_EstadosEquipo_evento_abierto ON planta.EstadosEquipo (equipo_num, tipo_evento, contraparte_num) WHERE fin IS NULL AND estado = 3 AND anulada_en IS NULL;');
EXEC (N'CREATE UNIQUE INDEX UX_EstadosEquipo_reemplaza ON planta.EstadosEquipo (reemplaza_a) WHERE reemplaza_a IS NOT NULL;');

-- ---------- 3. Equipos que gastan GLP ----------
DECLARE @planta TINYINT = (SELECT planta_num FROM planta.Secciones WHERE codigo = 'INSUMOS_GAS');
DECLARE @pasta TINYINT = (SELECT seccion_id FROM planta.Secciones WHERE planta_num = @planta AND codigo = 'PASTA');
DECLARE @hornos TINYINT = (SELECT seccion_id FROM planta.Secciones WHERE planta_num = @planta AND codigo = 'HORNOS');
DECLARE @prensas TINYINT = (SELECT seccion_id FROM planta.Secciones WHERE planta_num = @planta AND codigo = 'PRENSAS');
IF @pasta IS NULL OR @hornos IS NULL OR @prensas IS NULL THROW 50404, N'No existen las areas PASTA, HORNOS y PRENSAS.', 1;
IF EXISTS (SELECT 1 FROM planta.Sistemas WITH (UPDLOCK, HOLDLOCK) WHERE codigo IN ('ATOMIZADORES', 'HORNOS_COCCION', 'SECADEROS') OR numero BETWEEN 8 AND 10)
   OR EXISTS (SELECT 1 FROM planta.TiposEquipo WITH (UPDLOCK, HOLDLOCK) WHERE tipo_equipo_num BETWEEN 7 AND 9 OR codigo IN ('ATOMIZADOR', 'HORNO', 'SECADERO'))
   OR EXISTS (SELECT 1 FROM planta.Equipos WITH (UPDLOCK, HOLDLOCK) WHERE equipo_num BETWEEN 351 AND 361 OR codigo LIKE 'ATOM-%' OR codigo LIKE 'HORNO-%' OR codigo LIKE 'SECADERO-%')
    THROW 50409, N'Ya existe un sistema, tipo o equipo con ese codigo o numero.', 1;

DECLARE @n_eq INT, @h_eq INT, @n_si INT, @h_si INT, @n_ti INT, @h_ti INT;
SELECT @n_eq = COUNT(*), @h_eq = CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM planta.Equipos;
SELECT @n_si = COUNT(*), @h_si = CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM planta.Sistemas;
SELECT @n_ti = COUNT(*), @h_ti = CHECKSUM_AGG(BINARY_CHECKSUM(*)) FROM planta.TiposEquipo;

INSERT INTO planta.Sistemas (seccion_id, tipo, codigo, nombre, numero, activo)
VALUES (@pasta,   'proceso', 'ATOMIZADORES',   N'Atomizadores',      8,  1),
       (@hornos,  'proceso', 'HORNOS_COCCION', N'Hornos de cocción', 9,  1),
       (@prensas, 'proceso', 'SECADEROS',      N'Secaderos',         10, 1);
DECLARE @s_atom SMALLINT = (SELECT sistema_id FROM planta.Sistemas WHERE seccion_id = @pasta AND codigo = 'ATOMIZADORES');
DECLARE @s_horno SMALLINT = (SELECT sistema_id FROM planta.Sistemas WHERE seccion_id = @hornos AND codigo = 'HORNOS_COCCION');
DECLARE @s_seca SMALLINT = (SELECT sistema_id FROM planta.Sistemas WHERE seccion_id = @prensas AND codigo = 'SECADEROS');

INSERT INTO planta.TiposEquipo (tipo_equipo_num, codigo, grupo, nombre, descripcion, es_movil, usa_roles, prefijo_codigo, motores_esperados, sondas_esperadas, inversores_esperados, activo)
VALUES (7, 'ATOMIZADOR', 'ATOMIZADOR', N'Atomizador', N'Seca la barbotina; consume GLP',  0, 0, 'ATOM-',     0, 0, 0, 1),
       (8, 'HORNO',      'HORNO',      N'Horno',      N'Horno de cocción; consume GLP',   0, 0, 'HORNO-',    0, 0, 0, 1),
       (9, 'SECADERO',   'SECADERO',   N'Secadero',   N'Seca las piezas; consume GLP',    0, 0, 'SECADERO-', 0, 0, 0, 1);

INSERT INTO planta.Equipos (equipo_num, codigo, nombre, tipo_equipo_num, sistema_id, anio_fabricacion, tiene_postdata, revisar_antes_uso, activo)
VALUES (351, 'ATOM-65',    N'Atomizador 65', 7, @s_atom,  NULL, 0, 0, 1),
       (352, 'ATOM-90',    N'Atomizador 90', 7, @s_atom,  NULL, 0, 0, 1),
       (353, 'HORNO-1',    N'Horno 1',       8, @s_horno, NULL, 0, 0, 1),
       (354, 'HORNO-2',    N'Horno 2',       8, @s_horno, NULL, 0, 0, 1),
       (355, 'HORNO-4',    N'Horno 4',       8, @s_horno, NULL, 0, 0, 1),
       (356, 'HORNO-5',    N'Horno 5',       8, @s_horno, NULL, 0, 0, 1),
       (357, 'SECADERO-0', N'Secadero 0',    9, @s_seca,  NULL, 0, 0, 1),
       (358, 'SECADERO-2', N'Secadero 2',    9, @s_seca,  NULL, 0, 0, 1),
       (359, 'SECADERO-3', N'Secadero 3',    9, @s_seca,  NULL, 0, 0, 1),
       (360, 'SECADERO-4', N'Secadero 4',    9, @s_seca,  NULL, 0, 0, 1),
       (361, 'SECADERO-5', N'Secadero 5',    9, @s_seca,  NULL, 0, 0, 1);

IF NOT EXISTS (SELECT 1 FROM planta.Equipos WHERE equipo_num NOT BETWEEN 351 AND 361 HAVING COUNT(*) = @n_eq AND CHECKSUM_AGG(BINARY_CHECKSUM(*)) = @h_eq)
   OR NOT EXISTS (SELECT 1 FROM planta.Sistemas WHERE sistema_id NOT IN (@s_atom, @s_horno, @s_seca) HAVING COUNT(*) = @n_si AND CHECKSUM_AGG(BINARY_CHECKSUM(*)) = @h_si)
   OR NOT EXISTS (SELECT 1 FROM planta.TiposEquipo WHERE tipo_equipo_num NOT BETWEEN 7 AND 9 HAVING COUNT(*) = @n_ti AND CHECKSUM_AGG(BINARY_CHECKSUM(*)) = @h_ti)
    THROW 50409, N'Cambiaron filas anteriores: no se guarda nada.', 1;

-- ---------- 4. Catalogos ----------
INSERT INTO sistema.Catalogos (catalogo, codigo, nombre, orden)
SELECT 'TIPO_EVENTO', v.codigo, v.nombre, v.orden
FROM (VALUES ('RECIBE_LIQUIDO', N'Recibe líquido', 1), ('RECIRCULA', N'Recircula', 2)) v (codigo, nombre, orden)
WHERE NOT EXISTS (SELECT 1 FROM sistema.Catalogos c WHERE c.catalogo = 'TIPO_EVENTO' AND c.codigo = v.codigo);

DECLARE @orden SMALLINT = ISNULL((SELECT MAX(orden) FROM sistema.Catalogos WHERE catalogo = 'AUDITORIA_ACCION'), 0);
INSERT INTO sistema.Catalogos (catalogo, codigo, nombre, orden, categoria, area, origen)
SELECT 'AUDITORIA_ACCION', v.codigo, v.codigo, @orden + v.n, 'PLANTA', 'PLA', 'MANUAL'
FROM (VALUES ('GAS_ESTADO_REGISTRAR', 1), ('GAS_ESTADO_CORREGIR', 2), ('GAS_ESTADO_ANULAR', 3),
             ('GAS_DESCARGUE_REGISTRAR', 4), ('GAS_DESCARGUE_CORREGIR', 5), ('GAS_DESCARGUE_ANULAR', 6)) v (codigo, n)
WHERE NOT EXISTS (SELECT 1 FROM sistema.Catalogos c WHERE c.catalogo = 'AUDITORIA_ACCION' AND c.codigo = v.codigo);

INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
VALUES (N'V110', N'operacion_y_equipos_glp', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V110__operacion_y_equipos_glp'), 2)), 0);

COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
