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
-- R__sp_vx_capacidad_linea_formato_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_capacidad_linea_formato_guardar.sql)
-- ESCRITA, SIN APLICAR. Guarda la capacidad (piezas por minuto) de un sistema (antes linea) para un formato, con vigencia. MISMA logica y errores (50400/50403/50404/50409): cierra la vigente anterior del par
-- sistema-formato (vigente_hasta = dia anterior), abre la nueva; mismo valor = no cambia. Pestana PRODUCCION con nivel EDITAR (el ADMINISTRADOR siempre; V088). Audita PROD_CAPACIDAD_GUARDAR (entidad CapacidadFormato) en v2.Auditoria.
-- CAMBIOS DE FIRMA (guid -> numero): @linea_id UNIQUEIDENTIFIER -> @sistema_id SMALLINT. Salida: linea_id -> sistema_id, linea_codigo -> sistema_codigo (resto igual: cap_id INT, formato_id INT, formato, piezas_min, vigente_desde, vigente_hasta, cambio).
--   v2.ProduccionFormatos ya no tiene codigo y area_m2 calculados: al crear un formato (@formato = «60x60») este procedimiento los escribe (codigo = ancho + NCHAR(215) + largo; area_m2 = ancho*largo/10000, como la formula vieja).
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_capacidad_linea_formato_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_capacidad_linea_formato_guardar_v2
    @actor_id       UNIQUEIDENTIFIER,
    @sistema_id     SMALLINT,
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
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CAST(@sistema_id AS NVARCHAR(100));
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, NULL, 'PROD_CAPACIDAD_GUARDAR', 'CapacidadFormato', @id_texto, @ip_origen,
                                      @username OUTPUT, @contexto OUTPUT, @pestanas = 'PRODUCCION';

    DECLARE @sistema_cod VARCHAR(30) = (SELECT codigo FROM v2.Sistemas WHERE sistema_id = @sistema_id);
    IF @sistema_cod IS NULL
        THROW 50404, N'El sistema no existe.', 1;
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
        SELECT @formato_id = formato_id FROM v2.ProduccionFormatos WHERE ancho_cm = @ancho AND largo_cm = @largo;
        IF @formato_id IS NULL
        BEGIN
            INSERT INTO v2.ProduccionFormatos (ancho_cm, largo_cm, codigo, area_m2)
            VALUES (@ancho, @largo, CONVERT(NVARCHAR(12), CONVERT(VARCHAR(5), @ancho) + NCHAR(215) + CONVERT(VARCHAR(5), @largo)),
                    CONVERT(DECIMAL(9, 4), (@ancho * @largo) / 10000.0));
            SET @formato_id = SCOPE_IDENTITY();
        END
    END
    IF @formato_id IS NULL OR NOT EXISTS (SELECT 1 FROM v2.ProduccionFormatos WHERE formato_id = @formato_id)
        THROW 50404, N'El formato no existe.', 1;

    SET @vigente_desde = ISNULL(@vigente_desde, CAST(ISNULL(@instante, SYSUTCDATETIME()) AS DATE));

    DECLARE @cap_id INT, @actual DECIMAL(7, 2), @actual_desde DATE;
    SELECT @cap_id = cap_id, @actual = piezas_min, @actual_desde = vigente_desde
    FROM v2.CapacidadFormato WITH (UPDLOCK, HOLDLOCK)
    WHERE sistema_id = @sistema_id AND formato_id = @formato_id AND vigente_hasta IS NULL;

    DECLARE @cambio BIT = 1;
    IF @cap_id IS NOT NULL AND @actual = @piezas_min
        SET @cambio = 0;
    ELSE
    BEGIN
        IF @cap_id IS NOT NULL AND @vigente_desde <= @actual_desde
            THROW 50409, N'Ya hay una capacidad vigente desde esa fecha o una posterior para este sistema y formato.', 1;
        IF EXISTS (SELECT 1 FROM v2.CapacidadFormato WHERE sistema_id = @sistema_id AND formato_id = @formato_id AND vigente_hasta >= @vigente_desde)
            THROW 50409, N'La nueva vigencia se solapa con una capacidad anterior cerrada.', 1;

        IF @cap_id IS NOT NULL
            UPDATE v2.CapacidadFormato SET vigente_hasta = DATEADD(DAY, -1, @vigente_desde) WHERE cap_id = @cap_id;

        INSERT INTO v2.CapacidadFormato (sistema_id, formato_id, piezas_min, vigente_desde)
        VALUES (@sistema_id, @formato_id, @piezas_min, @vigente_desde);
        SET @cap_id = SCOPE_IDENTITY();

        DECLARE @antes NVARCHAR(MAX) = (SELECT @actual AS piezas_min, @actual_desde AS vigente_desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @despues NVARCHAR(MAX) = (SELECT @piezas_min AS piezas_min, @vigente_desde AS vigente_desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        DECLARE @fmt_cod NVARCHAR(12) = (SELECT codigo FROM v2.ProduccionFormatos WHERE formato_id = @formato_id);
        SET @motivo = ISNULL(@motivo, CONCAT(@sistema_cod, N' ', @fmt_cod, N': ', ISNULL(CAST(@actual AS NVARCHAR(20)), N'sin capacidad'), N' -> ', @piezas_min, N' piezas/min'));
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PROD_CAPACIDAD_GUARDAR', 'CapacidadFormato', @id_texto,
                                      @antes, @despues, @motivo, @ip_origen;
    END

    COMMIT TRANSACTION;

    SELECT c.cap_id, c.sistema_id, @sistema_cod AS sistema_codigo, c.formato_id, f.codigo AS formato, c.piezas_min,
           c.vigente_desde, c.vigente_hasta, @cambio AS cambio
    FROM v2.CapacidadFormato c
    JOIN v2.ProduccionFormatos f ON f.formato_id = c.formato_id
    WHERE c.cap_id = @cap_id;
END
GO

SET NOEXEC OFF;
GO
