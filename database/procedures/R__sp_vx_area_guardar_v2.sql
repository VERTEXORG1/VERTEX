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
-- R__sp_vx_area_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_area_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de una SECCION (antes area: PASTA, ESMALTE, LINEAS, ...) de la planta. Solo ADMINISTRADOR (50403). Clave (@planta_codigo, @codigo); @planta_codigo NULL = la unica planta activa (50404).
-- Al crear, @nombre obligatorio; NULL conserva el valor. @motivo obligatorio (50400). Sin cambios: cambio = 0 y no audita. Audita AREA_GUARDAR (entidad Secciones) en v2.Auditoria.
-- CAMBIOS DE FIRMA: v2.Secciones NO tiene descripcion ni tiene_totalizador -> se quitan @descripcion y @tiene_totalizador (y la columna tiene_totalizador de la salida). Nuevo @orden TINYINT (ultimo antes de @motivo no; es opcional,
--   al crear = siguiente de la planta). Salida: planta_codigo, area_codigo, nombre, activo, orden, creado, cambio, seccion_id (tinyint, nuevo al final). Las llaves guid desaparecen (planta_num/seccion_id).
-- Requiere R__fn_vx_planta_id_v2.sql y R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_area_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_area_guardar_v2
    @actor_id          UNIQUEIDENTIFIER,
    @codigo            VARCHAR(30),
    @planta_codigo     VARCHAR(20)   = NULL,
    @nombre            NVARCHAR(100) = NULL,
    @activo            BIT           = NULL,
    @orden             TINYINT       = NULL,
    @motivo            NVARCHAR(300),
    @ip_origen         VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'AREA_GUARDAR', 'Secciones', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo del area es obligatorio.', 1;
    DECLARE @planta_num TINYINT = dbo.fn_vx_planta_id_v2(@planta_codigo);
    IF @planta_num IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;

    BEGIN TRANSACTION;
    DECLARE @id TINYINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = seccion_id FROM v2.Secciones WITH (UPDLOCK, HOLDLOCK) WHERE planta_num = @planta_num AND codigo = @codigo;
    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre del area es obligatorio.', 1;
        SET @creado = 1;
        INSERT INTO v2.Secciones (planta_num, codigo, nombre, orden)
        VALUES (@planta_num, @codigo, @nombre, ISNULL(@orden, ISNULL((SELECT MAX(orden) FROM v2.Secciones WHERE planta_num = @planta_num), 0) + 1));
        SET @id = CAST(SCOPE_IDENTITY() AS TINYINT);
    END
    ELSE
        SET @antes = (SELECT codigo, nombre, orden, activa AS activo FROM v2.Secciones WHERE seccion_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE v2.Secciones
    SET nombre = ISNULL(@nombre, nombre), orden = ISNULL(@orden, orden), activa = ISNULL(@activo, activa)
    WHERE seccion_id = @id;

    SET @despues = (SELECT codigo, nombre, orden, activa AS activo FROM v2.Secciones WHERE seccion_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'AREA_GUARDAR', 'Secciones', @codigo, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT p.codigo AS planta_codigo, a.codigo AS area_codigo, a.nombre, a.activa AS activo, a.orden, @creado AS creado, @cambio AS cambio, a.seccion_id
    FROM v2.Secciones a JOIN v2.Plantas p ON p.planta_num = a.planta_num WHERE a.seccion_id = @id;
END
GO

SET NOEXEC OFF;
GO
