SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.guardar_precio_repuesto.sql  (F07, esquema v2; version de R__sp_vx_precio_repuesto_guardar.sql)
-- ESCRITA, SIN APLICAR. Guarda el precio de un repuesto (COP por unidad) con vigencia en mantenimiento.PreciosRepuesto; la tabla nunca se borra ni se sobrescribe (un valor nuevo cierra el vigente el dia anterior;
-- un tramo con @hasta carga historia; traslape = 50409). Solo ADMINISTRADOR (50403). @motivo obligatorio (10 a 300). Audita PRECIO_REPUESTO_GUARDAR. Errores 50400/50403/50404/50409.
-- CAMBIOS DE FIRMA: @repuesto_id INT -> SMALLINT (mantenimiento.Repuestos; ids nuevos, V057);  @planta_id UNIQUEIDENTIFIER -> @planta_num TINYINT (NULL = general).
-- Devuelve: precio_id, repuesto_id, planta_num, desde, hasta, cop_unidad, fuente.
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE mantenimiento.guardar_precio_repuesto;
-- ============================================================
CREATE OR ALTER PROCEDURE mantenimiento.guardar_precio_repuesto
    @actor_id    UNIQUEIDENTIFIER,
    @repuesto_id SMALLINT,
    @desde       DATE,
    @cop_unidad  DECIMAL(12, 2),
    @fuente      NVARCHAR(300),
    @planta_num  TINYINT = NULL,
    @hasta       DATE = NULL,
    @motivo      NVARCHAR(300),
    @ip_origen   VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = N'PreciosRepuesto';
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR,ING_MANT_MECANICO,ING_MANT_ELECTRICO', 'PRECIO_REPUESTO_GUARDAR', 'PreciosRepuesto', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    IF @desde IS NULL OR (@hasta IS NOT NULL AND @hasta < @desde) THROW 50400, N'La vigencia no es valida: indica @desde y que @hasta no sea anterior.', 1;
    SET @fuente = LTRIM(RTRIM(ISNULL(@fuente, N'')));
    IF @fuente = N'' THROW 50400, N'Indica la fuente del valor.', 1;
    IF @cop_unidad IS NULL OR @cop_unidad < 0 THROW 50400, N'El precio por unidad debe ser 0 o mas.', 1;
    IF NOT EXISTS (SELECT 1 FROM mantenimiento.Repuestos WHERE repuesto_id = @repuesto_id) THROW 50404, N'El repuesto no existe.', 1;
    IF @planta_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM planta.Plantas WHERE planta_num = @planta_num) THROW 50400, N'La planta no existe.', 1;

    BEGIN TRANSACTION;

    DECLARE @ab INT, @ab_desde DATE;
    SELECT @ab = precio_id, @ab_desde = desde FROM mantenimiento.PreciosRepuesto WITH (UPDLOCK, HOLDLOCK)
    WHERE (planta_num = @planta_num OR (planta_num IS NULL AND @planta_num IS NULL)) AND repuesto_id = @repuesto_id AND hasta IS NULL;

    IF EXISTS (SELECT 1 FROM mantenimiento.PreciosRepuesto x
               WHERE (x.planta_num = @planta_num OR (x.planta_num IS NULL AND @planta_num IS NULL)) AND x.repuesto_id = @repuesto_id
                 AND NOT (x.precio_id = ISNULL(@ab, -1) AND @hasta IS NULL AND @desde > @ab_desde)
                 AND x.desde <= ISNULL(@hasta, '9999-12-31') AND ISNULL(x.hasta, '9999-12-31') >= @desde)
        THROW 50409, N'La vigencia se traslapa con otra del mismo concepto.', 1;

    DECLARE @antes NVARCHAR(MAX) = NULL;
    IF @ab IS NOT NULL AND @hasta IS NULL AND @desde > @ab_desde
    BEGIN
        SELECT @antes = (SELECT precio_id, desde, hasta, cop_unidad FROM mantenimiento.PreciosRepuesto WHERE precio_id = @ab FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        UPDATE mantenimiento.PreciosRepuesto SET hasta = DATEADD(DAY, -1, @desde) WHERE precio_id = @ab;
    END

    INSERT INTO mantenimiento.PreciosRepuesto (repuesto_id, planta_num, desde, hasta, cop_unidad, fuente) VALUES (@repuesto_id, @planta_num, @desde, @hasta, @cop_unidad, @fuente);
    DECLARE @nuevo_id INT = CAST(SCOPE_IDENTITY() AS INT);
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @repuesto_id AS repuesto_id, @desde AS desde, @hasta AS hasta, @cop_unidad AS cop_unidad, @fuente AS fuente FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'PRECIO_REPUESTO_GUARDAR', 'PreciosRepuesto', @id_texto, @antes, @nuevo, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT precio_id, repuesto_id, planta_num, desde, hasta, cop_unidad, fuente FROM mantenimiento.PreciosRepuesto WHERE precio_id = @nuevo_id;
END
GO
