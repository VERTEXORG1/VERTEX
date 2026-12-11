SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_lote_siguiente_elegir.sql  (F07 / S3, V030, decisiones 103 y 104)
-- Cierre encadenado: despues de cerrar el lote A con su hora real (sp_vx_produccion_lote_cerrar con @fin_real), elige el lote B
-- que arranca en ESE mismo instante en la misma linea (nunca hay tramo sin lote). Modos:
--   SIGUE      B = el siguiente lote PROGRAMADO del programa en la linea (orden de inicio_prog; solo origen PROGRAMA)
--   ADELANTAR  B = @lote_id, un lote PROGRAMADO de la misma linea (queda adelantado = 1 si otro lote programado iba antes)
--   NUEVO      B = lote nuevo FUERA_PROGRAMA con @producto_id y @formato_id (y @m2_programados opcional; sin valor, 1 m2 de marcador).
--              Nace con inicio_prog = fin real de A (sin segundos) y la duracion estimada de A; no tiene programa (programa_id NULL).
-- Con B: estado EN_PROCESO, inicio_real = A.fin_real, y se abre su tramo 1 (inicio_real = A.fin_real, inicio_fuente CIERRE).
-- Fechas vigentes (inicio_prog y fin_prog nunca cambian): B (salvo NUEVO) toma inicio_vigente = fin real de A (sin segundos) y
-- fin_vigente = inicio + duracion estimada (fin_prog - inicio_prog). Los demas lotes PROGRAMADO de la linea se desplazan en
-- cadena (en orden de inicio_prog): cada uno arranca al fin del anterior mas el hueco que traia en el plan (nunca negativo) y
-- conserva su duracion. Cada fecha que cambia queda en ProduccionLoteFechas (origen SISTEMA; MINADO si @origen = 'MINADO'),
-- y el INICIO_REAL de B con @origen (PERSONA o MINADO) y quien eligio.
-- @origen: 'PERSONA' (por defecto) o 'MINADO' (guion de minado; las filas de fechas llevan el instante simulado @instante).
-- Reglas: modo invalido o faltan datos del modo 50400; lote, producto o formato inexistente 50404; A sin fin_real o no TERMINADO
-- 50409; A ya tiene siguiente 50409; hay un lote EN_PROCESO en la linea 50409; B de otra linea u otro estado 50409; sin
-- siguiente en el programa 50409. Solo ADMINISTRADOR o DIRECTOR_PRODUCCION (50403). Audita PROD_LOTE_SIGUIENTE.
-- Devuelve: 1) B (lote_id, codigo, estado, modo, inicio_real, inicio_vigente, fin_vigente, adelantado, origen_lote, tramo_id);
--           2) los lotes reprogramados en cadena (lote_id, codigo, inicio_vigente, fin_vigente).
-- Requiere V026 y V030 y sp_vx_actor_produccion_verificar. Re-ejecutable.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_lote_siguiente_elegir
    @actor_id         UNIQUEIDENTIFIER,
    @lote_cerrado_id  INT,
    @modo             VARCHAR(10),
    @lote_id          INT = NULL,
    @producto_id      INT = NULL,
    @formato_id       INT = NULL,
    @motivo           NVARCHAR(300) = NULL,
    @instante         DATETIME2(3) = NULL,
    @ip_origen        VARCHAR(45) = NULL,
    @origen           VARCHAR(7) = 'PERSONA',
    @m2_programados   DECIMAL(12, 2) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @modo = UPPER(LTRIM(RTRIM(@modo)));
    SET @origen = UPPER(LTRIM(RTRIM(ISNULL(@origen, 'PERSONA'))));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @id_texto NVARCHAR(100) = CAST(@lote_cerrado_id AS NVARCHAR(100)), @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_produccion_verificar @actor_id, 'PROD_LOTE_SIGUIENTE', 'ProduccionLotes', @id_texto, @ip_origen,
                                              @username OUTPUT, @contexto OUTPUT;

    IF @modo IS NULL OR @modo NOT IN ('SIGUE', 'ADELANTAR', 'NUEVO')
        THROW 50400, N'Modo no valido: sigue (el del programa), adelantar (uno del mes) o nuevo (fuera de programa).', 1;
    IF @origen NOT IN ('PERSONA', 'MINADO')
        THROW 50400, N'Origen no valido: PERSONA o MINADO.', 1;
    IF @modo = 'ADELANTAR' AND @lote_id IS NULL
        THROW 50400, N'Para adelantar indica el lote del mes que arranca.', 1;
    IF @modo = 'NUEVO' AND (@producto_id IS NULL OR @formato_id IS NULL)
        THROW 50400, N'Para un lote nuevo indica el producto y el formato.', 1;
    IF @m2_programados IS NOT NULL AND @m2_programados <= 0
        THROW 50400, N'Los m2 programados deben ser mayores que cero.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    DECLARE @orig_fecha VARCHAR(7) = CASE WHEN @origen = 'MINADO' THEN 'MINADO' ELSE 'SISTEMA' END;
    DECLARE @quien_fecha UNIQUEIDENTIFIER = CASE WHEN @origen = 'MINADO' THEN @actor_id END;

    BEGIN TRANSACTION;

    -- Lote cerrado A
    DECLARE @a_estado VARCHAR(12), @a_codigo VARCHAR(20), @a_fin_real DATETIME2(3), @linea_id UNIQUEIDENTIFIER, @linea TINYINT,
            @a_ini_prog DATETIME2(0), @a_fin_prog DATETIME2(0);
    SELECT @a_estado = l.estado, @a_codigo = l.codigo, @a_fin_real = l.fin_real, @linea_id = l.linea_id, @linea = l.linea,
           @a_ini_prog = l.inicio_prog, @a_fin_prog = l.fin_prog
    FROM dbo.ProduccionLotes l WITH (UPDLOCK, HOLDLOCK) WHERE l.lote_id = @lote_cerrado_id;
    IF @a_estado IS NULL
        THROW 50404, N'El lote cerrado no existe.', 1;
    IF @a_estado <> 'TERMINADO' OR @a_fin_real IS NULL
        THROW 50409, N'El lote cerrado no tiene hora real de fin: cierralo con su hora real antes de elegir el siguiente.', 1;
    IF EXISTS (SELECT 1 FROM dbo.ProduccionLotes WITH (UPDLOCK, HOLDLOCK) WHERE linea_id = @linea_id AND lote_id <> @lote_cerrado_id AND inicio_real = @a_fin_real)
        THROW 50409, N'Este cierre ya tiene su lote siguiente.', 1;
    IF EXISTS (SELECT 1 FROM dbo.ProduccionLotes WITH (UPDLOCK, HOLDLOCK) WHERE linea_id = @linea_id AND estado = 'EN_PROCESO')
        THROW 50409, N'Hay un lote EN PROCESO en la linea: no se puede arrancar otro.', 1;

    -- Instante de arranque de B sin segundos fraccionarios (las fechas vigentes son DATETIME2(0))
    DECLARE @inicio_b DATETIME2(0) = CAST(DATEADD(MILLISECOND, -DATEPART(MILLISECOND, @a_fin_real), @a_fin_real) AS DATETIME2(0));

    -- Lote B
    DECLARE @b_id INT, @b_ini_prog DATETIME2(0), @b_fin_prog DATETIME2(0), @b_ini_ef DATETIME2(0), @b_fin_ef DATETIME2(0),
            @b_codigo VARCHAR(20), @b_formato INT, @b_estado VARCHAR(12), @b_linea_id UNIQUEIDENTIFIER;
    IF @modo = 'SIGUE'
    BEGIN
        SELECT TOP (1) @b_id = l.lote_id
        FROM dbo.ProduccionLotes l WITH (UPDLOCK, HOLDLOCK)
        WHERE l.linea_id = @linea_id AND l.estado = 'PROGRAMADO' AND l.origen_lote = 'PROGRAMA'
        ORDER BY l.inicio_prog, l.lote_id;
        IF @b_id IS NULL
            THROW 50409, N'No hay un lote siguiente en el programa de la linea: elige adelantar uno del mes o crear uno nuevo.', 1;
    END
    ELSE IF @modo = 'ADELANTAR'
    BEGIN
        SELECT @b_id = l.lote_id, @b_estado = l.estado, @b_linea_id = l.linea_id
        FROM dbo.ProduccionLotes l WITH (UPDLOCK, HOLDLOCK) WHERE l.lote_id = @lote_id;
        IF @b_id IS NULL
            THROW 50404, N'El lote que se quiere adelantar no existe.', 1;
        IF @b_linea_id <> @linea_id OR @b_estado <> 'PROGRAMADO'
            THROW 50409, N'El lote que se adelanta debe estar PROGRAMADO y ser de la misma linea.', 1;
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.ProduccionProductos WHERE producto_id = @producto_id)
            THROW 50404, N'El producto no existe.', 1;
        IF EXISTS (SELECT 1 FROM dbo.ProduccionProductos WHERE producto_id = @producto_id AND activo = 0)
            THROW 50404, N'Producto desactivado: activalo en Tablas.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.ProduccionFormatos WHERE formato_id = @formato_id)
            THROW 50404, N'El formato no existe.', 1;

        DECLARE @pref VARCHAR(20) = CONCAT('L', @linea, '-', RIGHT(CAST(YEAR(@inicio_b) AS VARCHAR(4)), 2), RIGHT('0' + CAST(MONTH(@inicio_b) AS VARCHAR(2)), 2), '-');
        DECLARE @nn INT = ISNULL((SELECT MAX(TRY_CAST(SUBSTRING(l.codigo, LEN(@pref) + 1, 10) AS INT)) FROM dbo.ProduccionLotes l
                                  WHERE l.linea_id = @linea_id AND l.codigo LIKE @pref + '%'), 0) + 1;
        DECLARE @num TABLE (numero INT);
        UPDATE dbo.ProduccionLoteConsecutivo SET ultimo = ultimo + 1 OUTPUT inserted.ultimo INTO @num (numero) WHERE id = 1;
        DECLARE @numero INT = (SELECT numero FROM @num);
        DECLARE @fin_nuevo DATETIME2(0) = DATEADD(SECOND, DATEDIFF(SECOND, @a_ini_prog, @a_fin_prog), @inicio_b);
        INSERT INTO dbo.ProduccionLotes (numero, codigo, producto_id, formato_id, linea, linea_id, inicio_prog, fin_prog, m2_programados,
                                         estado, carga_id, creado_por, creado_en, origen_lote)
        VALUES (@numero, CONCAT(@pref, CASE WHEN @nn < 10 THEN '0' ELSE '' END, @nn), @producto_id, @formato_id, @linea, @linea_id,
                @inicio_b, @fin_nuevo, ISNULL(@m2_programados, 1), 'PROGRAMADO', NEWID(), @actor_id, @ahora, 'FUERA_PROGRAMA');
        SET @b_id = SCOPE_IDENTITY();
    END

    SELECT @b_codigo = l.codigo, @b_formato = l.formato_id, @b_ini_prog = l.inicio_prog, @b_fin_prog = l.fin_prog,
           @b_ini_ef = COALESCE(l.inicio_vigente, l.inicio_prog), @b_fin_ef = COALESCE(l.fin_vigente, l.fin_prog)
    FROM dbo.ProduccionLotes l WHERE l.lote_id = @b_id;

    -- Nuevas fechas vigentes de B (el lote nuevo ya nace con las suyas)
    DECLARE @b_ini_nuevo DATETIME2(0) = CASE WHEN @modo = 'NUEVO' THEN @b_ini_ef ELSE @inicio_b END;
    DECLARE @b_fin_nuevo DATETIME2(0) = CASE WHEN @modo = 'NUEVO' THEN @b_fin_ef
                                             ELSE DATEADD(SECOND, DATEDIFF(SECOND, @b_ini_prog, @b_fin_prog), @inicio_b) END;
    DECLARE @adelantado BIT = CASE WHEN @modo <> 'NUEVO' AND EXISTS (SELECT 1 FROM dbo.ProduccionLotes
                                                                    WHERE linea_id = @linea_id AND estado = 'PROGRAMADO' AND lote_id <> @b_id
                                                                      AND inicio_prog < @b_ini_prog) THEN 1 ELSE 0 END;

    -- Arranca B: EN_PROCESO con inicio_real = fin real de A, y su tramo 1 abierto en ese mismo instante
    UPDATE dbo.ProduccionLotes
    SET estado = 'EN_PROCESO', inicio_real = @a_fin_real, adelantado = @adelantado,
        inicio_vigente = CASE WHEN @modo = 'NUEVO' THEN inicio_vigente ELSE @b_ini_nuevo END,
        fin_vigente    = CASE WHEN @modo = 'NUEVO' THEN fin_vigente ELSE @b_fin_nuevo END
    WHERE lote_id = @b_id;

    DECLARE @tramo_id INT, @nota_tramo NVARCHAR(500) = CONCAT(N'Arranque encadenado tras el cierre de ', @a_codigo);
    INSERT INTO dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente)
    SELECT @b_id, ISNULL((SELECT MAX(numero) FROM dbo.ProduccionTramos WHERE lote_id = @b_id), 0) + 1, @linea, f.formato_id, f.area_m2,
           @ahora, @actor_id, @nota_tramo, @a_fin_real, 'CIERRE'
    FROM dbo.ProduccionFormatos f WHERE f.formato_id = @b_formato;
    SET @tramo_id = SCOPE_IDENTITY();

    -- Bitacora de fechas: inicio real de B y sus fechas vigentes
    DECLARE @motivo_f NVARCHAR(300) = LEFT(CONCAT(@a_codigo, N' cerro con hora real; arranca ', @b_codigo, N' (', LOWER(@modo), N')', ISNULL(N': ' + @motivo, N'')), 300);
    INSERT INTO dbo.ProduccionLoteFechas (lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
    VALUES (@b_id, 'INICIO_REAL', NULL, @a_fin_real, @origen, NULL, @actor_id, @motivo_f, @ahora);

    DECLARE @rep TABLE (ord INT IDENTITY(1, 1), lote_id INT, codigo VARCHAR(20));
    IF @modo <> 'NUEVO'
    BEGIN
        IF @b_ini_nuevo <> @b_ini_ef
            INSERT INTO dbo.ProduccionLoteFechas (lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
            VALUES (@b_id, 'INICIO_VIGENTE', @b_ini_ef, @b_ini_nuevo, @orig_fecha, NULL, @quien_fecha, @motivo_f, @ahora);
        IF @b_fin_nuevo <> @b_fin_ef
            INSERT INTO dbo.ProduccionLoteFechas (lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
            VALUES (@b_id, 'FIN_VIGENTE', @b_fin_ef, @b_fin_nuevo, @orig_fecha, NULL, @quien_fecha, @motivo_f, @ahora);
    END

    -- Desplazamiento encadenado de los demas lotes PROGRAMADO de la linea
    DECLARE @cola TABLE (ord INT IDENTITY(1, 1), lote_id INT, codigo VARCHAR(20), ini_prog DATETIME2(0), fin_prog DATETIME2(0),
                         ini_ef DATETIME2(0), fin_ef DATETIME2(0));
    INSERT INTO @cola (lote_id, codigo, ini_prog, fin_prog, ini_ef, fin_ef)
    SELECT l.lote_id, l.codigo, l.inicio_prog, l.fin_prog, COALESCE(l.inicio_vigente, l.inicio_prog), COALESCE(l.fin_vigente, l.fin_prog)
    FROM dbo.ProduccionLotes l WITH (UPDLOCK, HOLDLOCK)
    WHERE l.linea_id = @linea_id AND l.estado = 'PROGRAMADO' AND l.lote_id <> @b_id
    ORDER BY l.inicio_prog, l.lote_id;

    DECLARE @i INT = 1, @n INT = (SELECT COUNT(*) FROM @cola), @cursor DATETIME2(0) = @b_fin_nuevo, @prev_fin_prog DATETIME2(0) = @b_fin_prog;
    DECLARE @lid INT, @cod VARCHAR(20), @ip DATETIME2(0), @fp DATETIME2(0), @ie DATETIME2(0), @fe DATETIME2(0), @ni DATETIME2(0), @nf DATETIME2(0);
    WHILE @i <= @n
    BEGIN
        SELECT @lid = lote_id, @cod = codigo, @ip = ini_prog, @fp = fin_prog, @ie = ini_ef, @fe = fin_ef FROM @cola WHERE ord = @i;
        SET @ni = DATEADD(SECOND, CASE WHEN @ip > @prev_fin_prog THEN DATEDIFF(SECOND, @prev_fin_prog, @ip) ELSE 0 END, @cursor);
        SET @nf = DATEADD(SECOND, DATEDIFF(SECOND, @ip, @fp), @ni);
        IF @ni <> @ie OR @nf <> @fe
        BEGIN
            UPDATE dbo.ProduccionLotes SET inicio_vigente = @ni, fin_vigente = @nf WHERE lote_id = @lid;
            IF @ni <> @ie
                INSERT INTO dbo.ProduccionLoteFechas (lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
                VALUES (@lid, 'INICIO_VIGENTE', @ie, @ni, @orig_fecha, NULL, @quien_fecha, @motivo_f, @ahora);
            IF @nf <> @fe
                INSERT INTO dbo.ProduccionLoteFechas (lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
                VALUES (@lid, 'FIN_VIGENTE', @fe, @nf, @orig_fecha, NULL, @quien_fecha, @motivo_f, @ahora);
            INSERT INTO @rep (lote_id, codigo) VALUES (@lid, @cod);
        END
        SET @cursor = @nf;
        SET @prev_fin_prog = @fp;
        SET @i += 1;
    END

    DECLARE @antes NVARCHAR(MAX) = (SELECT @a_codigo AS lote_cerrado, @a_fin_real AS fin_real FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @b_codigo AS lote_siguiente, @modo AS modo, @a_fin_real AS inicio_real, @tramo_id AS tramo_id,
                                             (SELECT COUNT(*) FROM @rep) AS reprogramados FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PROD_LOTE_SIGUIENTE', 'ProduccionLotes', @b_codigo,
                                  @antes, @despues, @motivo_f, @ip_origen;

    COMMIT TRANSACTION;

    SELECT l.lote_id, l.codigo, l.estado, @modo AS modo, l.inicio_real, l.inicio_vigente, l.fin_vigente, l.adelantado, l.origen_lote, @tramo_id AS tramo_id
    FROM dbo.ProduccionLotes l WHERE l.lote_id = @b_id;

    SELECT r.lote_id, r.codigo, l.inicio_vigente, l.fin_vigente
    FROM @rep r JOIN dbo.ProduccionLotes l ON l.lote_id = r.lote_id ORDER BY r.ord;
END
GO
