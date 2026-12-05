SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_produccion_config_cambiar.sql (y R__sp_vx_produccion_config_leer.sql)
-- Umbrales del Programa de produccion en ConfiguracionSistema (V015):
--   PROD_ESPERA_PAQUETE_MIN      1..240  minutos de espera del primer paquete tras el clic
--   PROD_FORMATO_TOLERANCIA_PCT  1..100  % arriba y abajo de la huella del formato
--   PROD_FORMATO_PAQUETES        1..100  paquetes seguidos fuera del rango para avisar
--   PROD_HUECO_MAX_MIN           1..240  tope del tiempo entre lecturas (horas y A·h)
-- sp_vx_produccion_config_leer: clave, valor, descripcion, actualizado_en, actualizado_por.
-- sp_vx_produccion_config_cambiar: solo ADMINISTRADOR (50403); valor entero en su
--   rango (50400); audita PROD_UMBRAL_CAMBIAR con antes/despues. La clave la pide el backend.
-- [S2] (V019) fn_vx_parametro lee primero ParametrosHistorial: el cambio tambien cierra la vigencia GLOBAL anterior de la
--      clave (si existe) y abre otra con el valor nuevo, para que la funcion y ConfiguracionSistema digan lo mismo.
-- Re-ejecutable.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_config_cambiar
    @actor_id  UNIQUEIDENTIFIER,
    @clave     VARCHAR(80),
    @valor     NVARCHAR(20),
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @clave = UPPER(LTRIM(RTRIM(@clave)));
    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = @clave;
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'PROD_UMBRAL_CAMBIAR', 'ConfiguracionSistema', @id_texto, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    DECLARE @max INT = CASE @clave WHEN 'PROD_ESPERA_PAQUETE_MIN' THEN 240 WHEN 'PROD_HUECO_MAX_MIN' THEN 240
                                   WHEN 'PROD_FORMATO_TOLERANCIA_PCT' THEN 100 WHEN 'PROD_FORMATO_PAQUETES' THEN 100 END;
    IF @max IS NULL
        THROW 50400, N'Ajuste no valido.', 1;
    DECLARE @v INT = TRY_CAST(LTRIM(RTRIM(@valor)) AS INT);
    IF @v IS NULL OR @v < 1 OR @v > @max
    BEGIN
        DECLARE @msg NVARCHAR(200) = CONCAT(N'El valor debe ser un numero entero entre 1 y ', @max, N'.');
        THROW 50400, @msg, 1;
    END

    BEGIN TRANSACTION;
    DECLARE @antes NVARCHAR(1000);
    SELECT @antes = valor FROM dbo.ConfiguracionSistema WITH (UPDLOCK, HOLDLOCK) WHERE clave = @clave;
    IF @antes IS NULL
        THROW 50404, N'El ajuste no existe (falta aplicar V015).', 1;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    UPDATE dbo.ConfiguracionSistema
    SET valor = CAST(@v AS NVARCHAR(20)), actualizado_en = @ahora, actualizado_por = @actor_id
    WHERE clave = @clave;

    -- vigencia en ParametrosHistorial (solo si la clave ya tiene una vigente GLOBAL)
    IF EXISTS (SELECT 1 FROM dbo.ParametrosHistorial WHERE clave = @clave AND ambito = 'GLOBAL' AND ambito_id IS NULL AND vigente_hasta IS NULL)
    BEGIN
        UPDATE dbo.ParametrosHistorial SET vigente_hasta = CASE WHEN vigente_desde < @ahora THEN @ahora ELSE DATEADD(MILLISECOND, 10, vigente_desde) END
        WHERE clave = @clave AND ambito = 'GLOBAL' AND ambito_id IS NULL AND vigente_hasta IS NULL;
        INSERT INTO dbo.ParametrosHistorial (clave, ambito, ambito_id, valor, vigente_desde, cambiado_por, motivo)
        SELECT @clave, 'GLOBAL', NULL, CAST(@v AS NVARCHAR(20)), MAX(vigente_hasta), @actor_id, N'Cambio desde la consola (sp_vx_produccion_config_cambiar)'
        FROM dbo.ParametrosHistorial WHERE clave = @clave AND ambito = 'GLOBAL' AND ambito_id IS NULL;
    END

    DECLARE @motivo NVARCHAR(300) = CONCAT(@clave, N': ', @antes, N' -> ', @v);
    DECLARE @a NVARCHAR(MAX) = (SELECT @antes AS valor FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @d NVARCHAR(MAX) = (SELECT CAST(@v AS NVARCHAR(20)) AS valor FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PROD_UMBRAL_CAMBIAR', 'ConfiguracionSistema', @id_texto,
                                  @a, @d, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @clave AS clave, CAST(@v AS NVARCHAR(20)) AS valor, @ahora AS actualizado_en, @username AS actualizado_por;
END
GO
