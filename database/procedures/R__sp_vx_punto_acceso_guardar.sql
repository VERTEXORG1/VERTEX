SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_punto_acceso_guardar.sql  (F07 · S2 · V017, C3-13)
-- Alta o edicion de un punto de acceso Wi-Fi (AP-1, AP-2, ...). Solo administrador (50403).
-- Clave: (@planta_codigo, @nombre). @bssid: 12 hex con o sin separadores; si ya lo usa otro punto: 50409.
-- @lado_codigo = valor de LADO_PLANTA. NULL conserva el valor actual. @motivo obligatorio. Nada cambia: cambio = 0.
-- Audita PUNTO_ACCESO_GUARDAR. Devuelve: ap_id, planta_codigo, nombre, bssid, lado, referencia, activo, creado, cambio.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_punto_acceso_guardar
    @actor_id      UNIQUEIDENTIFIER,
    @nombre        VARCHAR(20),
    @planta_codigo VARCHAR(20)   = NULL,
    @bssid         VARCHAR(17)   = NULL,
    @lado_codigo   VARCHAR(30)   = NULL,
    @referencia    NVARCHAR(200) = NULL,
    @activo        BIT           = NULL,
    @motivo        NVARCHAR(300),
    @ip_origen     VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @nombre = UPPER(NULLIF(LTRIM(RTRIM(@nombre)), ''));
    SET @bssid  = UPPER(REPLACE(REPLACE(NULLIF(LTRIM(RTRIM(@bssid)), ''), ':', ''), '-', ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'PUNTO_ACCESO_GUARDAR', 'PuntosAcceso', @nombre, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @nombre IS NULL THROW 50400, N'El nombre del punto de acceso es obligatorio.', 1;
    IF @bssid IS NOT NULL AND (LEN(@bssid) <> 12 OR @bssid LIKE '%[^0-9A-F]%')
        THROW 50400, N'El BSSID debe tener 12 caracteres hexadecimales (0-9, A-F).', 1;
    DECLARE @planta_id UNIQUEIDENTIFIER = dbo.fn_vx_planta_id(@planta_codigo);
    IF @planta_id IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;
    DECLARE @lado_id SMALLINT = NULL;
    IF @lado_codigo IS NOT NULL
    BEGIN
        SELECT @lado_id = valor_id FROM dbo.CatalogosValores WHERE catalogo = 'LADO_PLANTA' AND codigo = UPPER(LTRIM(RTRIM(@lado_codigo)));
        IF @lado_id IS NULL THROW 50404, N'El lado de planta no existe en el catalogo LADO_PLANTA.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = ap_id FROM dbo.PuntosAcceso WITH (UPDLOCK, HOLDLOCK) WHERE planta_id = @planta_id AND nombre = @nombre;
    IF @bssid IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.PuntosAcceso WHERE bssid = @bssid AND ISNULL(ap_id, 0) <> ISNULL(@id, 0))
        THROW 50409, N'Ese BSSID ya lo usa otro punto de acceso.', 1;

    IF @id IS NULL
    BEGIN
        SET @creado = 1;
        DECLARE @nuevo TABLE (ap_id SMALLINT);
        INSERT INTO dbo.PuntosAcceso (planta_id, nombre) OUTPUT inserted.ap_id INTO @nuevo VALUES (@planta_id, @nombre);
        SELECT @id = ap_id FROM @nuevo;
    END
    ELSE
        SET @antes = (SELECT nombre, bssid, lado_valor_id, referencia, activo FROM dbo.PuntosAcceso WHERE ap_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE dbo.PuntosAcceso
    SET bssid = ISNULL(@bssid, bssid), lado_valor_id = ISNULL(@lado_id, lado_valor_id),
        referencia = ISNULL(@referencia, referencia), activo = ISNULL(@activo, activo)
    WHERE ap_id = @id;

    SET @despues = (SELECT nombre, bssid, lado_valor_id, referencia, activo FROM dbo.PuntosAcceso WHERE ap_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PUNTO_ACCESO_GUARDAR', 'PuntosAcceso',
                                      @nombre, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT a.ap_id, p.codigo AS planta_codigo, a.nombre, a.bssid, v.codigo AS lado, a.referencia, a.activo, @creado AS creado, @cambio AS cambio
    FROM dbo.PuntosAcceso a JOIN dbo.Plantas p ON p.planta_id = a.planta_id LEFT JOIN dbo.CatalogosValores v ON v.valor_id = a.lado_valor_id
    WHERE a.ap_id = @id;
END
GO
