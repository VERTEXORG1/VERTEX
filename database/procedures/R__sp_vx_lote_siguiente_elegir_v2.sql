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
-- R__sp_vx_lote_siguiente_elegir_v2.sql  (F07, esquema v2; version de R__sp_vx_lote_siguiente_elegir.sql, dec. 103 y 104)
-- ESCRITA, SIN APLICAR. Cierre encadenado: tras cerrar el lote A con hora real, elige el lote B (SIGUE | ADELANTAR | NUEVO) que arranca en ese mismo
-- instante en el mismo sistema, abre su corrida 1 y desplaza en cadena los demas lotes PROGRAMADO. Misma logica, errores (50400/50403/50404/50409) y 2 conjuntos de salida.
-- SIN CAMBIO DE PARAMETROS (lote_id/producto_id/formato_id ya eran INT; @actor_id sigue guid de v2.Usuarios). Cambios internos (guid -> numero, V058):
--   linea_id guid + linea tinyint -> sistema_id SMALLINT (prefijo del codigo del lote nuevo: L<Sistemas.numero>-AAMM-NN).
--   ProduccionLoteConsecutivo (tabla, UPDATE ultimo+1) -> SEQUENCE v2.ProduccionLoteConsecutivo (NEXT VALUE FOR; un ROLLBACK deja un hueco en la numeracion).
--   ProduccionTramos -> v2.CorridasLote (linea -> sistema_id). ProduccionLoteFechas -> v2.HistorialPlanes con tipo = 'LOTE'.
--   carga_id (guid, ya no existe) se omite. Roles: dbo.sp_vx_actor_verificar_v2 (ADMINISTRADOR, DIRECTOR_PRODUCCION). Auditoria: dbo.sp_vx_auditar_v2 (PROD_LOTE_SIGUIENTE).
-- Requiere R__sp_vx_actor_auditar_v2.sql y V058. REVERSA: DROP PROCEDURE dbo.sp_vx_lote_siguiente_elegir_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_lote_siguiente_elegir_v2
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

    DECLARE @id_texto NVARCHAR(400) = CAST(@lote_cerrado_id AS NVARCHAR(100)), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR,DIRECTOR_PRODUCCION', 'PROD_LOTE_SIGUIENTE', 'ProduccionLotes', @id_texto, @ip_origen,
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
    DECLARE @a_estado VARCHAR(12), @a_codigo VARCHAR(20), @a_fin_real DATETIME2(3), @sistema_id SMALLINT, @numero_sis TINYINT,
            @a_ini_prog DATETIME2(0), @a_fin_prog DATETIME2(0);
    SELECT @a_estado = l.estado, @a_codigo = l.codigo, @a_fin_real = l.fin_real, @sistema_id = l.sistema_id,
           @a_ini_prog = l.inicio_prog, @a_fin_prog = l.fin_prog
    FROM v2.ProduccionLotes l WITH (UPDLOCK, HOLDLOCK) WHERE l.lote_id = @lote_cerrado_id;
    SELECT @numero_sis = ISNULL(s.numero, s.sistema_id) FROM v2.Sistemas s WHERE s.sistema_id = @sistema_id;
    IF @a_estado IS NULL
        THROW 50404, N'El lote cerrado no existe.', 1;
    IF @a_estado <> 'TERMINADO' OR @a_fin_real IS NULL
        THROW 50409, N'El lote cerrado no tiene hora real de fin: cierralo con su hora real antes de elegir el siguiente.', 1;
    IF EXISTS (SELECT 1 FROM v2.ProduccionLotes WITH (UPDLOCK, HOLDLOCK) WHERE sistema_id = @sistema_id AND lote_id <> @lote_cerrado_id AND inicio_real = @a_fin_real)
        THROW 50409, N'Este cierre ya tiene su lote siguiente.', 1;
    IF EXISTS (SELECT 1 FROM v2.ProduccionLotes WITH (UPDLOCK, HOLDLOCK) WHERE sistema_id = @sistema_id AND estado = 'EN_PROCESO')
        THROW 50409, N'Hay un lote EN PROCESO en la linea: no se puede arrancar otro.', 1;

    -- Instante de arranque de B sin segundos fraccionarios (las fechas vigentes son DATETIME2(0))
    DECLARE @inicio_b DATETIME2(0) = CAST(DATEADD(MILLISECOND, -DATEPART(MILLISECOND, @a_fin_real), @a_fin_real) AS DATETIME2(0));

    -- Lote B
    DECLARE @b_id INT, @b_ini_prog DATETIME2(0), @b_fin_prog DATETIME2(0), @b_ini_ef DATETIME2(0), @b_fin_ef DATETIME2(0),
            @b_codigo VARCHAR(20), @b_formato INT, @b_estado VARCHAR(12), @b_sistema_id SMALLINT;
    IF @modo = 'SIGUE'
    BEGIN
        SELECT TOP (1) @b_id = l.lote_id
        FROM v2.ProduccionLotes l WITH (UPDLOCK, HOLDLOCK)
        WHERE l.sistema_id = @sistema_id AND l.estado = 'PROGRAMADO' AND l.origen_lote = 'PROGRAMA'
        ORDER BY l.inicio_prog, l.lote_id;
        IF @b_id IS NULL
            THROW 50409, N'No hay un lote siguiente en el programa de la linea: elige adelantar uno del mes o crear uno nuevo.', 1;
    END
    ELSE IF @modo = 'ADELANTAR'
    BEGIN
        SELECT @b_id = l.lote_id, @b_estado = l.estado, @b_sistema_id = l.sistema_id
        FROM v2.ProduccionLotes l WITH (UPDLOCK, HOLDLOCK) WHERE l.lote_id = @lote_id;
        IF @b_id IS NULL
            THROW 50404, N'El lote que se quiere adelantar no existe.', 1;
        IF @b_sistema_id <> @sistema_id OR @b_estado <> 'PROGRAMADO'
            THROW 50409, N'El lote que se adelanta debe estar PROGRAMADO y ser de la misma linea.', 1;
    END
    ELSE
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM v2.ProduccionProductos WHERE producto_id = @producto_id)
            THROW 50404, N'El producto no existe.', 1;
        IF EXISTS (SELECT 1 FROM v2.ProduccionProductos WHERE producto_id = @producto_id AND activo = 0)
            THROW 50404, N'Producto desactivado: activalo en Tablas.', 1;
        IF NOT EXISTS (SELECT 1 FROM v2.ProduccionFormatos WHERE formato_id = @formato_id)
            THROW 50404, N'El formato no existe.', 1;

        DECLARE @pref VARCHAR(20) = CONCAT('L', @numero_sis, '-', RIGHT(CAST(YEAR(@inicio_b) AS VARCHAR(4)), 2), RIGHT('0' + CAST(MONTH(@inicio_b) AS VARCHAR(2)), 2), '-');
        DECLARE @nn INT = ISNULL((SELECT MAX(TRY_CAST(SUBSTRING(l.codigo, LEN(@pref) + 1, 10) AS INT)) FROM v2.ProduccionLotes l
                                  WHERE l.sistema_id = @sistema_id AND l.codigo LIKE @pref + '%'), 0) + 1;
        DECLARE @numero INT;
        SELECT @numero = NEXT VALUE FOR v2.ProduccionLoteConsecutivo;   -- SEQUENCE (antes la tabla ProduccionLoteConsecutivo); no se revierte con ROLLBACK
        DECLARE @fin_nuevo DATETIME2(0) = DATEADD(SECOND, DATEDIFF(SECOND, @a_ini_prog, @a_fin_prog), @inicio_b);
        INSERT INTO v2.ProduccionLotes (numero, codigo, producto_id, formato_id, sistema_id, inicio_prog, fin_prog, m2_programados,
                                         estado, creado_por, creado_en, origen_lote)
        VALUES (@numero, CONCAT(@pref, CASE WHEN @nn < 10 THEN '0' ELSE '' END, @nn), @producto_id, @formato_id, @sistema_id,
                @inicio_b, @fin_nuevo, ISNULL(@m2_programados, 1), 'PROGRAMADO', @actor_id, @ahora, 'FUERA_PROGRAMA');
        SET @b_id = SCOPE_IDENTITY();
    END

    SELECT @b_codigo = l.codigo, @b_formato = l.formato_id, @b_ini_prog = l.inicio_prog, @b_fin_prog = l.fin_prog,
           @b_ini_ef = COALESCE(l.inicio_vigente, l.inicio_prog), @b_fin_ef = COALESCE(l.fin_vigente, l.fin_prog)
    FROM v2.ProduccionLotes l WHERE l.lote_id = @b_id;

    -- Nuevas fechas vigentes de B (el lote nuevo ya nace con las suyas)
    DECLARE @b_ini_nuevo DATETIME2(0) = CASE WHEN @modo = 'NUEVO' THEN @b_ini_ef ELSE @inicio_b END;
    DECLARE @b_fin_nuevo DATETIME2(0) = CASE WHEN @modo = 'NUEVO' THEN @b_fin_ef
                                             ELSE DATEADD(SECOND, DATEDIFF(SECOND, @b_ini_prog, @b_fin_prog), @inicio_b) END;
    DECLARE @adelantado BIT = CASE WHEN @modo <> 'NUEVO' AND EXISTS (SELECT 1 FROM v2.ProduccionLotes
                                                                    WHERE sistema_id = @sistema_id AND estado = 'PROGRAMADO' AND lote_id <> @b_id
                                                                      AND inicio_prog < @b_ini_prog) THEN 1 ELSE 0 END;

    -- Arranca B: EN_PROCESO con inicio_real = fin real de A, y su tramo 1 abierto en ese mismo instante
    UPDATE v2.ProduccionLotes
    SET estado = 'EN_PROCESO', inicio_real = @a_fin_real, adelantado = @adelantado,
        inicio_vigente = CASE WHEN @modo = 'NUEVO' THEN inicio_vigente ELSE @b_ini_nuevo END,
        fin_vigente    = CASE WHEN @modo = 'NUEVO' THEN fin_vigente ELSE @b_fin_nuevo END
    WHERE lote_id = @b_id;

    DECLARE @tramo_id INT, @nota_tramo NVARCHAR(500) = CONCAT(N'Arranque encadenado tras el cierre de ', @a_codigo);
    INSERT INTO v2.CorridasLote (lote_id, numero, sistema_id, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente)
    SELECT @b_id, ISNULL((SELECT MAX(numero) FROM v2.CorridasLote WHERE lote_id = @b_id), 0) + 1, @sistema_id, f.formato_id, f.area_m2,
           @ahora, @actor_id, @nota_tramo, @a_fin_real, 'CIERRE'
    FROM v2.ProduccionFormatos f WHERE f.formato_id = @b_formato;
    SET @tramo_id = SCOPE_IDENTITY();

    -- Bitacora de fechas: inicio real de B y sus fechas vigentes
    DECLARE @motivo_f NVARCHAR(300) = LEFT(CONCAT(@a_codigo, N' cerro con hora real; arranca ', @b_codigo, N' (', LOWER(@modo), N')', ISNULL(N': ' + @motivo, N'')), 300);
    INSERT INTO v2.HistorialPlanes (tipo, lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
    VALUES ('LOTE', @b_id, 'INICIO_REAL', NULL, @a_fin_real, @origen, NULL, @actor_id, @motivo_f, @ahora);

    DECLARE @rep TABLE (ord INT IDENTITY(1, 1), lote_id INT, codigo VARCHAR(20));
    IF @modo <> 'NUEVO'
    BEGIN
        IF @b_ini_nuevo <> @b_ini_ef
            INSERT INTO v2.HistorialPlanes (tipo, lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
            VALUES ('LOTE', @b_id, 'INICIO_VIGENTE', @b_ini_ef, @b_ini_nuevo, @orig_fecha, NULL, @quien_fecha, @motivo_f, @ahora);
        IF @b_fin_nuevo <> @b_fin_ef
            INSERT INTO v2.HistorialPlanes (tipo, lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
            VALUES ('LOTE', @b_id, 'FIN_VIGENTE', @b_fin_ef, @b_fin_nuevo, @orig_fecha, NULL, @quien_fecha, @motivo_f, @ahora);
    END

    -- Desplazamiento encadenado de los demas lotes PROGRAMADO de la linea
    DECLARE @cola TABLE (ord INT IDENTITY(1, 1), lote_id INT, codigo VARCHAR(20), ini_prog DATETIME2(0), fin_prog DATETIME2(0),
                         ini_ef DATETIME2(0), fin_ef DATETIME2(0));
    INSERT INTO @cola (lote_id, codigo, ini_prog, fin_prog, ini_ef, fin_ef)
    SELECT l.lote_id, l.codigo, l.inicio_prog, l.fin_prog, COALESCE(l.inicio_vigente, l.inicio_prog), COALESCE(l.fin_vigente, l.fin_prog)
    FROM v2.ProduccionLotes l WITH (UPDLOCK, HOLDLOCK)
    WHERE l.sistema_id = @sistema_id AND l.estado = 'PROGRAMADO' AND l.lote_id <> @b_id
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
            UPDATE v2.ProduccionLotes SET inicio_vigente = @ni, fin_vigente = @nf WHERE lote_id = @lid;
            IF @ni <> @ie
                INSERT INTO v2.HistorialPlanes (tipo, lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
                VALUES ('LOTE', @lid, 'INICIO_VIGENTE', @ie, @ni, @orig_fecha, NULL, @quien_fecha, @motivo_f, @ahora);
            IF @nf <> @fe
                INSERT INTO v2.HistorialPlanes (tipo, lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
                VALUES ('LOTE', @lid, 'FIN_VIGENTE', @fe, @nf, @orig_fecha, NULL, @quien_fecha, @motivo_f, @ahora);
            INSERT INTO @rep (lote_id, codigo) VALUES (@lid, @cod);
        END
        SET @cursor = @nf;
        SET @prev_fin_prog = @fp;
        SET @i += 1;
    END

    DECLARE @antes NVARCHAR(MAX) = (SELECT @a_codigo AS lote_cerrado, @a_fin_real AS fin_real FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @b_codigo AS lote_siguiente, @modo AS modo, @a_fin_real AS inicio_real, @tramo_id AS tramo_id,
                                             (SELECT COUNT(*) FROM @rep) AS reprogramados FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PROD_LOTE_SIGUIENTE', 'ProduccionLotes', @b_codigo,
                              @antes, @despues, @motivo_f, @ip_origen;

    COMMIT TRANSACTION;

    SELECT l.lote_id, l.codigo, l.estado, @modo AS modo, l.inicio_real, l.inicio_vigente, l.fin_vigente, l.adelantado, l.origen_lote, @tramo_id AS tramo_id
    FROM v2.ProduccionLotes l WHERE l.lote_id = @b_id;

    SELECT r.lote_id, r.codigo, l.inicio_vigente, l.fin_vigente
    FROM @rep r JOIN v2.ProduccionLotes l ON l.lote_id = r.lote_id ORDER BY r.ord;
END
GO
SET NOEXEC OFF;
GO
