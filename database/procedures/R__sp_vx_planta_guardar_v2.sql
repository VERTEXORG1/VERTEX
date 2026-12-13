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
-- R__sp_vx_planta_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_planta_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de una planta. Solo ADMINISTRADOR (50403). Clave @codigo. Al crear, @nombre obligatorio (50400); en edicion NULL conserva. Sin cambio: cambio = 0 y no audita. Audita PLANTA_GUARDAR (entidad Plantas).
-- CAMBIOS DE FIRMA: se QUITA @descripcion (v2.Plantas no tiene esa columna). @activo se conserva y mapea a Plantas.activa. v2.Plantas no tiene valores por omision: al crear, zona_horaria = 'America/Bogota', moneda = 'COP', opera_24_7 = 1 si no se envian. Llave: planta_id guid -> planta_num (TINYINT).
--   Salida: planta_codigo, planta_num, nombre, ciudad, zona_horaria, moneda, opera_24_7, activo, creado, cambio.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_planta_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_planta_guardar_v2
    @actor_id     UNIQUEIDENTIFIER,
    @codigo       VARCHAR(20),
    @nombre       NVARCHAR(100) = NULL,
    @ciudad       NVARCHAR(80)  = NULL,
    @zona_horaria VARCHAR(40)   = NULL,
    @moneda       CHAR(3)       = NULL,
    @opera_24_7   BIT           = NULL,
    @activo       BIT           = NULL,
    @motivo       NVARCHAR(300),
    @ip_origen    VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'PLANTA_GUARDAR', 'Plantas', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo de la planta es obligatorio.', 1;
    BEGIN TRANSACTION;
    DECLARE @id TINYINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = planta_num FROM v2.Plantas WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;
    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre de la planta es obligatorio.', 1;
        SET @creado = 1;
        DECLARE @nueva TABLE (planta_num TINYINT);
        INSERT INTO v2.Plantas (codigo, nombre, zona_horaria, moneda, opera_24_7)
        OUTPUT inserted.planta_num INTO @nueva
        VALUES (@codigo, @nombre, ISNULL(@zona_horaria, 'America/Bogota'), ISNULL(@moneda, 'COP'), ISNULL(@opera_24_7, 1));
        SELECT @id = planta_num FROM @nueva;
    END
    ELSE
        SET @antes = (SELECT codigo, nombre, ciudad, zona_horaria, moneda, opera_24_7, activa AS activo
                      FROM v2.Plantas WHERE planta_num = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    UPDATE v2.Plantas
    SET nombre = ISNULL(@nombre, nombre), ciudad = ISNULL(@ciudad, ciudad), zona_horaria = ISNULL(@zona_horaria, zona_horaria),
        moneda = ISNULL(@moneda, moneda), opera_24_7 = ISNULL(@opera_24_7, opera_24_7), activa = ISNULL(@activo, activa)
    WHERE planta_num = @id;
    SET @despues = (SELECT codigo, nombre, ciudad, zona_horaria, moneda, opera_24_7, activa AS activo
                    FROM v2.Plantas WHERE planta_num = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PLANTA_GUARDAR', 'Plantas', @codigo, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT p.codigo AS planta_codigo, p.planta_num, p.nombre, p.ciudad, p.zona_horaria, p.moneda, p.opera_24_7, p.activa AS activo,
           @creado AS creado, @cambio AS cambio
    FROM v2.Plantas p WHERE p.planta_num = @id;
END
GO
SET NOEXEC OFF;
GO
