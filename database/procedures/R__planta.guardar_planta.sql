SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__planta.guardar_planta.sql  (F07, esquema v2; version de R__sp_vx_planta_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de una planta. Solo ADMINISTRADOR (50403). Clave @codigo. Al crear, @nombre obligatorio (50400); en edicion NULL conserva. Sin cambio: cambio = 0 y no audita. Audita PLANTA_GUARDAR (entidad Plantas).
-- CAMBIOS DE FIRMA: se QUITA @descripcion (planta.Plantas no tiene esa columna). @activo se conserva y mapea a Plantas.activa. planta.Plantas no tiene valores por omision: al crear, zona_horaria = 'America/Bogota', moneda = 'COP', opera_24_7 = 1 si no se envian. Llave: planta_id guid -> planta_num (TINYINT).
--   Salida: planta_codigo, planta_num, nombre, ciudad, zona_horaria, moneda, opera_24_7, activo, creado, cambio.
-- V106: @empresa_id (planta.Empresas). Al crear, NULL = la unica empresa activa (varias: 50400); en edicion NULL conserva.
-- REVERSA: DROP PROCEDURE planta.guardar_planta;
-- ============================================================
CREATE OR ALTER PROCEDURE planta.guardar_planta
    @actor_id     UNIQUEIDENTIFIER,
    @codigo       VARCHAR(20),
    @nombre       NVARCHAR(100) = NULL,
    @ciudad       NVARCHAR(80)  = NULL,
    @zona_horaria VARCHAR(40)   = NULL,
    @moneda       CHAR(3)       = NULL,
    @opera_24_7   BIT           = NULL,
    @activo       BIT           = NULL,
    @motivo       NVARCHAR(300),
    @ip_origen    VARCHAR(45)   = NULL,
    @empresa_id   TINYINT       = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'PLANTA_GUARDAR', 'Plantas', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo de la planta es obligatorio.', 1;
    IF @empresa_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM planta.Empresas WHERE empresa_id = @empresa_id) THROW 50404, N'La empresa no existe.', 1;
    BEGIN TRANSACTION;
    DECLARE @id TINYINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = planta_num FROM planta.Plantas WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;
    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre de la planta es obligatorio.', 1;
        IF @empresa_id IS NULL AND (SELECT COUNT(*) FROM planta.Empresas WHERE activa = 1) = 1
            SELECT @empresa_id = empresa_id FROM planta.Empresas WHERE activa = 1;
        IF @empresa_id IS NULL THROW 50400, N'Indique la empresa.', 1;
        SET @creado = 1;
        DECLARE @nueva TABLE (planta_num TINYINT);
        INSERT INTO planta.Plantas (codigo, nombre, zona_horaria, moneda, opera_24_7, empresa_id)
        OUTPUT inserted.planta_num INTO @nueva
        VALUES (@codigo, @nombre, ISNULL(@zona_horaria, 'America/Bogota'), ISNULL(@moneda, 'COP'), ISNULL(@opera_24_7, 1), @empresa_id);
        SELECT @id = planta_num FROM @nueva;
    END
    ELSE
        SET @antes = (SELECT codigo, nombre, ciudad, zona_horaria, moneda, opera_24_7, activa AS activo, empresa_id
                      FROM planta.Plantas WHERE planta_num = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    UPDATE planta.Plantas
    SET nombre = ISNULL(@nombre, nombre), ciudad = ISNULL(@ciudad, ciudad), zona_horaria = ISNULL(@zona_horaria, zona_horaria),
        moneda = ISNULL(@moneda, moneda), opera_24_7 = ISNULL(@opera_24_7, opera_24_7), activa = ISNULL(@activo, activa), empresa_id = ISNULL(@empresa_id, empresa_id)
    WHERE planta_num = @id;
    SET @despues = (SELECT codigo, nombre, ciudad, zona_horaria, moneda, opera_24_7, activa AS activo, empresa_id
                    FROM planta.Plantas WHERE planta_num = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC seguridad.auditar @actor_id, @username, @contexto, 'PLANTA_GUARDAR', 'Plantas', @codigo, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT p.codigo AS planta_codigo, p.planta_num, p.nombre, p.ciudad, p.zona_horaria, p.moneda, p.opera_24_7, p.activa AS activo,
           @creado AS creado, @cambio AS cambio
    FROM planta.Plantas p WHERE p.planta_num = @id;
END
GO
GO
