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
-- R__sp_vx_umbral_inversor_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_umbral_inversor_guardar.sql)
-- ESCRITA, SIN APLICAR. Cambia un umbral por modelo o por inversor con vigencia: cierra la fila vigente de v2.Umbrales y abre otra. Solo ADMINISTRADOR (50403); @motivo obligatorio. @ambito MODELO (con @modelo_inversor_id) o INVERSOR (con @inversor_num). @variable_codigo = v2.Variables.codigo. Iguales al vigente: cambio = 0. Audita UMBRAL_INVERSOR_GUARDAR (entidad Umbrales).
-- CAMBIOS DE FIRMA: se QUITA @inversor_id (guid): el inversor se identifica por @inversor_num. variable_id -> variable_num; UmbralesInversor -> Umbrales (umbral_num sale como umbral_id).
-- REVERSA: DROP PROCEDURE dbo.sp_vx_umbral_inversor_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_umbral_inversor_guardar_v2
    @actor_id           UNIQUEIDENTIFIER,
    @ambito             VARCHAR(8),
    @variable_codigo    VARCHAR(50),
    @modelo_inversor_id SMALLINT       = NULL,
    @inversor_num       SMALLINT       = NULL,
    @umbral_min         DECIMAL(18, 6) = NULL,
    @umbral_max         DECIMAL(18, 6) = NULL,
    @habilitado         BIT            = 1,
    @umbral_paro        DECIMAL(18, 6) = NULL,
    @histeresis         DECIMAL(18, 6) = NULL,
    @motivo             NVARCHAR(300),
    @vigente_desde      DATETIME2(3)   = NULL,
    @ip_origen          VARCHAR(45)    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @ambito = UPPER(LTRIM(RTRIM(ISNULL(@ambito, ''))));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    DECLARE @id_texto NVARCHAR(100) = CONCAT(@ambito, N'|', ISNULL(CAST(@modelo_inversor_id AS NVARCHAR(10)), ISNULL(CAST(@inversor_num AS NVARCHAR(10)), N'')), N'|', @variable_codigo);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'UMBRAL_INVERSOR_GUARDAR', 'Umbrales', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @ambito NOT IN ('MODELO', 'INVERSOR') THROW 50400, N'El ambito debe ser MODELO o INVERSOR.', 1;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    DECLARE @variable_num SMALLINT = (SELECT variable_num FROM v2.Variables WHERE codigo = @variable_codigo);
    IF @variable_num IS NULL THROW 50404, N'La variable no existe.', 1;
    IF @ambito = 'MODELO'
    BEGIN
        IF @modelo_inversor_id IS NULL OR @inversor_num IS NOT NULL THROW 50400, N'El ambito MODELO lleva solo el modelo de inversor.', 1;
        IF NOT EXISTS (SELECT 1 FROM v2.ModelosInversor WHERE modelo_inversor_id = @modelo_inversor_id) THROW 50404, N'El modelo de inversor no existe.', 1;
    END
    ELSE
    BEGIN
        IF @modelo_inversor_id IS NOT NULL OR @inversor_num IS NULL THROW 50400, N'El ambito INVERSOR lleva solo el inversor.', 1;
        IF NOT EXISTS (SELECT 1 FROM v2.Inversores WHERE inversor_num = @inversor_num) THROW 50404, N'El inversor no existe.', 1;
    END
    IF @umbral_min IS NOT NULL AND @umbral_max IS NOT NULL AND @umbral_min > @umbral_max THROW 50400, N'El minimo no puede ser mayor que el maximo.', 1;
    IF @histeresis IS NOT NULL AND @histeresis < 0 THROW 50400, N'La histeresis no puede ser negativa.', 1;
    SET @habilitado = ISNULL(@habilitado, 1);
    SET @vigente_desde = ISNULL(@vigente_desde, SYSUTCDATETIME());
    BEGIN TRANSACTION;
    DECLARE @u INT, @a_min DECIMAL(18, 6), @a_max DECIMAL(18, 6), @a_hab BIT, @a_paro DECIMAL(18, 6), @a_hist DECIMAL(18, 6), @a_desde DATETIME2(3);
    SELECT @u = umbral_num, @a_min = umbral_min, @a_max = umbral_max, @a_hab = habilitado, @a_paro = umbral_paro, @a_hist = histeresis, @a_desde = vigente_desde
    FROM v2.Umbrales WITH (UPDLOCK, HOLDLOCK)
    WHERE ambito = @ambito AND ISNULL(modelo_inversor_id, -1) = ISNULL(@modelo_inversor_id, -1)
      AND ISNULL(inversor_num, -1) = ISNULL(@inversor_num, -1) AND variable_num = @variable_num AND vigente_hasta IS NULL;
    IF @u IS NOT NULL AND @a_hab = @habilitado
       AND (@a_min = @umbral_min OR (@a_min IS NULL AND @umbral_min IS NULL))
       AND (@a_max = @umbral_max OR (@a_max IS NULL AND @umbral_max IS NULL))
       AND (@a_paro = @umbral_paro OR (@a_paro IS NULL AND @umbral_paro IS NULL))
       AND (@a_hist = @histeresis OR (@a_hist IS NULL AND @histeresis IS NULL))
    BEGIN
        COMMIT TRANSACTION;
        SELECT @u AS umbral_id, @ambito AS ambito, @modelo_inversor_id AS modelo_inversor_id, @inversor_num AS inversor_num,
               @variable_codigo AS variable_codigo, @a_min AS umbral_min, @a_max AS umbral_max, @a_hab AS habilitado,
               @a_paro AS umbral_paro, @a_hist AS histeresis, @a_desde AS vigente_desde, CAST(0 AS BIT) AS cambio;
        RETURN;
    END
    IF @u IS NOT NULL AND @vigente_desde <= @a_desde
        THROW 50400, N'La vigencia nueva debe ser posterior al inicio de la vigencia actual del umbral.', 1;
    IF @u IS NOT NULL UPDATE v2.Umbrales SET vigente_hasta = @vigente_desde WHERE umbral_num = @u;
    DECLARE @nuevo INT;
    INSERT INTO v2.Umbrales (ambito, modelo_inversor_id, inversor_num, variable_num, umbral_min, umbral_max, habilitado, umbral_paro, histeresis, vigente_desde, cambiado_por, motivo)
    VALUES (@ambito, @modelo_inversor_id, @inversor_num, @variable_num, @umbral_min, @umbral_max, @habilitado, @umbral_paro, @histeresis, @vigente_desde, @actor_id, @motivo);
    SET @nuevo = SCOPE_IDENTITY();
    DECLARE @a NVARCHAR(MAX) = (SELECT @a_min AS umbral_min, @a_max AS umbral_max, @a_hab AS habilitado, @a_paro AS umbral_paro, @a_hist AS histeresis, @a_desde AS vigente_desde
                                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @d NVARCHAR(MAX) = (SELECT @umbral_min AS umbral_min, @umbral_max AS umbral_max, @habilitado AS habilitado, @umbral_paro AS umbral_paro, @histeresis AS histeresis, @vigente_desde AS vigente_desde
                                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'UMBRAL_INVERSOR_GUARDAR', 'Umbrales', @id_texto, @a, @d, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT @nuevo AS umbral_id, @ambito AS ambito, @modelo_inversor_id AS modelo_inversor_id, @inversor_num AS inversor_num,
           @variable_codigo AS variable_codigo, @umbral_min AS umbral_min, @umbral_max AS umbral_max, @habilitado AS habilitado,
           @umbral_paro AS umbral_paro, @histeresis AS histeresis, @vigente_desde AS vigente_desde, CAST(1 AS BIT) AS cambio;
END
GO
SET NOEXEC OFF;
GO
