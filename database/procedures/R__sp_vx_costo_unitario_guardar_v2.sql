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
-- R__sp_vx_costo_unitario_guardar_v2.sql  (F07, esquema v2; requiere V059 v2.CostosUnitarios)
-- Version _v2 de sp_vx_costo_unitario_guardar. Misma logica (vigencias que nunca se borran: el nuevo cierra el abierto el dia anterior; traslape = 50409;
-- solo ADMINISTRADOR 50403; @motivo 10 a 300). CAMBIO DE FIRMA: @planta_id (guid) -> @planta_num (tinyint, NULL = general). Escribe la FORMA COSTO de v2.CostosUnitarios
-- (concepto_catalogo_id; franja y cop_kwh NULL). Devuelve 1 fila: costo_id, planta_num, concepto_catalogo_id, desde, hasta, valor_cop, valor_min_cop, valor_max_cop, fuente, es_estimado.
-- Audita COSTO_UNITARIO_GUARDAR en v2.Auditoria. Re-ejecutable.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_costo_unitario_guardar_v2
    @actor_id UNIQUEIDENTIFIER,
    @concepto VARCHAR(30),
    @desde    DATE,
    @fuente   NVARCHAR(300),
    @valor_cop DECIMAL(12, 2) = NULL,
    @valor_min_cop DECIMAL(12, 2) = NULL,
    @valor_max_cop DECIMAL(12, 2) = NULL,
    @planta_num TINYINT = NULL,
    @hasta    DATE = NULL,
    @es_estimado BIT = 1,
    @motivo   NVARCHAR(300),
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = N'CostosUnitarios';
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'COSTO_UNITARIO_GUARDAR', 'CostosUnitarios', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    IF @desde IS NULL OR (@hasta IS NOT NULL AND @hasta < @desde) THROW 50400, N'La vigencia no es valida: indica @desde y que @hasta no sea anterior.', 1;
    SET @fuente = LTRIM(RTRIM(ISNULL(@fuente, N'')));
    IF @fuente = N'' THROW 50400, N'Indica la fuente del valor.', 1;
    IF @valor_cop IS NULL AND (@valor_min_cop IS NULL OR @valor_max_cop IS NULL) THROW 50400, N'Indica el valor o el rango (minimo y maximo).', 1;
    IF @valor_cop < 0 OR @valor_min_cop < 0 OR @valor_max_cop < 0 OR @valor_max_cop < @valor_min_cop THROW 50400, N'Los valores deben ser 0 o mas y el maximo no puede ser menor al minimo.', 1;
    IF @planta_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Plantas WHERE planta_num = @planta_num) THROW 50400, N'La planta no existe.', 1;
    DECLARE @concepto_id SMALLINT = (SELECT catalogo_id FROM v2.Catalogos WHERE catalogo = 'CONCEPTO_COSTO' AND codigo = @concepto AND activo = 1);
    IF @concepto_id IS NULL THROW 50400, N'El concepto no existe en el catalogo CONCEPTO_COSTO.', 1;
    SET @es_estimado = ISNULL(@es_estimado, 1);
    -- La forma COSTO exige valor unico o rango completo; si llegan ambos se guarda el unico y el rango se descarta
    IF @valor_cop IS NOT NULL SELECT @valor_min_cop = NULL, @valor_max_cop = NULL;

    BEGIN TRANSACTION;
    DECLARE @ab INT, @ab_desde DATE;
    SELECT @ab = costo_id, @ab_desde = desde FROM v2.CostosUnitarios WITH (UPDLOCK, HOLDLOCK)
    WHERE (planta_num = @planta_num OR (planta_num IS NULL AND @planta_num IS NULL)) AND concepto_catalogo_id = @concepto_id AND hasta IS NULL;
    IF EXISTS (SELECT 1 FROM v2.CostosUnitarios x
               WHERE (x.planta_num = @planta_num OR (x.planta_num IS NULL AND @planta_num IS NULL)) AND x.concepto_catalogo_id = @concepto_id
                 AND NOT (x.costo_id = ISNULL(@ab, -1) AND @hasta IS NULL AND @desde > @ab_desde)
                 AND x.desde <= ISNULL(@hasta, '9999-12-31') AND ISNULL(x.hasta, '9999-12-31') >= @desde)
        THROW 50409, N'La vigencia se traslapa con otra del mismo concepto.', 1;
    DECLARE @antes NVARCHAR(MAX) = NULL;
    IF @ab IS NOT NULL AND @hasta IS NULL AND @desde > @ab_desde
    BEGIN
        SELECT @antes = (SELECT costo_id, desde, hasta, valor_cop, valor_min_cop, valor_max_cop FROM v2.CostosUnitarios WHERE costo_id = @ab FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        UPDATE v2.CostosUnitarios SET hasta = DATEADD(DAY, -1, @desde) WHERE costo_id = @ab;
    END
    INSERT INTO v2.CostosUnitarios (planta_num, franja_catalogo_id, concepto_catalogo_id, desde, hasta, cop_kwh, valor_cop, valor_min_cop, valor_max_cop, fuente, es_estimado)
    VALUES (@planta_num, NULL, @concepto_id, @desde, @hasta, NULL, @valor_cop, @valor_min_cop, @valor_max_cop, @fuente, @es_estimado);
    DECLARE @nuevo_id INT = SCOPE_IDENTITY();
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @concepto AS concepto, @desde AS desde, @hasta AS hasta, @valor_cop AS valor_cop, @valor_min_cop AS valor_min_cop, @valor_max_cop AS valor_max_cop, @fuente AS fuente FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'COSTO_UNITARIO_GUARDAR', 'CostosUnitarios', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT costo_id, planta_num, concepto_catalogo_id, desde, hasta, valor_cop, valor_min_cop, valor_max_cop, fuente, es_estimado FROM v2.CostosUnitarios WHERE costo_id = @nuevo_id;
END
GO
