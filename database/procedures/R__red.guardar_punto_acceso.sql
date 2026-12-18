SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__red.guardar_punto_acceso.sql  (F07, esquema v2; version de R__sp_vx_punto_acceso_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de un punto de acceso Wi-Fi (red.PuntosAcceso). Solo ADMINISTRADOR (50403). Clave (@planta_codigo, @nombre). @bssid 12 hex con o sin separadores (50409 si lo usa otro). @lado_codigo = Catalogos LADO_PLANTA (se guarda el codigo en PuntosAcceso.lado). NULL conserva. Sin cambio: cambio = 0. Audita PUNTO_ACCESO_GUARDAR.
-- CAMBIOS: planta_id guid -> planta_num (interno; la firma sigue con @planta_codigo); lado_valor_id -> lado (codigo). Firma y salida iguales (ap_id SMALLINT en ambos).
-- Requiere R__planta.planta_por_codigo. REVERSA: DROP PROCEDURE red.guardar_punto_acceso;
-- ============================================================
CREATE OR ALTER PROCEDURE red.guardar_punto_acceso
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
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'PUNTO_ACCESO_GUARDAR', 'PuntosAcceso', @nombre, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @nombre IS NULL THROW 50400, N'El nombre del punto de acceso es obligatorio.', 1;
    IF @bssid IS NOT NULL AND (LEN(@bssid) <> 12 OR @bssid LIKE '%[^0-9A-F]%')
        THROW 50400, N'El BSSID debe tener 12 caracteres hexadecimales (0-9, A-F).', 1;
    DECLARE @planta_num TINYINT = planta.planta_por_codigo(@planta_codigo);
    IF @planta_num IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;
    DECLARE @lado VARCHAR(12) = NULL;
    IF @lado_codigo IS NOT NULL
    BEGIN
        SELECT @lado = codigo FROM sistema.Catalogos WHERE catalogo = 'LADO_PLANTA' AND codigo = UPPER(LTRIM(RTRIM(@lado_codigo)));
        IF @lado IS NULL THROW 50404, N'El lado de planta no existe en el catalogo LADO_PLANTA.', 1;
    END
    BEGIN TRANSACTION;
    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = ap_id FROM red.PuntosAcceso WITH (UPDLOCK, HOLDLOCK) WHERE planta_num = @planta_num AND nombre = @nombre;
    IF @bssid IS NOT NULL AND EXISTS (SELECT 1 FROM red.PuntosAcceso WHERE bssid = @bssid AND ISNULL(ap_id, 0) <> ISNULL(@id, 0))
        THROW 50409, N'Ese BSSID ya lo usa otro punto de acceso.', 1;
    IF @id IS NULL
    BEGIN
        SET @creado = 1;
        DECLARE @nuevo TABLE (ap_id SMALLINT);
        INSERT INTO red.PuntosAcceso (planta_num, nombre) OUTPUT inserted.ap_id INTO @nuevo VALUES (@planta_num, @nombre);
        SELECT @id = ap_id FROM @nuevo;
    END
    ELSE
        SET @antes = (SELECT nombre, bssid, lado, referencia, activo FROM red.PuntosAcceso WHERE ap_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    UPDATE red.PuntosAcceso
    SET bssid = ISNULL(@bssid, bssid), lado = ISNULL(@lado, lado), referencia = ISNULL(@referencia, referencia), activo = ISNULL(@activo, activo)
    WHERE ap_id = @id;
    SET @despues = (SELECT nombre, bssid, lado, referencia, activo FROM red.PuntosAcceso WHERE ap_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC seguridad.auditar @actor_id, @username, @contexto, 'PUNTO_ACCESO_GUARDAR', 'PuntosAcceso', @nombre, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT a.ap_id, p.codigo AS planta_codigo, a.nombre, a.bssid, a.lado, a.referencia, a.activo, @creado AS creado, @cambio AS cambio
    FROM red.PuntosAcceso a JOIN planta.Plantas p ON p.planta_num = a.planta_num
    WHERE a.ap_id = @id;
END
GO
GO
