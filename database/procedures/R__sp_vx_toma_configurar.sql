SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_toma_configurar.sql
-- Agrega o quita una toma de una caja (V012). Solo administrador (50403).
-- [S2] V017: sin tope de tomas por caja (CK_Tomas_numero solo pide numero > 0); las tomas iniciales las crea
-- sp_vx_caja_guardar. Sin @numero, AGREGAR usa la primera libre (la menor inactiva o inexistente, 255 como limite del TINYINT).
--   - @accion: 'AGREGAR' o 'QUITAR' (50400 si no). @motivo obligatorio (50400).
--   - AGREGAR: con @numero reactiva esa toma o la crea; sin @numero usa la primera
--     libre (inactiva o inexistente). Si ya esta activa: cambio = 0. Sin lugar: 50400.
--   - QUITAR: @numero obligatorio. La toma pasa a activa = 0 (no se borra). Si tiene
--     un inversor vigente falla con 50409 'TOMA_CON_INVERSOR'. Si ya esta quitada: cambio = 0.
--   - Caja inexistente o toma inexistente al quitar: 50404.
-- Audita TOMA_AGREGAR / TOMA_QUITAR con antes/despues.
-- [S3] V029: @guardamotor NVARCHAR(100) = NULL (al final; NULL = no cambia). Con AGREGAR y @numero fija el guardamotor de la toma
--   (nueva, reactivada o ya activa: si cambia el texto, cambio = 1 y audita TOMA_GUARDAMOTOR).
-- Devuelve: caja, numero, activa, cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_toma_configurar
    @actor_id    UNIQUEIDENTIFIER,
    @caja_codigo VARCHAR(8),
    @accion      VARCHAR(10),
    @numero      TINYINT = NULL,
    @motivo      NVARCHAR(300),
    @ip_origen   VARCHAR(45) = NULL,
    @guardamotor NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @caja_codigo = UPPER(LTRIM(RTRIM(@caja_codigo)));
    SET @accion      = UPPER(LTRIM(RTRIM(@accion)));
    SET @motivo      = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    DECLARE @accion_aud VARCHAR(80) = CASE @accion WHEN 'AGREGAR' THEN 'TOMA_AGREGAR' WHEN 'QUITAR' THEN 'TOMA_QUITAR' ELSE 'TOMA_CONFIGURAR' END;
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, @accion_aud, 'Tomas', @caja_codigo, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;
    IF @accion NOT IN ('AGREGAR', 'QUITAR')
        THROW 50400, N'La accion debe ser AGREGAR o QUITAR.', 1;
    IF @numero IS NOT NULL AND @numero < 1
        THROW 50400, N'El numero de toma debe ser mayor que 0.', 1;
    IF @accion = 'QUITAR' AND @numero IS NULL
        THROW 50400, N'Indique el numero de la toma que se quita.', 1;

    BEGIN TRANSACTION;

    DECLARE @caja_id UNIQUEIDENTIFIER;
    SELECT @caja_id = caja_id FROM dbo.CajasInversores WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @caja_codigo;
    IF @caja_id IS NULL
        THROW 50404, N'La caja no existe.', 1;

    DECLARE @toma_id UNIQUEIDENTIFIER, @activa BIT;
    DECLARE @entidad_id NVARCHAR(100);
    DECLARE @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);

    IF @accion = 'AGREGAR'
    BEGIN
        IF @numero IS NULL
        BEGIN
            SELECT TOP 1 @numero = n.n
            FROM (SELECT TOP (255) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS INT) AS n FROM sys.all_objects) n
            LEFT JOIN dbo.Tomas t ON t.caja_id = @caja_id AND t.numero = n.n
            WHERE t.toma_id IS NULL OR t.activa = 0
            ORDER BY n.n;
            IF @numero IS NULL
                THROW 50400, N'La caja ya tiene el maximo de tomas posible (255).', 1;
        END

        SELECT @toma_id = toma_id, @activa = activa FROM dbo.Tomas WHERE caja_id = @caja_id AND numero = @numero;
        IF @activa = 1
        BEGIN
            IF @guardamotor IS NOT NULL AND ISNULL((SELECT guardamotor FROM dbo.Tomas WHERE toma_id = @toma_id), N'') <> @guardamotor
            BEGIN
                SET @antes = (SELECT @caja_codigo AS caja, @numero AS numero, guardamotor FROM dbo.Tomas WHERE toma_id = @toma_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
                UPDATE dbo.Tomas SET guardamotor = @guardamotor WHERE toma_id = @toma_id;
                SET @despues = (SELECT @caja_codigo AS caja, @numero AS numero, @guardamotor AS guardamotor FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
                SET @entidad_id = @caja_codigo + N'/T' + CAST(@numero AS NVARCHAR(2));
                EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'TOMA_GUARDAMOTOR', 'Tomas', @entidad_id, @antes, @despues, @motivo, @ip_origen;
                COMMIT TRANSACTION;
                SELECT @caja_codigo AS caja, @numero AS numero, CAST(1 AS BIT) AS activa, CAST(1 AS BIT) AS cambio;
                RETURN;
            END
            COMMIT TRANSACTION;
            SELECT @caja_codigo AS caja, @numero AS numero, CAST(1 AS BIT) AS activa, CAST(0 AS BIT) AS cambio;
            RETURN;
        END

        IF @toma_id IS NULL
        BEGIN
            INSERT INTO dbo.Tomas (caja_id, numero) VALUES (@caja_id, @numero);
            SELECT @toma_id = toma_id FROM dbo.Tomas WHERE caja_id = @caja_id AND numero = @numero;
            INSERT INTO dbo.TomaPresencia (toma_id) VALUES (@toma_id);
        END
        ELSE
            UPDATE dbo.Tomas SET activa = 1 WHERE toma_id = @toma_id;

        IF @guardamotor IS NOT NULL UPDATE dbo.Tomas SET guardamotor = @guardamotor WHERE toma_id = @toma_id;
        SET @antes = (SELECT @caja_codigo AS caja, @numero AS numero, CAST(0 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        SET @despues = (SELECT @caja_codigo AS caja, @numero AS numero, CAST(1 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END
    ELSE
    BEGIN
        SELECT @toma_id = toma_id, @activa = activa FROM dbo.Tomas WHERE caja_id = @caja_id AND numero = @numero;
        IF @toma_id IS NULL
            THROW 50404, N'La toma no existe.', 1;
        IF @activa = 0
        BEGIN
            COMMIT TRANSACTION;
            SELECT @caja_codigo AS caja, @numero AS numero, CAST(0 AS BIT) AS activa, CAST(0 AS BIT) AS cambio;
            RETURN;
        END

        DECLARE @serie VARCHAR(50);
        SELECT @serie = i.serie
        FROM dbo.TomaInversorHistorial h WITH (UPDLOCK, HOLDLOCK)
        JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id
        WHERE h.toma_id = @toma_id AND h.hasta IS NULL;
        IF @serie IS NOT NULL
        BEGIN
            DECLARE @msg NVARCHAR(400) = N'TOMA_CON_INVERSOR: la toma ' + CAST(@numero AS NVARCHAR(2)) + N' de ' + @caja_codigo
                + N' tiene el inversor ' + @serie + N'. Retire el inversor antes de quitarla.';
            THROW 50409, @msg, 1;
        END

        UPDATE dbo.Tomas SET activa = 0 WHERE toma_id = @toma_id;
        SET @antes = (SELECT @caja_codigo AS caja, @numero AS numero, CAST(1 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        SET @despues = (SELECT @caja_codigo AS caja, @numero AS numero, CAST(0 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END

    SET @entidad_id = @caja_codigo + N'/T' + CAST(@numero AS NVARCHAR(2));
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, @accion_aud, 'Tomas', @entidad_id,
                                  @antes, @despues, @motivo, @ip_origen;
    UPDATE dbo.CajasInversores SET actualizada_en = SYSUTCDATETIME() WHERE caja_id = @caja_id;

    COMMIT TRANSACTION;

    SELECT @caja_codigo AS caja, @numero AS numero,
           CAST(CASE WHEN @accion = 'AGREGAR' THEN 1 ELSE 0 END AS BIT) AS activa, CAST(1 AS BIT) AS cambio;
END
GO
