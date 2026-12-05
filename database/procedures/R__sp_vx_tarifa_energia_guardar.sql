SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_tarifa_energia_guardar.sql  (F07 / S2 etapa 3, V028)
-- Guarda una tarifa de energia (COP/kWh) por planta y franja con vigencia.
--   @planta_id NULL = la unica planta; @franja 'UNICA' | 'PUNTA' | 'FUERA_PUNTA' (catalogo FRANJA_TARIFA, 50400 si no existe);
--   @desde, @hasta (NULL = vigente), @cop_kwh >= 0, @fuente (texto), @es_estimado (1 = estimado, por defecto).
-- Vigencias: la tabla NUNCA se borra ni se sobrescribe. Un valor nuevo con @desde posterior al vigente (hasta NULL) lo cierra el dia
-- anterior (hasta = @desde - 1) y queda abierto; con @hasta se puede cargar un tramo ya cerrado (historia). Un tramo que se traslape
-- con otro de la misma clave da 50409. El valor mas especifico (de la planta) gana al general (planta_id NULL) al consultarlo.
-- Solo ADMINISTRADOR (50403). @motivo obligatorio (10 a 300). Audita TARIFA_ENERGIA_GUARDAR.
-- Re-ejecutable. Requiere V028.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_tarifa_energia_guardar
    @actor_id UNIQUEIDENTIFIER,
    @desde    DATE,
    @cop_kwh  DECIMAL(10, 2),
    @fuente   NVARCHAR(300),
    @planta_id UNIQUEIDENTIFIER = NULL,
    @franja   VARCHAR(30) = 'UNICA',
    @hasta    DATE = NULL,
    @es_estimado BIT = 1,
    @motivo   NVARCHAR(300),
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = N'TarifasEnergia';
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'TARIFA_ENERGIA_GUARDAR', 'TarifasEnergia', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    IF @desde IS NULL OR (@hasta IS NOT NULL AND @hasta < @desde) THROW 50400, N'La vigencia no es valida: indica @desde y que @hasta no sea anterior.', 1;
    SET @fuente = LTRIM(RTRIM(ISNULL(@fuente, N'')));
    IF @fuente = N'' THROW 50400, N'Indica la fuente del valor.', 1;
    IF @cop_kwh IS NULL OR @cop_kwh < 0 THROW 50400, N'El valor en COP/kWh debe ser 0 o mas.', 1;
    IF @planta_id IS NULL AND (SELECT COUNT(*) FROM dbo.Plantas) = 1 SELECT @planta_id = planta_id FROM dbo.Plantas;
    IF @planta_id IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Plantas WHERE planta_id = @planta_id) THROW 50400, N'Indica la planta de la tarifa.', 1;
    DECLARE @franja_id SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'FRANJA_TARIFA' AND codigo = @franja AND activo = 1);
    IF @franja_id IS NULL THROW 50400, N'La franja no existe en el catalogo FRANJA_TARIFA.', 1;
    SET @es_estimado = ISNULL(@es_estimado, 1);

    BEGIN TRANSACTION;
    DECLARE @ab INT, @ab_desde DATE;
    SELECT @ab = tarifa_id, @ab_desde = desde FROM dbo.TarifasEnergia WITH (UPDLOCK, HOLDLOCK) WHERE (planta_id = @planta_id OR (planta_id IS NULL AND @planta_id IS NULL)) AND franja_valor_id = @franja_id AND hasta IS NULL;
    IF EXISTS (SELECT 1 FROM dbo.TarifasEnergia x
               WHERE x.planta_id = @planta_id AND x.franja_valor_id = @franja_id AND NOT (x.tarifa_id = ISNULL(@ab, -1) AND @hasta IS NULL AND @desde > @ab_desde)
                 AND x.desde <= ISNULL(@hasta, '9999-12-31') AND ISNULL(x.hasta, '9999-12-31') >= @desde)
        THROW 50409, N'La vigencia se traslapa con otra del mismo concepto.', 1;
    DECLARE @antes NVARCHAR(MAX) = NULL;
    IF @ab IS NOT NULL AND @hasta IS NULL AND @desde > @ab_desde
    BEGIN
        SELECT @antes = (SELECT tarifa_id, desde, hasta, cop_kwh FROM dbo.TarifasEnergia WHERE tarifa_id = @ab FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        UPDATE dbo.TarifasEnergia SET hasta = DATEADD(DAY, -1, @desde) WHERE tarifa_id = @ab;
    END
    INSERT INTO dbo.TarifasEnergia (planta_id, franja_valor_id, desde, hasta, cop_kwh, fuente, es_estimado) VALUES (@planta_id, @franja_id, @desde, @hasta, @cop_kwh, @fuente, @es_estimado);
    DECLARE @nuevo_id INT = SCOPE_IDENTITY();
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @franja AS franja, @desde AS desde, @hasta AS hasta, @cop_kwh AS cop_kwh, @fuente AS fuente, @es_estimado AS es_estimado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'TARIFA_ENERGIA_GUARDAR', 'TarifasEnergia', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT tarifa_id AS tarifa_id, planta_id, franja_valor_id, desde, hasta, cop_kwh, fuente, es_estimado FROM dbo.TarifasEnergia WHERE tarifa_id = @nuevo_id;
END
GO
