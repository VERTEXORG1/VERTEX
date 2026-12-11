SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_sonda_registrar.sql
-- Registra una sonda nueva (V011). @rom = 16 hex de la DS18B20.
-- Errores: 50403 sin permiso, 50400 ROM invalido, 50409 ya registrada.
-- [2c-5] @motivo (opcional, al final para no romper llamadas posicionales): si viene, va a Auditoria.motivo y es el detalle; si no, 'Sonda registrada.'
-- Audita SONDA_REGISTRAR. Devuelve: sonda_id, rom, alias, estado.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_sonda_registrar
    @actor_id  UNIQUEIDENTIFIER,
    @rom       VARCHAR(16),
    @alias     NVARCHAR(100) = NULL,
    @ip_origen VARCHAR(45)   = NULL,
    @motivo    NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @rom   = UPPER(LTRIM(RTRIM(@rom)));
    SET @alias = NULLIF(LTRIM(RTRIM(@alias)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'SONDA_REGISTRAR', 'Sondas', @rom, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @rom IS NULL OR LEN(@rom) <> 16 OR @rom LIKE '%[^0-9A-F]%'
        THROW 50400, N'El identificador de la sonda debe tener 16 caracteres hexadecimales (0-9, A-F).', 1;

    BEGIN TRANSACTION;

    IF EXISTS (SELECT 1 FROM dbo.Sondas WITH (UPDLOCK, HOLDLOCK) WHERE rom = @rom)
        THROW 50409, N'La sonda ya esta registrada.', 1;

    DECLARE @nueva TABLE (sonda_id UNIQUEIDENTIFIER);
    INSERT INTO dbo.Sondas (rom, alias, creada_por)
    OUTPUT inserted.sonda_id INTO @nueva
    VALUES (@rom, @alias, @actor_id);

    INSERT INTO dbo.Auditoria
        (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, motivo, ip_origen)
    SELECT @actor_id, @username, 'SONDA_REGISTRAR', 'Sondas', @rom, 'EXITO', @contexto, NULL,
           (SELECT @rom AS rom, @alias AS alias, 'activa' AS estado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES),
           ISNULL(@motivo, N'Sonda registrada.'), @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT sonda_id, @rom AS rom, @alias AS alias, CAST('activa' AS VARCHAR(10)) AS estado FROM @nueva;
END
GO
