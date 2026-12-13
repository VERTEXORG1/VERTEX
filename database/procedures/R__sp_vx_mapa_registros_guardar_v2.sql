SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO
-- ============================================================
-- R__sp_vx_mapa_registros_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_mapa_registros_guardar.sql)
-- ESCRITA, SIN APLICAR. Mapa de registros Modbus de un modelo: una fila vigente por (modelo, variable). Solo ADMINISTRADOR (50403). VERSIONADO: si hay fila vigente con otros valores se cierra (vigente_hasta = @vigente_desde) y se abre la nueva; igual = cambio 0. @marca/@modelo (50404); @variable_codigo = v2.Variables.codigo (50404). NULL conserva. Audita MAPA_REGISTROS_GUARDAR (entidad MapaRegistrosInversor).
-- CAMBIOS: variable_id guid -> variable_num SMALLINT (se resuelve por @variable_codigo; firma sin cambio). Salida igual (+ mapa_id).
-- REVERSA: DROP PROCEDURE dbo.sp_vx_mapa_registros_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_mapa_registros_guardar_v2
    @actor_id        UNIQUEIDENTIFIER,
    @marca           NVARCHAR(60),
    @modelo          NVARCHAR(60),
    @variable_codigo VARCHAR(60),
    @registro        VARCHAR(12)    = NULL,
    @registro_alto   VARCHAR(12)    = NULL,
    @tipo_dato       VARCHAR(6)     = NULL,
    @escala          DECIMAL(12, 6) = NULL,
    @columna_lectura SYSNAME        = NULL,
    @confirmado      BIT            = NULL,
    @vigente_desde   DATETIME2(0)   = NULL,
    @motivo          NVARCHAR(300),
    @ip_origen       VARCHAR(45)    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @marca  = NULLIF(LTRIM(RTRIM(@marca)), N'');
    SET @modelo = NULLIF(LTRIM(RTRIM(@modelo)), N'');
    SET @variable_codigo = UPPER(NULLIF(LTRIM(RTRIM(@variable_codigo)), ''));
    SET @tipo_dato = UPPER(NULLIF(LTRIM(RTRIM(@tipo_dato)), ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @clave NVARCHAR(200) = CONCAT(@marca, N' ', @modelo, N'/', @variable_codigo);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'MAPA_REGISTROS_GUARDAR', 'MapaRegistrosInversor', @clave, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @tipo_dato IS NOT NULL AND @tipo_dato NOT IN ('UINT16', 'INT16', 'UINT32', 'BITS')
        THROW 50400, N'El tipo de dato debe ser UINT16, INT16, UINT32 o BITS.', 1;
    IF @escala IS NOT NULL AND @escala <= 0 THROW 50400, N'La escala debe ser mayor que 0.', 1;
    DECLARE @modelo_id SMALLINT = (SELECT modelo_inversor_id FROM v2.ModelosInversor WHERE marca = @marca AND modelo = @modelo);
    IF @modelo_id IS NULL THROW 50404, N'El modelo de inversor no existe.', 1;
    DECLARE @variable_num SMALLINT = (SELECT variable_num FROM v2.Variables WHERE codigo = @variable_codigo);
    IF @variable_num IS NULL THROW 50404, N'La variable no existe.', 1;
    BEGIN TRANSACTION;
    DECLARE @ahora DATETIME2(0) = ISNULL(@vigente_desde, CAST(SYSUTCDATETIME() AS DATETIME2(0)));
    DECLARE @mapa_id SMALLINT, @r VARCHAR(12), @ra VARCHAR(12), @td VARCHAR(6), @es DECIMAL(12, 6), @cl SYSNAME, @cf BIT, @desde_ant DATETIME2(0);
    SELECT @mapa_id = mapa_id, @r = registro, @ra = registro_alto, @td = tipo_dato, @es = escala, @cl = columna_lectura, @cf = confirmado, @desde_ant = vigente_desde
    FROM v2.MapaRegistrosInversor WITH (UPDLOCK, HOLDLOCK)
    WHERE modelo_inversor_id = @modelo_id AND variable_num = @variable_num AND vigente_hasta IS NULL;
    DECLARE @creado BIT = CASE WHEN @mapa_id IS NULL THEN 1 ELSE 0 END;
    IF @creado = 1 AND (@registro IS NULL OR @tipo_dato IS NULL) THROW 50400, N'El registro y el tipo de dato son obligatorios al crear el mapa de una variable.', 1;
    DECLARE @r2 VARCHAR(12) = ISNULL(@registro, @r), @ra2 VARCHAR(12) = ISNULL(@registro_alto, @ra), @td2 VARCHAR(6) = ISNULL(@tipo_dato, @td),
            @es2 DECIMAL(12, 6) = ISNULL(@escala, ISNULL(@es, 1)), @cl2 SYSNAME = ISNULL(@columna_lectura, @cl), @cf2 BIT = ISNULL(@confirmado, ISNULL(@cf, 0));
    DECLARE @antes NVARCHAR(MAX) = CASE WHEN @creado = 1 THEN NULL ELSE
        (SELECT @r AS registro, @ra AS registro_alto, @td AS tipo_dato, @es AS escala, @cl AS columna_lectura, @cf AS confirmado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES) END;
    DECLARE @despues NVARCHAR(MAX) =
        (SELECT @r2 AS registro, @ra2 AS registro_alto, @td2 AS tipo_dato, @es2 AS escala, @cl2 AS columna_lectura, @cf2 AS confirmado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
    BEGIN
        IF @creado = 0
        BEGIN
            IF @ahora <= @desde_ant THROW 50400, N'La nueva vigencia debe ser posterior a la del registro vigente.', 1;
            UPDATE v2.MapaRegistrosInversor SET vigente_hasta = @ahora WHERE mapa_id = @mapa_id;
        END
        INSERT INTO v2.MapaRegistrosInversor (modelo_inversor_id, variable_num, registro, registro_alto, tipo_dato, escala, columna_lectura, confirmado, vigente_desde)
        VALUES (@modelo_id, @variable_num, @r2, @ra2, @td2, @es2, @cl2, @cf2, @ahora);
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'MAPA_REGISTROS_GUARDAR', 'MapaRegistrosInversor', @clave, @antes, @despues, @motivo, @ip_origen;
    END
    COMMIT TRANSACTION;
    SELECT m.modelo_inversor_id, mi.marca, mi.modelo, @variable_codigo AS variable, m.registro, m.registro_alto, m.tipo_dato, m.escala,
           m.columna_lectura, m.confirmado, m.vigente_desde, @creado AS creado, @cambio AS cambio, m.mapa_id
    FROM v2.MapaRegistrosInversor m JOIN v2.ModelosInversor mi ON mi.modelo_inversor_id = m.modelo_inversor_id
    WHERE m.modelo_inversor_id = @modelo_id AND m.variable_num = @variable_num AND m.vigente_hasta IS NULL;
END
GO
SET NOEXEC OFF;
GO
