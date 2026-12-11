SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_capacidad_linea_formato_guardar.sql  (F07 / S2, V026)
-- Guarda la capacidad (piezas por minuto) de una linea para un formato, con vigencia.
--   @linea_id  GUID de la linea (50404 si no existe)
--   @formato_id  formato existente, o @formato = "60x60" (ancho x largo en cm; se crea si no existe)
--   @piezas_min  > 0 (50400)
--   @vigente_desde  DATE desde la que vale (default: la fecha de @instante, UTC)
-- Cierra la capacidad vigente anterior del mismo par linea-formato (vigente_hasta = el dia anterior) y abre la nueva;
-- si el valor es el mismo no hace nada (devuelve la vigente). Una vigencia anterior o igual a la ya vigente da 50409.
-- Solo ADMINISTRADOR o DIRECTOR_PRODUCCION (50403). Audita PROD_CAPACIDAD_GUARDAR.
-- Devuelve: cap_id, linea_id, linea_codigo, formato_id, formato, piezas_min, vigente_desde, vigente_hasta, cambio.
-- @motivo (opcional, ultimo parametro; mejoras 16/21): lo que escribio la persona viaja a Auditoria.motivo; sin el, el texto automatico de siempre.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_capacidad_linea_formato_guardar
    @actor_id       UNIQUEIDENTIFIER,
    @linea_id       UNIQUEIDENTIFIER,
    @piezas_min     DECIMAL(7, 2),
    @formato_id     INT = NULL,
    @formato        NVARCHAR(30) = NULL,
    @vigente_desde  DATE = NULL,
    @ip_origen      VARCHAR(45) = NULL,
    @instante       DATETIME2(3) = NULL,
    @motivo         NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CAST(@linea_id AS NVARCHAR(100));
    EXEC dbo.sp_vx_actor_produccion_verificar @actor_id, 'PROD_CAPACIDAD_GUARDAR', 'CapacidadLineaFormato', @id_texto, @ip_origen,
                                              @username OUTPUT, @contexto OUTPUT;

    DECLARE @linea_cod VARCHAR(30) = (SELECT codigo FROM dbo.Lineas WHERE linea_id = @linea_id);
    IF @linea_cod IS NULL
        THROW 50404, N'La linea no existe.', 1;
    IF @piezas_min IS NULL OR @piezas_min <= 0
        THROW 50400, N'Las piezas por minuto deben ser mayores que cero.', 1;

    BEGIN TRANSACTION;

    IF @formato_id IS NULL AND @formato IS NOT NULL
    BEGIN
        DECLARE @fmt NVARCHAR(30) = REPLACE(REPLACE(REPLACE(REPLACE(UPPER(@formato), N' ', N''), NCHAR(215), N'X'), N'*', N'X'), N'CM', N'');
        DECLARE @pos INT = CHARINDEX(N'X', @fmt);
        DECLARE @ancho SMALLINT = CASE WHEN @pos > 1 THEN TRY_CAST(LEFT(@fmt, @pos - 1) AS SMALLINT) END;
        DECLARE @largo SMALLINT = CASE WHEN @pos > 1 THEN TRY_CAST(SUBSTRING(@fmt, @pos + 1, 20) AS SMALLINT) END;
        IF @ancho IS NULL OR @largo IS NULL OR @ancho NOT BETWEEN 1 AND 999 OR @largo NOT BETWEEN 1 AND 999
            THROW 50400, N'Formato no valido (use p. ej. 60x60).', 1;
        SELECT @formato_id = formato_id FROM dbo.ProduccionFormatos WHERE ancho_cm = @ancho AND largo_cm = @largo;
        IF @formato_id IS NULL
        BEGIN
            INSERT INTO dbo.ProduccionFormatos (ancho_cm, largo_cm) VALUES (@ancho, @largo);
            SET @formato_id = SCOPE_IDENTITY();
        END
    END
    IF @formato_id IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.ProduccionFormatos WHERE formato_id = @formato_id)
        THROW 50404, N'El formato no existe.', 1;

    SET @vigente_desde = ISNULL(@vigente_desde, CAST(ISNULL(@instante, SYSUTCDATETIME()) AS DATE));

    DECLARE @cap_id INT, @actual DECIMAL(7, 2), @actual_desde DATE;
    SELECT @cap_id = cap_id, @actual = piezas_min, @actual_desde = vigente_desde
    FROM dbo.CapacidadLineaFormato WITH (UPDLOCK, HOLDLOCK)
    WHERE linea_id = @linea_id AND formato_id = @formato_id AND vigente_hasta IS NULL;

    DECLARE @cambio BIT = 1;
    IF @cap_id IS NOT NULL AND @actual = @piezas_min
        SET @cambio = 0;
    ELSE
    BEGIN
        IF @cap_id IS NOT NULL AND @vigente_desde <= @actual_desde
            THROW 50409, N'Ya hay una capacidad vigente desde esa fecha o una posterior para esta linea y formato.', 1;
        IF EXISTS (SELECT 1 FROM dbo.CapacidadLineaFormato WHERE linea_id = @linea_id AND formato_id = @formato_id AND vigente_hasta >= @vigente_desde)
            THROW 50409, N'La nueva vigencia se solapa con una capacidad anterior cerrada.', 1;

        IF @cap_id IS NOT NULL
            UPDATE dbo.CapacidadLineaFormato SET vigente_hasta = DATEADD(DAY, -1, @vigente_desde) WHERE cap_id = @cap_id;

        INSERT INTO dbo.CapacidadLineaFormato (linea_id, formato_id, piezas_min, vigente_desde)
        VALUES (@linea_id, @formato_id, @piezas_min, @vigente_desde);
        SET @cap_id = SCOPE_IDENTITY();

        DECLARE @antes NVARCHAR(MAX) = (SELECT @actual AS piezas_min, @actual_desde AS vigente_desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @despues NVARCHAR(MAX) = (SELECT @piezas_min AS piezas_min, @vigente_desde AS vigente_desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        DECLARE @fmt_cod NVARCHAR(12) = (SELECT codigo FROM dbo.ProduccionFormatos WHERE formato_id = @formato_id);
        SET @motivo = ISNULL(@motivo, CONCAT(@linea_cod, N' ', @fmt_cod, N': ', ISNULL(CAST(@actual AS NVARCHAR(20)), N'sin capacidad'), N' -> ', @piezas_min, N' piezas/min'));
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PROD_CAPACIDAD_GUARDAR', 'CapacidadLineaFormato', @id_texto,
                                      @antes, @despues, @motivo, @ip_origen;
    END

    COMMIT TRANSACTION;

    SELECT c.cap_id, c.linea_id, @linea_cod AS linea_codigo, c.formato_id, f.codigo AS formato, c.piezas_min,
           c.vigente_desde, c.vigente_hasta, @cambio AS cambio
    FROM dbo.CapacidadLineaFormato c
    JOIN dbo.ProduccionFormatos f ON f.formato_id = c.formato_id
    WHERE c.cap_id = @cap_id;
END
GO
