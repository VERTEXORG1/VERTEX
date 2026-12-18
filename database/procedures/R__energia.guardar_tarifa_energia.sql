SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__energia.guardar_tarifa_energia.sql  (F07, esquema v2; requiere V059 energia.CostosUnitarios)
-- Version _v2 de sp_vx_tarifa_energia_guardar. Misma logica (COP/kWh por planta y franja con vigencia; cierra el abierto el dia anterior; traslape 50409; ADMINISTRADOR 50403).
-- CAMBIO DE FIRMA: @planta_id (guid) -> @planta_num (tinyint; NULL = la unica planta). Escribe la FORMA TARIFA de energia.CostosUnitarios (franja_catalogo_id, cop_kwh).
-- Devuelve 1 fila: costo_id (antes tarifa_id), planta_num, franja_catalogo_id (antes franja_valor_id), desde, hasta, cop_kwh, fuente, es_estimado.
-- Audita TARIFA_ENERGIA_GUARDAR (entidad 'CostosUnitarios'). Re-ejecutable.
-- ============================================================
CREATE OR ALTER PROCEDURE energia.guardar_tarifa_energia
    @actor_id UNIQUEIDENTIFIER,
    @desde    DATE,
    @cop_kwh  DECIMAL(10, 2),
    @fuente   NVARCHAR(300),
    @planta_num TINYINT = NULL,
    @franja   VARCHAR(30) = 'UNICA',
    @hasta    DATE = NULL,
    @es_estimado BIT = 1,
    @motivo   NVARCHAR(300),
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = N'CostosUnitarios';
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'TARIFA_ENERGIA_GUARDAR', 'CostosUnitarios', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    IF @desde IS NULL OR (@hasta IS NOT NULL AND @hasta < @desde) THROW 50400, N'La vigencia no es valida: indica @desde y que @hasta no sea anterior.', 1;
    SET @fuente = LTRIM(RTRIM(ISNULL(@fuente, N'')));
    IF @fuente = N'' THROW 50400, N'Indica la fuente del valor.', 1;
    IF @cop_kwh IS NULL OR @cop_kwh < 0 THROW 50400, N'El valor en COP/kWh debe ser 0 o mas.', 1;
    IF @planta_num IS NULL AND (SELECT COUNT(*) FROM planta.Plantas) = 1 SELECT @planta_num = planta_num FROM planta.Plantas;
    IF @planta_num IS NULL OR NOT EXISTS (SELECT 1 FROM planta.Plantas WHERE planta_num = @planta_num) THROW 50400, N'Indica la planta de la tarifa.', 1;
    DECLARE @franja_id SMALLINT = (SELECT catalogo_id FROM sistema.Catalogos WHERE catalogo = 'FRANJA_TARIFA' AND codigo = @franja AND activo = 1);
    IF @franja_id IS NULL THROW 50400, N'La franja no existe en el catalogo FRANJA_TARIFA.', 1;
    SET @es_estimado = ISNULL(@es_estimado, 1);

    BEGIN TRANSACTION;
    DECLARE @ab INT, @ab_desde DATE;
    SELECT @ab = costo_id, @ab_desde = desde FROM energia.CostosUnitarios WITH (UPDLOCK, HOLDLOCK)
    WHERE planta_num = @planta_num AND franja_catalogo_id = @franja_id AND hasta IS NULL;
    IF EXISTS (SELECT 1 FROM energia.CostosUnitarios x
               WHERE x.planta_num = @planta_num AND x.franja_catalogo_id = @franja_id AND NOT (x.costo_id = ISNULL(@ab, -1) AND @hasta IS NULL AND @desde > @ab_desde)
                 AND x.desde <= ISNULL(@hasta, '9999-12-31') AND ISNULL(x.hasta, '9999-12-31') >= @desde)
        THROW 50409, N'La vigencia se traslapa con otra del mismo concepto.', 1;
    DECLARE @antes NVARCHAR(MAX) = NULL;
    IF @ab IS NOT NULL AND @hasta IS NULL AND @desde > @ab_desde
    BEGIN
        SELECT @antes = (SELECT costo_id, desde, hasta, cop_kwh FROM energia.CostosUnitarios WHERE costo_id = @ab FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        UPDATE energia.CostosUnitarios SET hasta = DATEADD(DAY, -1, @desde) WHERE costo_id = @ab;
    END
    INSERT INTO energia.CostosUnitarios (planta_num, franja_catalogo_id, concepto_catalogo_id, desde, hasta, cop_kwh, valor_cop, valor_min_cop, valor_max_cop, fuente, es_estimado)
    VALUES (@planta_num, @franja_id, NULL, @desde, @hasta, @cop_kwh, NULL, NULL, NULL, @fuente, @es_estimado);
    DECLARE @nuevo_id INT = SCOPE_IDENTITY();
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @franja AS franja, @desde AS desde, @hasta AS hasta, @cop_kwh AS cop_kwh, @fuente AS fuente, @es_estimado AS es_estimado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'TARIFA_ENERGIA_GUARDAR', 'CostosUnitarios', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT costo_id, planta_num, franja_catalogo_id, desde, hasta, cop_kwh, fuente, es_estimado FROM energia.CostosUnitarios WHERE costo_id = @nuevo_id;
END
GO
