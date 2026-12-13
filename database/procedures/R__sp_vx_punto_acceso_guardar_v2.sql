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
-- R__sp_vx_punto_acceso_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_punto_acceso_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de un punto de acceso Wi-Fi (v2.PuntosAcceso). Solo ADMINISTRADOR (50403). Clave (@planta_codigo, @nombre). @bssid 12 hex con o sin separadores (50409 si lo usa otro). @lado_codigo = Catalogos LADO_PLANTA (se guarda el codigo en PuntosAcceso.lado). NULL conserva. Sin cambio: cambio = 0. Audita PUNTO_ACCESO_GUARDAR.
-- CAMBIOS: planta_id guid -> planta_num (interno; la firma sigue con @planta_codigo); lado_valor_id -> lado (codigo). Firma y salida iguales (ap_id SMALLINT en ambos).
-- Requiere R__fn_vx_planta_id_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_punto_acceso_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_punto_acceso_guardar_v2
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
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'PUNTO_ACCESO_GUARDAR', 'PuntosAcceso', @nombre, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @nombre IS NULL THROW 50400, N'El nombre del punto de acceso es obligatorio.', 1;
    IF @bssid IS NOT NULL AND (LEN(@bssid) <> 12 OR @bssid LIKE '%[^0-9A-F]%')
        THROW 50400, N'El BSSID debe tener 12 caracteres hexadecimales (0-9, A-F).', 1;
    DECLARE @planta_num TINYINT = dbo.fn_vx_planta_id_v2(@planta_codigo);
    IF @planta_num IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;
    DECLARE @lado VARCHAR(12) = NULL;
    IF @lado_codigo IS NOT NULL
    BEGIN
        SELECT @lado = codigo FROM v2.Catalogos WHERE catalogo = 'LADO_PLANTA' AND codigo = UPPER(LTRIM(RTRIM(@lado_codigo)));
        IF @lado IS NULL THROW 50404, N'El lado de planta no existe en el catalogo LADO_PLANTA.', 1;
    END
    BEGIN TRANSACTION;
    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = ap_id FROM v2.PuntosAcceso WITH (UPDLOCK, HOLDLOCK) WHERE planta_num = @planta_num AND nombre = @nombre;
    IF @bssid IS NOT NULL AND EXISTS (SELECT 1 FROM v2.PuntosAcceso WHERE bssid = @bssid AND ISNULL(ap_id, 0) <> ISNULL(@id, 0))
        THROW 50409, N'Ese BSSID ya lo usa otro punto de acceso.', 1;
    IF @id IS NULL
    BEGIN
        SET @creado = 1;
        DECLARE @nuevo TABLE (ap_id SMALLINT);
        INSERT INTO v2.PuntosAcceso (planta_num, nombre) OUTPUT inserted.ap_id INTO @nuevo VALUES (@planta_num, @nombre);
        SELECT @id = ap_id FROM @nuevo;
    END
    ELSE
        SET @antes = (SELECT nombre, bssid, lado, referencia, activo FROM v2.PuntosAcceso WHERE ap_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    UPDATE v2.PuntosAcceso
    SET bssid = ISNULL(@bssid, bssid), lado = ISNULL(@lado, lado), referencia = ISNULL(@referencia, referencia), activo = ISNULL(@activo, activo)
    WHERE ap_id = @id;
    SET @despues = (SELECT nombre, bssid, lado, referencia, activo FROM v2.PuntosAcceso WHERE ap_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PUNTO_ACCESO_GUARDAR', 'PuntosAcceso', @nombre, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT a.ap_id, p.codigo AS planta_codigo, a.nombre, a.bssid, a.lado, a.referencia, a.activo, @creado AS creado, @cambio AS cambio
    FROM v2.PuntosAcceso a JOIN v2.Plantas p ON p.planta_num = a.planta_num
    WHERE a.ap_id = @id;
END
GO
SET NOEXEC OFF;
GO
