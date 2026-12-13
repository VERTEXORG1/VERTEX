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
-- R__sp_vx_produccion_config_cambiar_v2.sql  (F07, esquema v2; version de R__sp_vx_produccion_config_cambiar.sql)
-- ESCRITA, SIN APLICAR. Umbrales del Programa de produccion (PROD_ESPERA_PAQUETE_MIN, PROD_HUECO_MAX_MIN 1..240; PROD_FORMATO_TOLERANCIA_PCT, PROD_FORMATO_PAQUETES 1..100).
-- Solo ADMINISTRADOR (50403); valor entero en rango (50400); clave inexistente 50404. Audita PROD_UMBRAL_CAMBIAR (entidad Parametros) con antes/despues.
-- CAMBIOS: ConfiguracionSistema + ParametrosHistorial -> v2.Parametros (una fila abierta por clave). El cambio lo hace dbo.sp_vx_parametro_guardar_v2 (cierra la vigencia y abre otra)
--   con @sin_auditoria = 1; la auditoria PROD_UMBRAL_CAMBIAR la escribe este procedimiento. Firma igual. Requiere R__sp_vx_parametro_guardar_v2.sql.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_config_cambiar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_config_cambiar_v2
    @actor_id  UNIQUEIDENTIFIER,
    @clave     VARCHAR(80),
    @valor     NVARCHAR(20),
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @clave = UPPER(LTRIM(RTRIM(@clave)));
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = @clave;
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'PROD_UMBRAL_CAMBIAR', 'Parametros', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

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
    SELECT @antes = p.valor FROM v2.Parametros p WITH (UPDLOCK, HOLDLOCK)
    WHERE p.clave = @clave AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL AND p.vigente_hasta IS NULL;
    IF @antes IS NULL
        THROW 50404, N'El ajuste no existe.', 1;

    DECLARE @vtxt NVARCHAR(1000) = CAST(@v AS NVARCHAR(20));
    DECLARE @g TABLE (clave VARCHAR(80), ambito VARCHAR(16), ambito_id VARCHAR(40), valor NVARCHAR(1000), valor_anterior NVARCHAR(1000), vigente_desde DATETIME2(3), cambio BIT);
    INSERT INTO @g
    EXEC dbo.sp_vx_parametro_guardar_v2 @clave = @clave, @ambito = 'GLOBAL', @ambito_id = NULL, @valor = @vtxt,
                                        @motivo = N'Cambio desde la consola (sp_vx_produccion_config_cambiar_v2)', @usuario_id = @actor_id,
                                        @ip_origen = @ip_origen, @sin_auditoria = 1;
    DECLARE @ahora DATETIME2(3) = ISNULL((SELECT TOP (1) vigente_desde FROM @g), SYSUTCDATETIME());

    DECLARE @motivo NVARCHAR(300) = CONCAT(@clave, N': ', @antes, N' -> ', @v);
    DECLARE @a NVARCHAR(MAX) = (SELECT @antes AS valor FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @d NVARCHAR(MAX) = (SELECT CAST(@v AS NVARCHAR(20)) AS valor FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PROD_UMBRAL_CAMBIAR', 'Parametros', @id_texto, @a, @d, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @clave AS clave, CAST(@v AS NVARCHAR(20)) AS valor, @ahora AS actualizado_en, @username AS actualizado_por;
END
GO

SET NOEXEC OFF;
GO
