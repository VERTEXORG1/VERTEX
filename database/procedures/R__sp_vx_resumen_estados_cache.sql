SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_resumen_estados_cache.sql
-- SP: los mismos resultados que dbo.sp_vx_resumen_estados (mismos
-- parametros, columnas, tipos y orden), leidos de la cache de V008 en vez
-- de clasificar las lecturas en cada consulta. Re-ejecutable.
-- [S2] Lee el rango de registros de las dos fuentes (dbo.Mediciones del piloto y la tabla ancha, via
-- dbo.fn_vx_lecturas_equipo); los parametros salen de dbo.fn_vx_parametro. Un hueco es SIN_SENAL (ya no MANTENIMIENTO):
-- se agrega min_sin_senal al final de los resultados 1 y 5; 'completo' = lo cierra un ciclo posterior.
--
-- Cada consulta:
--   1) Valida equipo y parametros y calcula el periodo igual que el SP
--      original (mismos mensajes de error).
--   2) Si la cache no esta al dia (pendiente, otra huella de parametros u
--      otro primer / ultimo registro), ejecuta dbo.sp_vx_estados_recalcular,
--      que escribe la cache por encadenamiento de propietario (dbo): funciona
--      tambien con app_demo_user, que no puede escribir en las tablas.
--   3) Recorta los tramos al periodo y suma. Dentro de un tramo los
--      registros son consecutivos, asi que la suma de DATEDIFF_BIG por
--      registro es igual a la del tramo recortado.
--
-- Numeros de ciclo: relativos, 1 = el ciclo que contiene el inicio del
-- periodo (como el SP original, que lee desde el inicio del ciclo).
--
-- Mientras no se apruebe el cambio, el backend sigue usando
-- dbo.sp_vx_resumen_estados. Comparacion:
--   apps/backend/scripts/comparar-resumen-estados.ts
-- ============================================================

SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE dbo.sp_vx_resumen_estados_cache
    @equipo_codigo VARCHAR(30),
    @desde         DATETIME2(3) = NULL,
    @hasta         DATETIME2(3) = NULL,
    @dias          INT          = NULL,
    @detalle       BIT          = 0,
    @ciclos        BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @equipo_id UNIQUEIDENTIFIER =
        (SELECT equipo_id FROM dbo.EquiposCero WHERE codigo = @equipo_codigo AND activo = 1);
    DECLARE @eq_txt VARCHAR(40) = (SELECT CAST(equipo_num AS VARCHAR(40)) FROM dbo.Equipos WHERE equipo_id = @equipo_id);
    IF @equipo_id IS NULL
    BEGIN
        RAISERROR('Equipo no encontrado.', 16, 1);
        RETURN;
    END

    -- ---------------- Parametros (mismos mensajes que el SP original) ----------------
    IF dbo.fn_vx_parametro('PORCENTAJE_EVENTO', 'EQUIPO', @eq_txt, NULL) IS NULL
       OR dbo.fn_vx_parametro('TOLERANCIA_HUECO_MIN', 'EQUIPO', @eq_txt, NULL) IS NULL
       OR dbo.fn_vx_parametro('CORRIENTE_CERO_MAX', 'EQUIPO', @eq_txt, NULL) IS NULL
    BEGIN
        RAISERROR('Faltan parametros del calculo. Ejecute database/scripts/05_parametros_calculo_estados.sql.', 16, 1);
        RETURN;
    END

    DECLARE @var_corriente UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'CORRIENTE_MOTOR');
    DECLARE @var_estado    UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'ESTADO_MOTOR');

    -- ---------------- Periodo (como el SP original) ----------------
    DECLARE @primero DATETIME2(3), @ultimo DATETIME2(3);
    SELECT @primero = MIN(event_time), @ultimo = MAX(event_time)
    FROM dbo.fn_vx_lecturas_equipo(@equipo_id, '0001-01-01', '9999-12-31')
    WHERE variable_id IN (@var_corriente, @var_estado);

    IF @primero IS NULL
    BEGIN
        -- [V044] Sin lecturas pero con periodo: apagado todo el periodo, salvo el mantenimiento registrado (sp_vx_resumen_estados_sin_lecturas)
        IF @desde IS NULL AND @dias IS NOT NULL AND @hasta IS NOT NULL SET @desde = DATEADD(DAY, -@dias, @hasta);
        IF @desde IS NOT NULL AND @hasta IS NOT NULL AND @hasta > @desde
        BEGIN
            EXEC dbo.sp_vx_resumen_estados_sin_lecturas @equipo_id, @equipo_codigo, @desde, @hasta, @detalle, @ciclos;
            RETURN;
        END
        SELECT @equipo_codigo AS equipo_codigo, CAST(NULL AS DATETIME2(3)) AS desde, CAST(NULL AS DATETIME2(3)) AS hasta,
               CAST(NULL AS DATETIME2(3)) AS historia_desde,
               CAST(NULL AS DATETIME2(3)) AS primer_registro, CAST(NULL AS DATETIME2(3)) AS ultimo_registro,
               0.0 AS min_encendido, 0.0 AS min_apagado, 0.0 AS min_evento, 0.0 AS min_mantenimiento,
               CAST(NULL AS VARCHAR(15)) AS estado_actual, 0 AS registros_sin_corriente_ni_estado, 0.0 AS min_sin_senal;
        RETURN;
    END

    IF @hasta IS NULL OR @hasta > @ultimo SET @hasta = @ultimo;
    IF @desde IS NULL AND @dias IS NOT NULL SET @desde = DATEADD(DAY, -@dias, @hasta);
    IF @desde IS NULL OR @desde < @primero SET @desde = @primero;
    IF @desde > @hasta SET @desde = @hasta;

    -- ---------------- Cache al dia ----------------
    IF NOT EXISTS (
        SELECT 1 FROM dbo.EstadoCalculo
        WHERE equipo_id = @equipo_id
          AND pendiente_desde IS NULL
          AND parametros = dbo.fn_vx_estados_parametros()
          AND primer_registro = @primero
          AND ultimo_registro = @ultimo)
        EXEC dbo.sp_vx_estados_recalcular @equipo_id = @equipo_id;

    -- Lectura con el recurso del equipo en modo compartido: un recalculo
    -- en curso termina antes, y ninguno empieza a mitad de la lectura
    DECLARE @recurso NVARCHAR(255) = CONCAT(N'vx_estados_', CONVERT(CHAR(36), @equipo_id));
    DECLARE @lock INT;
    BEGIN TRANSACTION;
    EXEC @lock = sp_getapplock @Resource = @recurso, @LockMode = 'Shared',
                               @LockOwner = 'Transaction', @LockTimeout = 25000;
    IF @lock < 0
    BEGIN
        ROLLBACK TRANSACTION;
        RAISERROR('El calculo de estados del equipo esta ocupado. Intente de nuevo.', 16, 1);
        RETURN;
    END

    DECLARE @ultimo_segmento VARCHAR(15) =
        (SELECT ultimo_segmento FROM dbo.EstadoCalculo WHERE equipo_id = @equipo_id);

    -- Historia: inicio del ciclo que contiene @desde (el ultimo mantenimiento
    -- anterior), o el primer registro. Su ciclo es el 1 de esta consulta.
    DECLARE @historia DATETIME2(3), @ciclo_base INT;
    SELECT TOP (1) @historia = inicio, @ciclo_base = ciclo
    FROM dbo.EstadoCiclos
    WHERE equipo_id = @equipo_id AND inicio <= @desde
    ORDER BY inicio DESC;
    IF @historia IS NULL SELECT @historia = @primero, @ciclo_base = 1;

    -- Registros del periodo (los de un tramo de #t con en_periodo = 1): desde
    -- el registro que contiene @desde hasta antes de @hasta
    DECLARE @desde_reg DATETIME2(3) =
        (SELECT MAX(event_time) FROM dbo.EstadoRegistros WHERE equipo_id = @equipo_id AND event_time <= @desde);
    IF @desde_reg IS NULL SET @desde_reg = @desde;

    -- Tramos que tocan el periodo, recortados (a, b). marcas: las del periodo
    -- (los tramos cortados por @desde o @hasta las cuentan registro a registro)
    CREATE TABLE #p (
        inicio   DATETIME2(3) NOT NULL PRIMARY KEY,
        fin      DATETIME2(3) NOT NULL,
        a        DATETIME2(3) NOT NULL,
        b        DATETIME2(3) NOT NULL,
        bloque   INT NOT NULL,
        ciclo    INT NOT NULL,
        segmento VARCHAR(15) NOT NULL,
        regla    VARCHAR(60) NOT NULL,
        marcas   INT NOT NULL
    );
    INSERT INTO #p (inicio, fin, a, b, bloque, ciclo, segmento, regla, marcas)
    SELECT t.inicio, t.fin,
           CASE WHEN t.inicio < @desde THEN @desde ELSE t.inicio END,
           CASE WHEN t.fin > @hasta THEN @hasta ELSE t.fin END,
           t.bloque, t.ciclo, t.segmento, t.regla,
           CASE WHEN t.inicio >= @desde_reg AND t.fin <= @hasta THEN t.marcas
                ELSE (SELECT COUNT(*) FROM dbo.EstadoRegistros r
                      WHERE r.equipo_id = @equipo_id AND r.marca = 1
                        AND r.event_time >= CASE WHEN t.inicio > @desde_reg THEN t.inicio ELSE @desde_reg END
                        AND r.event_time <  CASE WHEN t.fin < @hasta THEN t.fin ELSE @hasta END) END
    FROM dbo.EstadoTramos t
    WHERE t.equipo_id = @equipo_id AND t.fin > @desde AND t.inicio < @hasta;

    -- ---------------- 1) Resumen ----------------
    SELECT
        @equipo_codigo AS equipo_codigo,
        @desde         AS desde,
        @hasta         AS hasta,
        @historia      AS historia_desde,
        @primero       AS primer_registro,
        @ultimo        AS ultimo_registro,
        ISNULL(SUM(CASE WHEN segmento = 'ENCENDIDO'     THEN DATEDIFF_BIG(SECOND, a, b) END), 0) / 60.0 AS min_encendido,
        ISNULL(SUM(CASE WHEN segmento = 'APAGADO'       THEN DATEDIFF_BIG(SECOND, a, b) END), 0) / 60.0 AS min_apagado,
        ISNULL(SUM(CASE WHEN segmento = 'EVENTO'        THEN DATEDIFF_BIG(SECOND, a, b) END), 0) / 60.0 AS min_evento,
        ISNULL(SUM(CASE WHEN segmento = 'MANTENIMIENTO' THEN DATEDIFF_BIG(SECOND, a, b) END), 0) / 60.0 AS min_mantenimiento,
        -- Segmento del ultimo registro <= @hasta: el ultimo del equipo, o el
        -- del tramo que lo contiene
        CASE WHEN @hasta >= @ultimo THEN @ultimo_segmento
             ELSE (SELECT TOP (1) segmento FROM dbo.EstadoTramos
                   WHERE equipo_id = @equipo_id AND inicio <= @hasta ORDER BY inicio DESC) END AS estado_actual,
        (SELECT COUNT(*) FROM dbo.EstadoRegistros
         WHERE equipo_id = @equipo_id AND sin_dato = 1 AND event_time >= @desde AND event_time <= @hasta) AS registros_sin_corriente_ni_estado,
        ISNULL(SUM(CASE WHEN segmento = 'SIN_SENAL'     THEN DATEDIFF_BIG(SECOND, a, b) END), 0) / 60.0 AS min_sin_senal
    FROM #p;

    -- ---------------- 2) Ciclos que tocan el periodo ----------------
    -- Contadores en el ultimo registro del ciclo <= @hasta (son acumulados)
    SELECT
        x.ciclo - @ciclo_base + 1 AS ciclo,
        c.inicio,
        u.event_time    AS ultimo_registro,
        u.reg_enc       AS registros_encendido,
        u.reg_enc_marca AS registros_encendido_con_evento,
        CAST(CASE WHEN u.reg_enc > 0
                  THEN u.reg_enc_marca * 100.0 / u.reg_enc END AS DECIMAL(9,4)) AS porcentaje,
        CAST(CASE WHEN c.evento_desde <= @hasta THEN 1 ELSE 0 END AS BIT) AS estado_evento,
        CASE WHEN c.evento_desde  <= @hasta THEN c.evento_desde  END AS estado_evento_desde,
        CASE WHEN c.primera_marca <= @hasta THEN c.primera_marca END AS primera_marca
    FROM (SELECT DISTINCT ciclo FROM #p) x
    JOIN dbo.EstadoCiclos c ON c.equipo_id = @equipo_id AND c.ciclo = x.ciclo
    CROSS APPLY (
        SELECT TOP (1) r.event_time, r.reg_enc, r.reg_enc_marca
        FROM dbo.EstadoRegistros r
        WHERE r.equipo_id = @equipo_id
          AND r.event_time >= c.inicio
          AND r.event_time <= CASE WHEN c.ultimo_registro < @hasta THEN c.ultimo_registro ELSE @hasta END
        ORDER BY r.event_time DESC
    ) u
    ORDER BY x.ciclo;

    -- ---------------- 3) Mantenimientos en el periodo (tramos MANTENIMIENTO) ----------------
    SELECT inicio, fin,
           DATEDIFF_BIG(SECOND, inicio, fin) / 60.0 AS duracion_min
    FROM #p
    WHERE segmento = 'MANTENIMIENTO'
    ORDER BY inicio;

    -- ---------------- 4) Bloques (opcional) ----------------
    IF @detalle = 1
    BEGIN
        SELECT MIN(a) AS inicio, MAX(b) AS fin, MIN(segmento) AS segmento,
               CASE WHEN MIN(regla) = MAX(regla) THEN MIN(regla)
                    ELSE CONCAT(MIN(regla), ' / ', MAX(regla)) END AS regla,
               SUM(DATEDIFF_BIG(SECOND, a, b)) / 60.0 AS minutos,
               SUM(marcas) AS marcas,
               MIN(ciclo) - @ciclo_base + 1 AS ciclo
        FROM #p
        GROUP BY bloque
        ORDER BY bloque;
    END

    -- ---------------- 5) y 6) Ciclos completos (opcional) ----------------
    IF @ciclos = 1
    BEGIN
        DECLARE @ciclo_min INT, @ciclo_max INT;
        SELECT @ciclo_min = MIN(ciclo), @ciclo_max = MAX(ciclo) FROM #p;

        SELECT ciclo - @ciclo_base + 1 AS ciclo,
               MIN(inicio) AS inicio,
               MAX(fin)    AS fin,
               CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.EstadoCiclos x WHERE x.equipo_id = @equipo_id AND x.ciclo > EstadoTramos.ciclo)
                         THEN 1 ELSE 0 END AS BIT) AS completo,
               ISNULL(SUM(CASE WHEN segmento = 'ENCENDIDO'     THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_encendido,
               ISNULL(SUM(CASE WHEN segmento = 'APAGADO'       THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_apagado,
               ISNULL(SUM(CASE WHEN segmento = 'EVENTO'        THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_evento,
               ISNULL(SUM(CASE WHEN segmento = 'MANTENIMIENTO' THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_mantenimiento,
               ISNULL(SUM(CASE WHEN segmento = 'SIN_SENAL'     THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_sin_senal
        FROM dbo.EstadoTramos
        WHERE equipo_id = @equipo_id AND ciclo BETWEEN @ciclo_min AND @ciclo_max
        GROUP BY ciclo
        ORDER BY ciclo;

        SELECT MIN(inicio) AS inicio, MAX(fin) AS fin, MIN(segmento) AS segmento,
               MIN(ciclo) - @ciclo_base + 1 AS ciclo,
               CASE WHEN MIN(regla) = MAX(regla) THEN MIN(regla)
                    ELSE CONCAT(MIN(regla), ' / ', MAX(regla)) END AS regla,
               SUM(marcas) AS marcas
        FROM dbo.EstadoTramos
        WHERE equipo_id = @equipo_id AND ciclo BETWEEN @ciclo_min AND @ciclo_max
        GROUP BY bloque
        ORDER BY bloque;
    END

    COMMIT TRANSACTION;
END
GO
