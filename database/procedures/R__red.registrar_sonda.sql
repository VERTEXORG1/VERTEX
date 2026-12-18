SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.registrar_sonda.sql  (F07, esquema v2; version de R__sp_vx_sonda_registrar.sql)
-- ESCRITA, SIN APLICAR. Registra una sonda nueva en red.Sondas. @rom = 16 hex de la DS18B20 (se guarda como red.Sondas.huella_64 BIGINT UNIQUE). Solo ADMINISTRADOR (50403).
-- Errores: 50403 sin permiso, 50400 ROM invalido, 50409 ya registrada. Audita SONDA_REGISTRAR. sonda_id = MAX + 1 (la tabla no es IDENTITY).
-- CAMBIOS: guid -> numero: devuelve sonda_id SMALLINT (antes UNIQUEIDENTIFIER); creada_por -> alta_por, alta_en = ahora UTC. Misma firma de parametros. Auditoria en seguridad.Auditoria (seguridad.auditar).
-- Devuelve: sonda_id, rom, alias, estado. Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE red.registrar_sonda;
-- ============================================================
CREATE OR ALTER PROCEDURE red.registrar_sonda
    @actor_id  UNIQUEIDENTIFIER,
    @rom       VARCHAR(16),
    @alias     NVARCHAR(100) = NULL,
    @ip_origen VARCHAR(45)   = NULL,
    @motivo    NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @rom    = UPPER(LTRIM(RTRIM(@rom)));
    SET @alias  = NULLIF(LTRIM(RTRIM(@alias)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'SONDA_REGISTRAR', 'Sondas', @rom, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @rom IS NULL OR LEN(@rom) <> 16 OR @rom LIKE '%[^0-9A-F]%'
        THROW 50400, N'El identificador de la sonda debe tener 16 caracteres hexadecimales (0-9, A-F).', 1;
    DECLARE @huella BIGINT = TRY_CONVERT(BIGINT, TRY_CONVERT(VARBINARY(8), '0x' + @rom, 1));

    BEGIN TRANSACTION;
    IF EXISTS (SELECT 1 FROM red.Sondas WITH (UPDLOCK, HOLDLOCK) WHERE huella_64 = @huella)
        THROW 50409, N'La sonda ya esta registrada.', 1;
    DECLARE @id SMALLINT = (SELECT ISNULL(MAX(sonda_id), 0) + 1 FROM red.Sondas WITH (UPDLOCK, HOLDLOCK));
    INSERT INTO red.Sondas (sonda_id, huella_64, alias, estado, alta_en, alta_por)
    VALUES (@id, @huella, @alias, 'activa', SYSUTCDATETIME(), @actor_id);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @rom AS rom, @alias AS alias, 'activa' AS estado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @mot NVARCHAR(300) = ISNULL(@motivo, N'Sonda registrada.');
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'SONDA_REGISTRAR', 'Sondas', @rom, NULL, @despues, @mot, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @id AS sonda_id, @rom AS rom, @alias AS alias, CAST('activa' AS VARCHAR(10)) AS estado;
END
GO
