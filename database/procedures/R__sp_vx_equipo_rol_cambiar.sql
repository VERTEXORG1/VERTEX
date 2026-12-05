SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_equipo_rol_cambiar.sql  (F07 · S2 · V018)
-- Cambia el rol de un equipo (PRINCIPAL, AUXILIAR, RESERVA) con historial: cierra el rol vigente (hasta = @desde) y abre
-- el nuevo. Solo administrador (50403). Solo para tipos con usa_roles = 1 (50400 si no).
--   - AUXILIAR exige @principal_codigo (otro equipo, 50404/50400); PRINCIPAL y RESERVA no lo admiten (50400).
--   - @linea_codigo / @planta_codigo ligan el rol a una linea (50404 si no existe). NULL = sin linea.
--   - @desde NULL = ahora (UTC); debe ser posterior al inicio del rol vigente (50400).
--   - Si el rol, el principal y la linea son los mismos que el vigente: cambio = 0 y no escribe.
--   - @origen: MANUAL (defecto) u otro texto corto (AUTOMATICO, MINADO...). @motivo obligatorio (50400).
-- Audita EQUIPO_ROL_CAMBIAR. @silencioso = 1 no devuelve resultado (lo usa sp_vx_equipo_guardar).
-- Devuelve: equipo, rol, principal, linea, desde, cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_equipo_rol_cambiar
    @actor_id         UNIQUEIDENTIFIER,
    @equipo_codigo    VARCHAR(30),
    @rol              VARCHAR(9),
    @principal_codigo VARCHAR(30) = NULL,
    @linea_codigo     VARCHAR(30) = NULL,
    @planta_codigo    VARCHAR(20) = NULL,
    @desde            DATETIME2(3) = NULL,
    @origen           VARCHAR(10) = 'MANUAL',
    @motivo           NVARCHAR(300),
    @ip_origen        VARCHAR(45) = NULL,
    @silencioso       BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @equipo_codigo = UPPER(NULLIF(LTRIM(RTRIM(@equipo_codigo)), ''));
    SET @rol = UPPER(NULLIF(LTRIM(RTRIM(@rol)), ''));
    SET @principal_codigo = UPPER(NULLIF(LTRIM(RTRIM(@principal_codigo)), ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'EQUIPO_ROL_CAMBIAR', 'EquipoRolHistorial', @equipo_codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @rol IS NULL OR @rol NOT IN ('PRINCIPAL', 'AUXILIAR', 'RESERVA') THROW 50400, N'El rol debe ser PRINCIPAL, AUXILIAR o RESERVA.', 1;
    IF @rol = 'AUXILIAR' AND @principal_codigo IS NULL THROW 50400, N'Un equipo AUXILIAR necesita su equipo principal.', 1;
    IF @rol <> 'AUXILIAR' AND @principal_codigo IS NOT NULL THROW 50400, N'Solo un equipo AUXILIAR tiene equipo principal.', 1;

    DECLARE @equipo_id UNIQUEIDENTIFIER, @usa_roles BIT;
    SELECT @equipo_id = e.equipo_id, @usa_roles = t.usa_roles FROM dbo.Equipos e JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num WHERE e.codigo = @equipo_codigo;
    IF @equipo_id IS NULL THROW 50404, N'El equipo no existe.', 1;
    IF @usa_roles = 0 THROW 50400, N'El tipo de este equipo no usa roles.', 1;

    DECLARE @principal_id UNIQUEIDENTIFIER = NULL;
    IF @principal_codigo IS NOT NULL
    BEGIN
        SELECT @principal_id = equipo_id FROM dbo.Equipos WHERE codigo = @principal_codigo;
        IF @principal_id IS NULL THROW 50404, N'El equipo principal no existe.', 1;
        IF @principal_id = @equipo_id THROW 50400, N'Un equipo no puede ser su propio principal.', 1;
    END
    DECLARE @linea_id UNIQUEIDENTIFIER = NULL;
    IF @linea_codigo IS NOT NULL
    BEGIN
        SET @linea_id = dbo.fn_vx_linea_id(dbo.fn_vx_planta_id(@planta_codigo), @linea_codigo);
        IF @linea_id IS NULL THROW 50404, N'La linea no existe.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());
    DECLARE @hist INT, @rol_ant VARCHAR(9), @pri_ant UNIQUEIDENTIFIER, @lin_ant UNIQUEIDENTIFIER, @desde_ant DATETIME2(3);
    SELECT @hist = rol_hist_id, @rol_ant = rol, @pri_ant = principal_equipo_id, @lin_ant = linea_id, @desde_ant = desde
    FROM dbo.EquipoRolHistorial WITH (UPDLOCK, HOLDLOCK) WHERE equipo_id = @equipo_id AND hasta IS NULL;

    IF @hist IS NOT NULL AND @rol_ant = @rol AND ISNULL(@pri_ant, '00000000-0000-0000-0000-000000000000') = ISNULL(@principal_id, '00000000-0000-0000-0000-000000000000') AND ISNULL(@lin_ant, '00000000-0000-0000-0000-000000000000') = ISNULL(@linea_id, '00000000-0000-0000-0000-000000000000')
    BEGIN
        COMMIT TRANSACTION;
        IF @silencioso = 0
            SELECT @equipo_codigo AS equipo, @rol AS rol, @principal_codigo AS principal, @linea_codigo AS linea, @desde_ant AS desde, CAST(0 AS BIT) AS cambio;
        RETURN;
    END
    IF @hist IS NOT NULL AND @ahora <= @desde_ant THROW 50400, N'La fecha del nuevo rol debe ser posterior al inicio del rol vigente.', 1;

    IF @hist IS NOT NULL UPDATE dbo.EquipoRolHistorial SET hasta = @ahora WHERE rol_hist_id = @hist;
    INSERT INTO dbo.EquipoRolHistorial (equipo_id, rol, principal_equipo_id, linea_id, desde, motivo, usuario_id, origen)
    VALUES (@equipo_id, @rol, @principal_id, @linea_id, @ahora, @motivo, @actor_id, ISNULL(@origen, 'MANUAL'));

    DECLARE @antes NVARCHAR(MAX) = (SELECT @rol_ant AS rol, @lin_ant AS linea_id, @pri_ant AS principal FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @rol AS rol, @linea_codigo AS linea, @principal_codigo AS principal, @ahora AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    IF @hist IS NULL SET @antes = NULL;
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'EQUIPO_ROL_CAMBIAR', 'EquipoRolHistorial', @equipo_codigo,
                                  @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    IF @silencioso = 0
        SELECT @equipo_codigo AS equipo, @rol AS rol, @principal_codigo AS principal, @linea_codigo AS linea, @ahora AS desde, CAST(1 AS BIT) AS cambio;
END
GO
