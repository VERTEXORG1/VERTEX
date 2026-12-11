SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_umbral_inversor_guardar.sql  (F07 · S2 · V019)
-- Cambia un umbral por modelo de inversor o por inversor, con vigencia: cierra la fila vigente de UmbralesInversor y abre otra
-- (misma transaccion que la auditoria). dbo.fn_vx_umbral lee de aqui: INVERSOR > MODELO > ConfiguracionVariables.
--   @ambito 'MODELO' (con @modelo_inversor_id) o 'INVERSOR' (con @inversor_id o @inversor_num); 50400 si no coincide.
--   @variable_codigo: codigo de dbo.Variables (50404 si no existe).
--   @umbral_min <= @umbral_max (50400). @umbral_paro y @histeresis (C3): NULL = solo aviso; @histeresis >= 0.
--   @vigente_desde NULL = ahora (UTC); debe ser posterior al inicio de la vigencia actual (50400).
--   Mismos valores que el vigente: no hace nada (cambio = 0). Solo ADMINISTRADOR (50403); @motivo obligatorio (50400).
--   Audita UMBRAL_INVERSOR_GUARDAR.
-- Devuelve: umbral_id, ambito, modelo_inversor_id, inversor_num, variable_codigo, umbral_min, umbral_max, habilitado,
--           umbral_paro, histeresis, vigente_desde, cambio (0/1).
-- [2c-5] el parametro del actor se llama @actor_id (antes @usuario_id) y va primero, como en los demas procedimientos de edicion.
-- Re-ejecutable. Requiere V019.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_umbral_inversor_guardar
    @actor_id           UNIQUEIDENTIFIER,
    @ambito             VARCHAR(8),
    @variable_codigo    VARCHAR(50),
    @modelo_inversor_id SMALLINT         = NULL,
    @inversor_id        UNIQUEIDENTIFIER = NULL,
    @inversor_num       SMALLINT         = NULL,
    @umbral_min         DECIMAL(18, 6)   = NULL,
    @umbral_max         DECIMAL(18, 6)   = NULL,
    @habilitado         BIT              = 1,
    @umbral_paro        DECIMAL(18, 6)   = NULL,
    @histeresis         DECIMAL(18, 6)   = NULL,
    @motivo             NVARCHAR(300),
    @vigente_desde      DATETIME2(3)     = NULL,
    @ip_origen          VARCHAR(45)      = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @ambito = UPPER(LTRIM(RTRIM(ISNULL(@ambito, ''))));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    DECLARE @id_texto NVARCHAR(100) = CONCAT(@ambito, N'|', ISNULL(CAST(@modelo_inversor_id AS NVARCHAR(10)), ISNULL(CAST(@inversor_num AS NVARCHAR(10)), N'')), N'|', @variable_codigo);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'UMBRAL_INVERSOR_GUARDAR', 'UmbralesInversor', @id_texto, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @ambito NOT IN ('MODELO', 'INVERSOR')
        THROW 50400, N'El ambito debe ser MODELO o INVERSOR.', 1;
    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    DECLARE @variable_id UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = @variable_codigo);
    IF @variable_id IS NULL
        THROW 50404, N'La variable no existe.', 1;

    IF @ambito = 'MODELO'
    BEGIN
        IF @modelo_inversor_id IS NULL OR @inversor_id IS NOT NULL OR @inversor_num IS NOT NULL
            THROW 50400, N'El ambito MODELO lleva solo el modelo de inversor.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.ModelosInversor WHERE modelo_inversor_id = @modelo_inversor_id)
            THROW 50404, N'El modelo de inversor no existe.', 1;
    END
    ELSE
    BEGIN
        IF @modelo_inversor_id IS NOT NULL OR (@inversor_id IS NULL AND @inversor_num IS NULL)
            THROW 50400, N'El ambito INVERSOR lleva solo el inversor.', 1;
        SELECT @inversor_id = inversor_id, @inversor_num = inversor_num
        FROM dbo.Inversores
        WHERE (@inversor_id IS NOT NULL AND inversor_id = @inversor_id) OR (@inversor_id IS NULL AND inversor_num = @inversor_num);
        IF @inversor_id IS NULL
            THROW 50404, N'El inversor no existe.', 1;
    END

    IF @umbral_min IS NOT NULL AND @umbral_max IS NOT NULL AND @umbral_min > @umbral_max
        THROW 50400, N'El minimo no puede ser mayor que el maximo.', 1;
    IF @histeresis IS NOT NULL AND @histeresis < 0
        THROW 50400, N'La histeresis no puede ser negativa.', 1;
    SET @habilitado = ISNULL(@habilitado, 1);

    SET @vigente_desde = ISNULL(@vigente_desde, SYSUTCDATETIME());

    BEGIN TRANSACTION;

    DECLARE @u INT, @a_min DECIMAL(18, 6), @a_max DECIMAL(18, 6), @a_hab BIT, @a_paro DECIMAL(18, 6), @a_hist DECIMAL(18, 6), @a_desde DATETIME2(3);
    SELECT @u = umbral_id, @a_min = umbral_min, @a_max = umbral_max, @a_hab = habilitado, @a_paro = umbral_paro,
           @a_hist = histeresis, @a_desde = vigente_desde
    FROM dbo.UmbralesInversor WITH (UPDLOCK, HOLDLOCK)
    WHERE ambito = @ambito AND ISNULL(modelo_inversor_id, -1) = ISNULL(@modelo_inversor_id, -1)
      AND ISNULL(inversor_id, '00000000-0000-0000-0000-000000000000') = ISNULL(@inversor_id, '00000000-0000-0000-0000-000000000000')
      AND variable_id = @variable_id AND vigente_hasta IS NULL;

    IF @u IS NOT NULL AND @a_hab = @habilitado
       -- [11/12] comparacion con NULL explicita: el centinela -9E15 no cabia en DECIMAL(18,6) (error 8115)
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

    IF @u IS NOT NULL
        UPDATE dbo.UmbralesInversor SET vigente_hasta = @vigente_desde WHERE umbral_id = @u;

    DECLARE @nuevo INT;
    INSERT INTO dbo.UmbralesInversor (ambito, modelo_inversor_id, inversor_id, variable_id, umbral_min, umbral_max, habilitado,
                                      umbral_paro, histeresis, vigente_desde, cambiado_por, motivo)
    VALUES (@ambito, @modelo_inversor_id, @inversor_id, @variable_id, @umbral_min, @umbral_max, @habilitado,
            @umbral_paro, @histeresis, @vigente_desde, @actor_id, @motivo);
    SET @nuevo = SCOPE_IDENTITY();

    DECLARE @a NVARCHAR(MAX) = (SELECT @a_min AS umbral_min, @a_max AS umbral_max, @a_hab AS habilitado, @a_paro AS umbral_paro,
                                       @a_hist AS histeresis, @a_desde AS vigente_desde
                                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @d NVARCHAR(MAX) = (SELECT @umbral_min AS umbral_min, @umbral_max AS umbral_max, @habilitado AS habilitado,
                                       @umbral_paro AS umbral_paro, @histeresis AS histeresis, @vigente_desde AS vigente_desde
                                FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'UMBRAL_INVERSOR_GUARDAR', 'UmbralesInversor', @id_texto,
                                  @a, @d, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @nuevo AS umbral_id, @ambito AS ambito, @modelo_inversor_id AS modelo_inversor_id, @inversor_num AS inversor_num,
           @variable_codigo AS variable_codigo, @umbral_min AS umbral_min, @umbral_max AS umbral_max, @habilitado AS habilitado,
           @umbral_paro AS umbral_paro, @histeresis AS histeresis, @vigente_desde AS vigente_desde, CAST(1 AS BIT) AS cambio;
END
GO
