SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_precio_repuesto_guardar.sql  (F07 / S2 etapa 3, V028)
-- Guarda el precio de un repuesto (COP por unidad) con vigencia. La tabla nace VACIA: sin precio el repuesto sale «sin precio».
--   @repuesto_id (50404 si no existe); @planta_id NULL = general; @cop_unidad >= 0; @desde, @hasta; @fuente.
-- Vigencias: la tabla NUNCA se borra ni se sobrescribe. Un valor nuevo con @desde posterior al vigente (hasta NULL) lo cierra el dia
-- anterior (hasta = @desde - 1) y queda abierto; con @hasta se puede cargar un tramo ya cerrado (historia). Un tramo que se traslape
-- con otro de la misma clave da 50409. El valor mas especifico (de la planta) gana al general (planta_id NULL) al consultarlo.
-- Solo ADMINISTRADOR (50403). @motivo obligatorio (10 a 300). Audita PRECIO_REPUESTO_GUARDAR.
-- Re-ejecutable. Requiere V028.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_precio_repuesto_guardar
    @actor_id UNIQUEIDENTIFIER,
    @repuesto_id INT,
    @desde    DATE,
    @cop_unidad DECIMAL(12, 2),
    @fuente   NVARCHAR(300),
    @planta_id UNIQUEIDENTIFIER = NULL,
    @hasta    DATE = NULL,
    @motivo   NVARCHAR(300),
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = N'PreciosRepuesto';
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'PRECIO_REPUESTO_GUARDAR', 'PreciosRepuesto', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    IF @desde IS NULL OR (@hasta IS NOT NULL AND @hasta < @desde) THROW 50400, N'La vigencia no es valida: indica @desde y que @hasta no sea anterior.', 1;
    SET @fuente = LTRIM(RTRIM(ISNULL(@fuente, N'')));
    IF @fuente = N'' THROW 50400, N'Indica la fuente del valor.', 1;
    IF @cop_unidad IS NULL OR @cop_unidad < 0 THROW 50400, N'El precio por unidad debe ser 0 o mas.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.Repuestos WHERE repuesto_id = @repuesto_id) THROW 50404, N'El repuesto no existe.', 1;
    IF @planta_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Plantas WHERE planta_id = @planta_id) THROW 50400, N'La planta no existe.', 1;

    BEGIN TRANSACTION;
    DECLARE @ab INT, @ab_desde DATE;
    SELECT @ab = precio_id, @ab_desde = desde FROM dbo.PreciosRepuesto WITH (UPDLOCK, HOLDLOCK) WHERE (planta_id = @planta_id OR (planta_id IS NULL AND @planta_id IS NULL)) AND repuesto_id = @repuesto_id AND hasta IS NULL;
    IF EXISTS (SELECT 1 FROM dbo.PreciosRepuesto x
               WHERE (x.planta_id = @planta_id OR (x.planta_id IS NULL AND @planta_id IS NULL)) AND x.repuesto_id = @repuesto_id AND NOT (x.precio_id = ISNULL(@ab, -1) AND @hasta IS NULL AND @desde > @ab_desde)
                 AND x.desde <= ISNULL(@hasta, '9999-12-31') AND ISNULL(x.hasta, '9999-12-31') >= @desde)
        THROW 50409, N'La vigencia se traslapa con otra del mismo concepto.', 1;
    DECLARE @antes NVARCHAR(MAX) = NULL;
    IF @ab IS NOT NULL AND @hasta IS NULL AND @desde > @ab_desde
    BEGIN
        SELECT @antes = (SELECT precio_id, desde, hasta, cop_unidad FROM dbo.PreciosRepuesto WHERE precio_id = @ab FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        UPDATE dbo.PreciosRepuesto SET hasta = DATEADD(DAY, -1, @desde) WHERE precio_id = @ab;
    END
    INSERT INTO dbo.PreciosRepuesto (repuesto_id, planta_id, desde, hasta, cop_unidad, fuente) VALUES (@repuesto_id, @planta_id, @desde, @hasta, @cop_unidad, @fuente);
    DECLARE @nuevo_id INT = SCOPE_IDENTITY();
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @repuesto_id AS repuesto_id, @desde AS desde, @hasta AS hasta, @cop_unidad AS cop_unidad, @fuente AS fuente FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PRECIO_REPUESTO_GUARDAR', 'PreciosRepuesto', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT precio_id AS precio_id, repuesto_id, planta_id, desde, hasta, cop_unidad, fuente FROM dbo.PreciosRepuesto WHERE precio_id = @nuevo_id;
END
GO
