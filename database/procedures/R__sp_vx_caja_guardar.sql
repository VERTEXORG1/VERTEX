SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_caja_guardar.sql  (F07 · S2 · V017)
-- Alta o edicion de una caja de inversores (sin tope de posiciones ni de tomas). Solo administrador (50403).
-- Clave: (@planta_codigo, @linea_codigo, @posicion). El codigo de la caja (L<n>-C<pp>) lo calcula la tabla.
--   - Al crear: @tomas = cuantas tomas nacen (NULL = parametro TOMAS_POR_CAJA via fn_vx_parametro, ambito LINEA; si no
--     existe, 0 y se agregan despues con sp_vx_toma_configurar). En una caja existente, @tomas mayor que las que tiene
--     agrega o reactiva las que faltan (nunca quita).
--   - @tramo_codigo liga la caja a un tramo de la misma linea ('' la desliga). @activa = 1 la enciende (activada_en),
--     = 0 la apaga (50409 CAJA_CON_NODO si tiene un nodo vigente).
--   - NULL conserva el valor actual. @motivo obligatorio (50400). Nada cambia: cambio = 0 y no audita.
-- Audita CAJA_GUARDAR. Devuelve: caja, linea, posicion, activa, tomas_activas, tramo, creado (0/1), cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_caja_guardar
    @actor_id         UNIQUEIDENTIFIER,
    @linea_codigo     VARCHAR(30),
    @posicion         TINYINT,
    @planta_codigo    VARCHAR(20)   = NULL,
    @tomas            TINYINT       = NULL,
    @ubicacion        NVARCHAR(200) = NULL,
    @observaciones    NVARCHAR(500) = NULL,
    @guardamotor_riel NVARCHAR(40)  = NULL,
    @tramo_codigo     VARCHAR(20)   = NULL,
    @activa           BIT           = NULL,
    @motivo           NVARCHAR(300),
    @ip_origen        VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @clave NVARCHAR(100) = CONCAT(@linea_codigo, N'/P', @posicion);

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'CAJA_GUARDAR', 'CajasInversores', @clave, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @posicion IS NULL OR @posicion NOT BETWEEN 1 AND 99 THROW 50400, N'La posicion de la caja debe estar entre 1 y 99 (el codigo L<n>-C<pp> usa dos cifras).', 1;   -- [S2] limite del codigo calculado de V012
    DECLARE @planta_id UNIQUEIDENTIFIER = dbo.fn_vx_planta_id(@planta_codigo);
    IF @planta_id IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;
    DECLARE @linea_id UNIQUEIDENTIFIER = dbo.fn_vx_linea_id(@planta_id, @linea_codigo);
    IF @linea_id IS NULL THROW 50404, N'La linea no existe.', 1;
    DECLARE @numero_linea TINYINT = (SELECT numero FROM dbo.Lineas WHERE linea_id = @linea_id);

    DECLARE @tramo_id INT = NULL, @desligar_tramo BIT = 0;
    IF @tramo_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@tramo_codigo)) = '' SET @desligar_tramo = 1;
        ELSE
        BEGIN
            SELECT @tramo_id = tramo_id FROM dbo.TramosLinea WHERE linea_id = @linea_id AND codigo = UPPER(LTRIM(RTRIM(@tramo_codigo)));
            IF @tramo_id IS NULL THROW 50404, N'El tramo no existe en esa linea.', 1;
        END
    END

    BEGIN TRANSACTION;

    DECLARE @caja_id UNIQUEIDENTIFIER, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @caja_id = caja_id FROM dbo.CajasInversores WITH (UPDLOCK, HOLDLOCK) WHERE linea_id = @linea_id AND posicion = @posicion;

    IF @tomas IS NULL AND @caja_id IS NULL
        SET @tomas = TRY_CAST(dbo.fn_vx_parametro('TOMAS_POR_CAJA', 'LINEA', CAST(@linea_id AS VARCHAR(40)), NULL) AS TINYINT);

    IF @caja_id IS NULL
    BEGIN
        SET @creado = 1;
        DECLARE @nueva TABLE (caja_id UNIQUEIDENTIFIER);
        INSERT INTO dbo.CajasInversores (linea, posicion, linea_id) OUTPUT inserted.caja_id INTO @nueva VALUES (@numero_linea, @posicion, @linea_id);
        SELECT @caja_id = caja_id FROM @nueva;
    END
    ELSE
        SET @antes = (SELECT activa, ubicacion, observaciones, guardamotor_riel, tramo_id,
                             (SELECT COUNT(*) FROM dbo.Tomas t WHERE t.caja_id = c.caja_id AND t.activa = 1) AS tomas
                      FROM dbo.CajasInversores c WHERE caja_id = @caja_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    IF @activa = 0 AND EXISTS (SELECT 1 FROM dbo.AsignacionNodoCaja WHERE caja_id = @caja_id AND hasta IS NULL)
        THROW 50409, N'CAJA_CON_NODO: retire el nodo antes de apagar la caja.', 1;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    UPDATE dbo.CajasInversores
    SET ubicacion = ISNULL(@ubicacion, ubicacion), observaciones = ISNULL(@observaciones, observaciones),
        guardamotor_riel = ISNULL(@guardamotor_riel, guardamotor_riel),
        tramo_id = CASE WHEN @desligar_tramo = 1 THEN NULL ELSE ISNULL(@tramo_id, tramo_id) END,
        activada_en = CASE WHEN @activa = 1 AND activa = 0 THEN @ahora ELSE activada_en END,
        activa = ISNULL(@activa, activa)
    WHERE caja_id = @caja_id;

    -- Tomas: las que faltan hasta @tomas (numeradas 1..@tomas)
    IF @tomas IS NOT NULL AND @tomas > 0
    BEGIN
        UPDATE dbo.Tomas SET activa = 1 WHERE caja_id = @caja_id AND numero <= @tomas AND activa = 0;
        DECLARE @n INT = 1;
        WHILE @n <= @tomas
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.Tomas WHERE caja_id = @caja_id AND numero = @n)
            BEGIN
                INSERT INTO dbo.Tomas (caja_id, numero) VALUES (@caja_id, @n);
                INSERT INTO dbo.TomaPresencia (toma_id) SELECT toma_id FROM dbo.Tomas WHERE caja_id = @caja_id AND numero = @n;
            END
            SET @n += 1;
        END
    END

    SET @despues = (SELECT activa, ubicacion, observaciones, guardamotor_riel, tramo_id,
                           (SELECT COUNT(*) FROM dbo.Tomas t WHERE t.caja_id = c.caja_id AND t.activa = 1) AS tomas
                    FROM dbo.CajasInversores c WHERE caja_id = @caja_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
    BEGIN
        UPDATE dbo.CajasInversores SET actualizada_en = @ahora WHERE caja_id = @caja_id;
        DECLARE @cod VARCHAR(8) = (SELECT codigo FROM dbo.CajasInversores WHERE caja_id = @caja_id);
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'CAJA_GUARDAR', 'CajasInversores', @cod,
                                      @antes, @despues, @motivo, @ip_origen;
    END

    COMMIT TRANSACTION;

    SELECT c.codigo AS caja, c.linea, c.posicion, c.activa,
           (SELECT COUNT(*) FROM dbo.Tomas t WHERE t.caja_id = c.caja_id AND t.activa = 1) AS tomas_activas,
           tr.codigo AS tramo, @creado AS creado, @cambio AS cambio
    FROM dbo.CajasInversores c LEFT JOIN dbo.TramosLinea tr ON tr.tramo_id = c.tramo_id
    WHERE c.caja_id = @caja_id;
END
GO
