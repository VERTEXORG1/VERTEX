SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_opcion_captura_cambiar.sql
-- Cambia la opcion de captura A/B (V011). @opcion 'A' o 'B' (50400 si no);
-- @motivo obligatorio (50400). Si ya esta en esa opcion no hace nada
-- (cambio = 0). Falta la clave (V011 no aplicada): 50404.
-- Audita OPCION_CAPTURA_CAMBIAR. Devuelve: opcion, desde, cambio (0/1).
-- [S2] dbo.fn_vx_parametro lee ParametrosHistorial antes que ConfiguracionSistema (V019), asi que el cambio tambien cierra la
-- vigencia GLOBAL de OPCION_CAPTURA y abre otra con el valor nuevo (dbo.sp_vx_parametro_guardar); si no, la lectura
-- por funcion seguiria viendo la opcion vieja.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_opcion_captura_cambiar
    @actor_id  UNIQUEIDENTIFIER,
    @opcion    VARCHAR(1),
    @motivo    NVARCHAR(300),
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @opcion = UPPER(LTRIM(RTRIM(@opcion)));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'OPCION_CAPTURA_CAMBIAR', 'ConfiguracionSistema', 'OPCION_CAPTURA',
                                         @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @opcion IS NULL OR @opcion NOT IN ('A', 'B')
        THROW 50400, N'La opcion de captura debe ser A o B.', 1;
    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    BEGIN TRANSACTION;

    DECLARE @actual NVARCHAR(500), @desde DATETIME2(3);
    SELECT @actual = valor, @desde = actualizado_en
    FROM dbo.ConfiguracionSistema WITH (UPDLOCK, HOLDLOCK)
    WHERE clave = 'OPCION_CAPTURA';

    IF @actual IS NULL
        THROW 50404, N'Falta la clave OPCION_CAPTURA: aplique la migracion V011.', 1;

    IF @actual = @opcion
    BEGIN
        COMMIT TRANSACTION;
        SELECT @opcion AS opcion, @desde AS desde, CAST(0 AS BIT) AS cambio;
        RETURN;
    END

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    UPDATE dbo.ConfiguracionSistema
    SET valor = @opcion, actualizado_en = @ahora, actualizado_por = @actor_id
    WHERE clave = 'OPCION_CAPTURA';

    EXEC dbo.sp_vx_parametro_guardar @clave = 'OPCION_CAPTURA', @ambito = 'GLOBAL', @ambito_id = NULL, @valor = @opcion,
                                     @motivo = @motivo, @usuario_id = @actor_id, @vigente_desde = @ahora, @sin_auditoria = 1;

    INSERT INTO dbo.Auditoria
        (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, ip_origen)
    VALUES
        (@actor_id, @username, 'OPCION_CAPTURA_CAMBIAR', 'ConfiguracionSistema', 'OPCION_CAPTURA', 'EXITO', @contexto,
         (SELECT @actual AS opcion, @desde AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         (SELECT @opcion AS opcion, @ahora AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
         @motivo, @ip_origen);

    COMMIT TRANSACTION;

    SELECT @opcion AS opcion, @ahora AS desde, CAST(1 AS BIT) AS cambio;
END
GO
