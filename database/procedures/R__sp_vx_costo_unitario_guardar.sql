SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_costo_unitario_guardar.sql  (F07 / S2 etapa 3, V028)
-- Guarda un costo unitario (hora de tecnico, hora de linea parada) con vigencia. La tabla nace VACIA: sin valor, el informe dice «sin precio».
--   @planta_id NULL = general (todas las plantas); @concepto (catalogo CONCEPTO_COSTO, 50400 si no existe);
--   un valor unico (@valor_cop) o un rango (@valor_min_cop y @valor_max_cop); @desde, @hasta, @fuente, @es_estimado.
-- Vigencias: la tabla NUNCA se borra ni se sobrescribe. Un valor nuevo con @desde posterior al vigente (hasta NULL) lo cierra el dia
-- anterior (hasta = @desde - 1) y queda abierto; con @hasta se puede cargar un tramo ya cerrado (historia). Un tramo que se traslape
-- con otro de la misma clave da 50409. El valor mas especifico (de la planta) gana al general (planta_id NULL) al consultarlo.
-- Solo ADMINISTRADOR (50403). @motivo obligatorio (10 a 300). Audita COSTO_UNITARIO_GUARDAR.
-- Re-ejecutable. Requiere V028.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_costo_unitario_guardar
    @actor_id UNIQUEIDENTIFIER,
    @concepto VARCHAR(30),
    @desde    DATE,
    @fuente   NVARCHAR(300),
    @valor_cop DECIMAL(12, 2) = NULL,
    @valor_min_cop DECIMAL(12, 2) = NULL,
    @valor_max_cop DECIMAL(12, 2) = NULL,
    @planta_id UNIQUEIDENTIFIER = NULL,
    @hasta    DATE = NULL,
    @es_estimado BIT = 1,
    @motivo   NVARCHAR(300),
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = N'CostosUnitarios';
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'COSTO_UNITARIO_GUARDAR', 'CostosUnitarios', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    IF @desde IS NULL OR (@hasta IS NOT NULL AND @hasta < @desde) THROW 50400, N'La vigencia no es valida: indica @desde y que @hasta no sea anterior.', 1;
    SET @fuente = LTRIM(RTRIM(ISNULL(@fuente, N'')));
    IF @fuente = N'' THROW 50400, N'Indica la fuente del valor.', 1;
    IF @valor_cop IS NULL AND (@valor_min_cop IS NULL OR @valor_max_cop IS NULL) THROW 50400, N'Indica el valor o el rango (minimo y maximo).', 1;
    IF @valor_cop < 0 OR @valor_min_cop < 0 OR @valor_max_cop < 0 OR @valor_max_cop < @valor_min_cop THROW 50400, N'Los valores deben ser 0 o mas y el maximo no puede ser menor al minimo.', 1;
    IF @planta_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Plantas WHERE planta_id = @planta_id) THROW 50400, N'La planta no existe.', 1;
    DECLARE @concepto_id SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'CONCEPTO_COSTO' AND codigo = @concepto AND activo = 1);
    IF @concepto_id IS NULL THROW 50400, N'El concepto no existe en el catalogo CONCEPTO_COSTO.', 1;
    SET @es_estimado = ISNULL(@es_estimado, 1);

    BEGIN TRANSACTION;
    DECLARE @ab INT, @ab_desde DATE;
    SELECT @ab = costo_id, @ab_desde = desde FROM dbo.CostosUnitarios WITH (UPDLOCK, HOLDLOCK) WHERE (planta_id = @planta_id OR (planta_id IS NULL AND @planta_id IS NULL)) AND concepto_valor_id = @concepto_id AND hasta IS NULL;
    IF EXISTS (SELECT 1 FROM dbo.CostosUnitarios x
               WHERE (x.planta_id = @planta_id OR (x.planta_id IS NULL AND @planta_id IS NULL)) AND x.concepto_valor_id = @concepto_id AND NOT (x.costo_id = ISNULL(@ab, -1) AND @hasta IS NULL AND @desde > @ab_desde)
                 AND x.desde <= ISNULL(@hasta, '9999-12-31') AND ISNULL(x.hasta, '9999-12-31') >= @desde)
        THROW 50409, N'La vigencia se traslapa con otra del mismo concepto.', 1;
    DECLARE @antes NVARCHAR(MAX) = NULL;
    IF @ab IS NOT NULL AND @hasta IS NULL AND @desde > @ab_desde
    BEGIN
        SELECT @antes = (SELECT costo_id, desde, hasta, valor_cop, valor_min_cop, valor_max_cop FROM dbo.CostosUnitarios WHERE costo_id = @ab FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        UPDATE dbo.CostosUnitarios SET hasta = DATEADD(DAY, -1, @desde) WHERE costo_id = @ab;
    END
    INSERT INTO dbo.CostosUnitarios (planta_id, concepto_valor_id, desde, hasta, valor_cop, valor_min_cop, valor_max_cop, fuente, es_estimado) VALUES (@planta_id, @concepto_id, @desde, @hasta, @valor_cop, @valor_min_cop, @valor_max_cop, @fuente, @es_estimado);
    DECLARE @nuevo_id INT = SCOPE_IDENTITY();
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @concepto AS concepto, @desde AS desde, @hasta AS hasta, @valor_cop AS valor_cop, @valor_min_cop AS valor_min_cop, @valor_max_cop AS valor_max_cop, @fuente AS fuente FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'COSTO_UNITARIO_GUARDAR', 'CostosUnitarios', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT costo_id AS costo_id, planta_id, concepto_valor_id, desde, hasta, valor_cop, valor_min_cop, valor_max_cop, fuente, es_estimado FROM dbo.CostosUnitarios WHERE costo_id = @nuevo_id;
END
GO
