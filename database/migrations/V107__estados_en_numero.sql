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
-- V107__estados_en_numero.sql
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador, despues de V106 y ANTES de los procedimientos V107:
--   sqlcmd -S localhost -C -d <BASE> -I -f 65001 -b -i V107__estados_en_numero.sql
-- ESTADOS: 1 Activo (antes ENCENDIDO), 2 Inactivo (APAGADO), 3 Evento, 4 Mantenimiento, 5 Sin senal (solo lo escribe el calculo).
-- QUE HACE (idempotente, todo en una transaccion: si algo no cuadra no cambia nada):
--   1. sistema.Catalogos: catalogo ESTADO_EQUIPO con 5 valores; orden = numero del estado.
--   2. planta.BloquesEstado.segmento VARCHAR(15) -> TINYINT NULL, en la misma posicion (el archivo mensual usa BINARY_CHECKSUM(*)).
--      Se detiene si hay un texto desconocido o si los conteos por estado no quedan iguales.
--   3. planta.EstadosEquipo (nueva, vacia): tramos del estado que anota una persona. Los CEROS siguen en BloquesEstado.
--      Sin GRANT: los permisos van por esquema (planta) desde antes.
-- DESPUES, enseguida: scripts/aplicar_funciones_vistas_y_procedimientos.ps1 -Base <BASE> -Aplicar (el calculo de estados no funciona entre los dos pasos).
-- REVERSA: restaurar el respaldo previo, o a mano (con los procedimientos anteriores aplicados despues):
--   DROP TABLE planta.EstadosEquipo;
--   ALTER TABLE planta.BloquesEstado DROP CONSTRAINT CK_v2_Bloques_segmento, CK_v2_Bloques_forma;
--   ALTER TABLE planta.BloquesEstado ALTER COLUMN segmento VARCHAR(15) NULL;
--   UPDATE planta.BloquesEstado SET segmento = CASE segmento WHEN '1' THEN 'ENCENDIDO' WHEN '2' THEN 'APAGADO' WHEN '3' THEN 'EVENTO'
--     WHEN '4' THEN 'MANTENIMIENTO' WHEN '5' THEN 'SIN_SENAL' END WHERE segmento IS NOT NULL;
--   y volver a crear CK_v2_Bloques_forma (la misma definicion de abajo);
--   DELETE sistema.Catalogos WHERE catalogo = 'ESTADO_EQUIPO';
--   DELETE sistema.MigracionesAplicadas WHERE version = N'V107';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY

IF DB_NAME() NOT IN (N'VERTEX_V2', N'VERTEX_DEMO')
    THROW 50899, N'V107: solo se ejecuta en VERTEX_V2 o VERTEX_DEMO.', 1;
IF OBJECT_ID(N'sistema.MigracionesAplicadas', N'U') IS NULL
   OR NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V106')
    THROW 50899, N'V107: falta V106 en sistema.MigracionesAplicadas (aplicar antes V106).', 1;

BEGIN TRANSACTION;

-- ---------- 1. Catalogo de estados ----------
INSERT INTO sistema.Catalogos (catalogo, codigo, nombre, orden)
SELECT 'ESTADO_EQUIPO', v.codigo, v.nombre, v.orden
FROM (VALUES ('ACTIVO', N'Activo', 1), ('INACTIVO', N'Inactivo', 2), ('EVENTO', N'Evento', 3),
             ('MANTENIMIENTO', N'Mantenimiento', 4), ('SIN_SENAL', N'Sin señal', 5)) v (codigo, nombre, orden)
WHERE NOT EXISTS (SELECT 1 FROM sistema.Catalogos c WHERE c.catalogo = 'ESTADO_EQUIPO' AND c.codigo = v.codigo);

IF (SELECT COUNT(*) FROM sistema.Catalogos WHERE catalogo = 'ESTADO_EQUIPO') <> 5
    THROW 50899, N'V107: el catalogo ESTADO_EQUIPO no quedo con 5 valores; no se cambio nada.', 1;

-- ---------- 2. BloquesEstado.segmento a numero ----------
IF EXISTS (SELECT 1 FROM sys.columns c WHERE c.object_id = OBJECT_ID(N'planta.BloquesEstado') AND c.name = N'segmento'
           AND TYPE_NAME(c.system_type_id) = N'varchar')
BEGIN
    CREATE TABLE #antes (estado TINYINT NOT NULL PRIMARY KEY, filas BIGINT NOT NULL);
    CREATE TABLE #despues (estado TINYINT NOT NULL PRIMARY KEY, filas BIGINT NOT NULL);

    -- Cada sentencia sobre la columna va en su propio lote: su tipo cambia a mitad de la transaccion
    EXEC sys.sp_executesql N'
    IF EXISTS (SELECT 1 FROM planta.BloquesEstado WITH (TABLOCKX)
               WHERE segmento IS NOT NULL AND segmento NOT IN (''ENCENDIDO'', ''APAGADO'', ''EVENTO'', ''MANTENIMIENTO'', ''SIN_SENAL''))
        THROW 50899, N''V107: hay valores de segmento desconocidos en BloquesEstado; no se cambio nada.'', 1;';

    EXEC sys.sp_executesql N'
    INSERT INTO #antes (estado, filas)
    SELECT CASE segmento WHEN ''ENCENDIDO'' THEN 1 WHEN ''APAGADO'' THEN 2 WHEN ''EVENTO'' THEN 3 WHEN ''MANTENIMIENTO'' THEN 4 WHEN ''SIN_SENAL'' THEN 5 END,
           COUNT_BIG(*)
    FROM planta.BloquesEstado WHERE segmento IS NOT NULL GROUP BY segmento;';

    ALTER TABLE planta.BloquesEstado DROP CONSTRAINT IF EXISTS CK_v2_Bloques_forma;

    EXEC sys.sp_executesql N'
    UPDATE planta.BloquesEstado
    SET segmento = CASE segmento WHEN ''ENCENDIDO'' THEN ''1'' WHEN ''APAGADO'' THEN ''2'' WHEN ''EVENTO'' THEN ''3''
                                 WHEN ''MANTENIMIENTO'' THEN ''4'' WHEN ''SIN_SENAL'' THEN ''5'' END
    WHERE segmento IS NOT NULL;';

    EXEC sys.sp_executesql N'ALTER TABLE planta.BloquesEstado ALTER COLUMN segmento TINYINT NULL;';

    EXEC sys.sp_executesql N'
    ALTER TABLE planta.BloquesEstado WITH CHECK ADD CONSTRAINT CK_v2_Bloques_forma CHECK (
        [clase]=''R'' AND [reg_enc] IS NOT NULL AND [reg_enc_marca] IS NOT NULL AND [marca] IS NOT NULL AND [sin_dato] IS NOT NULL AND [fin] IS NULL AND [bloque] IS NULL AND [segmento] IS NULL AND [regla] IS NULL AND [registros] IS NULL AND [marcas] IS NULL
        OR [clase]=''T'' AND [fin] IS NOT NULL AND [bloque] IS NOT NULL AND [segmento] IS NOT NULL AND [regla] IS NOT NULL AND [registros] IS NOT NULL AND [marcas] IS NOT NULL AND [reg_enc] IS NULL AND [reg_enc_marca] IS NULL AND [marca] IS NULL AND [sin_dato] IS NULL);';

    EXEC sys.sp_executesql N'
    ALTER TABLE planta.BloquesEstado WITH CHECK ADD CONSTRAINT CK_v2_Bloques_segmento CHECK ([segmento] >= 1 AND [segmento] <= 5);';

    EXEC sys.sp_executesql N'
    INSERT INTO #despues (estado, filas)
    SELECT segmento, COUNT_BIG(*) FROM planta.BloquesEstado WHERE segmento IS NOT NULL GROUP BY segmento;';

    IF EXISTS (SELECT estado, filas FROM #antes EXCEPT SELECT estado, filas FROM #despues)
       OR EXISTS (SELECT estado, filas FROM #despues EXCEPT SELECT estado, filas FROM #antes)
        THROW 50899, N'V107: los conteos por estado no coinciden despues de convertir; no se cambio nada.', 1;

    SELECT estado, filas FROM #despues ORDER BY estado;
END

-- ---------- 3. Estado que anota una persona ----------
IF OBJECT_ID(N'planta.EstadosEquipo', N'U') IS NULL
BEGIN
    CREATE TABLE planta.EstadosEquipo (
        estado_id       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_EstadosEquipo PRIMARY KEY,
        equipo_num      SMALLINT         NOT NULL CONSTRAINT FK_EstadosEquipo_equipo REFERENCES planta.Equipos (equipo_num),
        estado          TINYINT          NOT NULL CONSTRAINT CK_EstadosEquipo_estado CHECK (estado BETWEEN 1 AND 4),
        tipo_evento     SMALLINT         NULL CONSTRAINT FK_EstadosEquipo_tipo_evento REFERENCES sistema.Catalogos (catalogo_id),
        contraparte_num SMALLINT         NULL CONSTRAINT FK_EstadosEquipo_contraparte REFERENCES planta.Equipos (equipo_num),
        inicio          DATETIME2(3)     NOT NULL,
        fin             DATETIME2(3)     NULL,   -- NULL = sigue
        registrado_por  UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_EstadosEquipo_usuario REFERENCES seguridad.Usuarios (usuario_id),
        registrado_en   DATETIME2(3)     NOT NULL CONSTRAINT DF_EstadosEquipo_registrado_en DEFAULT SYSUTCDATETIME(),
        clave           UNIQUEIDENTIFIER NOT NULL CONSTRAINT UQ_EstadosEquipo_clave UNIQUE,   -- evita el doble envio
        CONSTRAINT CK_EstadosEquipo_fin CHECK (fin IS NULL OR fin > inicio),
        CONSTRAINT CK_EstadosEquipo_evento CHECK ((estado = 3 AND tipo_evento IS NOT NULL)
                                                  OR (estado <> 3 AND tipo_evento IS NULL AND contraparte_num IS NULL)),
        CONSTRAINT CK_EstadosEquipo_contraparte CHECK (contraparte_num <> equipo_num));

    -- Un solo estado abierto por equipo; los eventos abiertos pueden ser varios, uno por tipo y contraparte
    CREATE UNIQUE INDEX UX_EstadosEquipo_abierto ON planta.EstadosEquipo (equipo_num) WHERE fin IS NULL AND estado <> 3;
    CREATE UNIQUE INDEX UX_EstadosEquipo_evento_abierto ON planta.EstadosEquipo (equipo_num, tipo_evento, contraparte_num) WHERE fin IS NULL AND estado = 3;
    CREATE INDEX IX_EstadosEquipo_equipo ON planta.EstadosEquipo (equipo_num, inicio);
    CREATE INDEX IX_EstadosEquipo_contraparte ON planta.EstadosEquipo (contraparte_num, inicio) WHERE contraparte_num IS NOT NULL;
END

IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V107')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V107', N'estados_en_numero', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V107__estados_en_numero'), 2)), 0);

COMMIT TRANSACTION;

SELECT orden AS estado, codigo, nombre FROM sistema.Catalogos WHERE catalogo = 'ESTADO_EQUIPO' ORDER BY orden;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
