SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_estados_recalcular.sql
-- SP: llena la cache del calculo de estados (tablas de V008) de un equipo.
-- Re-ejecutable (CREATE OR ALTER). Lee las lecturas del CERO (dbo.Mediciones del piloto y la tabla ancha
-- dbo.LecturasInversor5min, via dbo.fn_vx_lecturas_equipo) y nunca las modifica.
--
-- Reglas: las mismas de dbo.sp_vx_resumen_estados (ver su cabecera), con la misma lectura (#r) y la misma
-- clasificacion (#c). Al cambiar una regla: cambiarla aqui, subir VERSION_ALGORITMO en dbo.fn_vx_estados_parametros
-- y repetir la comparacion (apps/backend/scripts/comparar-resumen-estados.ts).
-- Diferencia deliberada: NIVEL_BATERIA (bateria del prototipo) no forma registros ni marcas.
--
-- [S3] (V031) Estados para TODO equipo con inversor (CERO, motor de tramo, tipos nuevos): ya no se filtra por la vista EquiposCero.
-- [S2] Cambios del esquema nuevo (V019-V022), VERSION_ALGORITMO v2:
--   * Un hueco > TOLERANCIA_HUECO_MIN ya NO es MANTENIMIENTO: el tramo es SIN_SENAL (fuera de la dona de operacion),
--     no reinicia el ciclo y, si cae dentro de una InterrupcionesEnergiaRed, la regla lo rotula con su clase.
--   * MANTENIMIENTO solo donde una IntervencionesMantenimiento del equipo cubre el tramo; el ciclo se reinicia
--     (registro siguiente) cuando una intervencion con reinicia_ciclo = 1 se cerro entre dos registros.
--   [V039] Fuentes de EVENTO por registro (marca): variables del inversor y TEMPERATURA de la sonda fuera de su umbral (fn_vx_umbral; TEMPERATURA_MOT
--     UMBRAL_MAX, parametro) y POSTURA ACOSTADO de la baliza (EventosPostura). Con PORCENTAJE_EVENTO el ciclo queda en EVENTO como INDICADOR (el CERO sigue
--     funcional, nada se bloquea). Mantenimiento automatico (desconectado + acostado + hacia el banco, POSTURA_MANT_MIN) es futuro: no se activa.
--   * Los parametros (TOLERANCIA_HUECO_MIN, CORRIENTE_CERO_MAX, PORCENTAJE_EVENTO) y los umbrales se evaluan en el
--     instante de cada registro con dbo.fn_vx_parametro (ambito EQUIPO > GLOBAL) y dbo.fn_vx_umbral
--     (INVERSOR > MODELO > ConfiguracionVariables): un cambio de umbral a mitad de mes solo afecta lo posterior.
--
-- Cuanto recalcula:
--   - Todo, si el equipo no tiene cache, si cambiaron los parametros (huella distinta), si cambio el primer
--     registro o con @completo = 1.
--   - Si no, desde el inicio del ciclo que contiene el ultimo registro anterior al cambio mas antiguo
--     (pendiente_desde, @desde_cambio o el ultimo registro calculado si llegaron registros nuevos).
--
-- Concurrencia: un recalculo a la vez por equipo (sp_getapplock exclusivo); las lecturas de
-- sp_vx_resumen_estados_cache toman el mismo recurso en modo compartido.
-- ============================================================

SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE dbo.sp_vx_estados_recalcular
    @equipo_id    UNIQUEIDENTIFIER,
    @desde_cambio DATETIME2(3) = NULL,
    @completo     BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- Opciones que piden los indices filtrados de EstadoRegistros
    SET ANSI_WARNINGS ON;
    SET ARITHABORT ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET ANSI_PADDING ON;
    SET NUMERIC_ROUNDABORT OFF;

    DECLARE @equipo_num SMALLINT, @planta_id UNIQUEIDENTIFIER;
    SELECT @equipo_num = e.equipo_num, @planta_id = e.planta_id
    FROM dbo.Equipos e
    WHERE e.equipo_id = @equipo_id;
    IF @equipo_num IS NULL
    BEGIN
        RAISERROR('Equipo no encontrado.', 16, 1);
        RETURN;
    END

    -- ---------------- Parametros (como sp_vx_resumen_estados) ----------------
    DECLARE @eq_txt VARCHAR(40) = CAST(@equipo_num AS VARCHAR(40));
    IF dbo.fn_vx_parametro('PORCENTAJE_EVENTO', 'EQUIPO', @eq_txt, NULL) IS NULL
       OR dbo.fn_vx_parametro('TOLERANCIA_HUECO_MIN', 'EQUIPO', @eq_txt, NULL) IS NULL
       OR dbo.fn_vx_parametro('CORRIENTE_CERO_MAX', 'EQUIPO', @eq_txt, NULL) IS NULL
    BEGIN
        RAISERROR('Faltan parametros del calculo. Ejecute database/scripts/05_parametros_calculo_estados.sql.', 16, 1);
        RETURN;
    END
    DECLARE @parametros VARBINARY(32) = dbo.fn_vx_estados_parametros();

    DECLARE @var_corriente UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'CORRIENTE_MOTOR');
    DECLARE @var_estado    UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'ESTADO_MOTOR');
    DECLARE @var_bateria   UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'NIVEL_BATERIA');

    -- Variables con umbral (general o por modelo / inversor): solo ellas forman marcas
    CREATE TABLE #uv (variable_id UNIQUEIDENTIFIER PRIMARY KEY);
    INSERT INTO #uv (variable_id)
    SELECT variable_id FROM dbo.ConfiguracionVariables WHERE clave IN ('UMBRAL_MIN', 'UMBRAL_MAX')
    UNION
    SELECT variable_id FROM dbo.UmbralesInversor;

    -- La fila de control existe antes de leer Mediciones (en su propia
    -- transaccion corta), para que el trigger pueda marcar cualquier cambio
    -- que llegue durante el recalculo
    IF NOT EXISTS (SELECT 1 FROM dbo.EstadoCalculo WHERE equipo_id = @equipo_id)
    BEGIN
        BEGIN TRY
            INSERT INTO dbo.EstadoCalculo (equipo_id) VALUES (@equipo_id);
        END TRY
        BEGIN CATCH
            -- Otra llamada la creo al mismo tiempo (clave duplicada): sigue
            IF ERROR_NUMBER() NOT IN (2601, 2627) THROW;
        END CATCH
    END

    DECLARE @recurso NVARCHAR(255) = CONCAT(N'vx_estados_', CONVERT(CHAR(36), @equipo_id));
    DECLARE @lock INT;

    BEGIN TRANSACTION;

    EXEC @lock = sp_getapplock @Resource = @recurso, @LockMode = 'Exclusive',
                               @LockOwner = 'Transaction', @LockTimeout = 25000;
    IF @lock < 0
    BEGIN
        ROLLBACK TRANSACTION;
        RAISERROR('El calculo de estados del equipo esta ocupado. Intente de nuevo.', 16, 1);
        RETURN;
    END

    -- Estado de la cache, leido ya con el recurso reservado
    DECLARE @version INT, @pendiente DATETIME2(3), @c_parametros VARBINARY(32),
            @c_primero DATETIME2(3), @c_ultimo DATETIME2(3);
    SELECT @version      = version,
           @pendiente    = pendiente_desde,
           @c_parametros = parametros,
           @c_primero    = primer_registro,
           @c_ultimo     = ultimo_registro
    FROM dbo.EstadoCalculo
    WHERE equipo_id = @equipo_id;

    IF @desde_cambio IS NOT NULL AND (@pendiente IS NULL OR @desde_cambio < @pendiente)
        SET @pendiente = @desde_cambio;

    -- Rango de registros: las variables que deciden el estado (como el SP original)
    DECLARE @primero DATETIME2(3), @ultimo DATETIME2(3);
    SELECT @primero = MIN(event_time), @ultimo = MAX(event_time)
    FROM dbo.fn_vx_lecturas_equipo(@equipo_id, '0001-01-01', '9999-12-31')
    WHERE variable_id IN (@var_corriente, @var_estado);

    -- Sin registros: cache vacia
    IF @primero IS NULL
    BEGIN
        DELETE FROM dbo.EstadoRegistros WHERE equipo_id = @equipo_id;
        DELETE FROM dbo.EstadoTramos    WHERE equipo_id = @equipo_id;
        DELETE FROM dbo.EstadoCiclos    WHERE equipo_id = @equipo_id;
        UPDATE dbo.EstadoCalculo
        SET primer_registro = NULL, ultimo_registro = NULL, ultimo_segmento = NULL,
            parametros = @parametros,
            pendiente_desde = CASE WHEN version = @version THEN NULL ELSE pendiente_desde END,
            actualizado_en = SYSUTCDATETIME()
        WHERE equipo_id = @equipo_id;
        COMMIT TRANSACTION;
        RETURN;
    END

    DECLARE @mismos_parametros BIT =
        CASE WHEN @completo = 0 AND @c_parametros = @parametros AND @c_primero = @primero THEN 1 ELSE 0 END;

    -- Al dia: otra llamada acaba de recalcular
    IF @mismos_parametros = 1 AND @pendiente IS NULL AND @c_ultimo = @ultimo
    BEGIN
        COMMIT TRANSACTION;
        RETURN;
    END

    -- ---------------- Desde donde recalcular ----------------
    -- s0: inicio de un ciclo (c0), primer bloque nuevo b0. Todo: el primer registro.
    DECLARE @s0 DATETIME2(3) = NULL, @c0 INT = 1, @b0 INT = 1;
    IF @mismos_parametros = 1
    BEGIN
        DECLARE @t DATETIME2(3) = @pendiente;
        -- Registros nuevos (o menos) al final sin marca del trigger: desde el ultimo calculado
        IF @c_ultimo <> @ultimo OR @c_ultimo IS NULL
        BEGIN
            DECLARE @t_ultimo DATETIME2(3) = CASE WHEN @c_ultimo IS NULL OR @ultimo < @c_ultimo THEN @ultimo ELSE @c_ultimo END;
            IF @t IS NULL OR @t_ultimo < @t SET @t = @t_ultimo;
        END

        DECLARE @ciclo_t INT = (
            SELECT TOP (1) ciclo FROM dbo.EstadoRegistros
            WHERE equipo_id = @equipo_id AND event_time < @t
            ORDER BY event_time DESC);
        IF @ciclo_t IS NOT NULL
        BEGIN
            SELECT @s0 = inicio FROM dbo.EstadoCiclos WHERE equipo_id = @equipo_id AND ciclo = @ciclo_t;
            IF @s0 IS NOT NULL
            BEGIN
                SET @c0 = @ciclo_t;
                SET @b0 = 1 + ISNULL((SELECT MAX(bloque) FROM dbo.EstadoTramos
                                      WHERE equipo_id = @equipo_id AND inicio < @s0), 0);
            END
        END
    END

    DECLARE @parcial BIT = CASE WHEN @s0 IS NULL THEN 0 ELSE 1 END;
    IF @parcial = 0
        SELECT @s0 = @primero, @c0 = 1, @b0 = 1;

    -- ---------------- Parametros por instante y mantenimiento del equipo ----------------
    -- #pb: tramos de vigencia de los tres parametros (los instantes en que alguno cambio) con su valor.
    CREATE TABLE #pb (desde DATETIME2(3) NOT NULL PRIMARY KEY, tol_seg INT NOT NULL, cz DECIMAL(18,6) NOT NULL, pe DECIMAL(9,4) NOT NULL);
    INSERT INTO #pb (desde, tol_seg, cz, pe)
    SELECT d.desde,
           CAST(TRY_CAST(dbo.fn_vx_parametro('TOLERANCIA_HUECO_MIN', 'EQUIPO', @eq_txt, d.desde) AS DECIMAL(9,4)) * 60 AS INT),
           TRY_CAST(dbo.fn_vx_parametro('CORRIENTE_CERO_MAX', 'EQUIPO', @eq_txt, d.desde) AS DECIMAL(18,6)),
           TRY_CAST(dbo.fn_vx_parametro('PORCENTAJE_EVENTO', 'EQUIPO', @eq_txt, d.desde) AS DECIMAL(9,4))
    FROM (SELECT CAST('0001-01-01' AS DATETIME2(3)) AS desde
          UNION
          SELECT p.vigente_desde FROM dbo.ParametrosHistorial p
          WHERE p.clave IN ('PORCENTAJE_EVENTO', 'TOLERANCIA_HUECO_MIN', 'CORRIENTE_CERO_MAX')
            AND (p.ambito = 'GLOBAL' OR (p.ambito = 'EQUIPO' AND p.ambito_id = @eq_txt))
            AND p.vigente_desde > '0001-01-01') d;
    -- #man: intervenciones de mantenimiento del equipo (cubren tramos y, con reinicia_ciclo, reinician el ciclo)
    CREATE TABLE #man (ini DATETIME2(3) NOT NULL, fin DATETIME2(3) NOT NULL, corte DATETIME2(3) NULL);
    INSERT INTO #man (ini, fin, corte)
    SELECT i.fecha_inicio, ISNULL(i.fecha_fin, i.fecha_inicio),
           CASE WHEN i.reinicia_ciclo = 1 THEN ISNULL(i.fecha_corte_ciclo, ISNULL(i.fecha_fin, i.fecha_inicio)) END
    FROM dbo.IntervencionesMantenimiento i
    WHERE i.equipo_id = @equipo_id;
    -- #ub: donde esta el equipo (caja, linea, nodo) para rotular un hueco con su interrupcion
    CREATE TABLE #ub (caja_id UNIQUEIDENTIFIER NULL, linea_id UNIQUEIDENTIFIER NULL, nodo_num SMALLINT NULL);
    INSERT INTO #ub (caja_id, linea_id, nodo_num)
    SELECT DISTINCT c.caja_id, c.linea_id, n.nodo_num
    FROM (SELECT DISTINCT li.toma_num                      -- [V038] por SONDA: tomas donde el equipo dio lecturas atribuidas
          FROM dbo.Equipos q JOIN dbo.LecturasInversor5min li ON li.equipo_num = q.equipo_num
          WHERE q.equipo_id = @equipo_id AND (@desde_cambio IS NULL OR li.instante >= @desde_cambio)) h
    JOIN dbo.Tomas t ON t.toma_num = h.toma_num
    JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
    LEFT JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id
    LEFT JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id;

    -- ---------------- Registros (como sp_vx_resumen_estados) ----------------
    CREATE TABLE #r (
        event_time  DATETIME2(3) NOT NULL PRIMARY KEY,
        corriente   DECIMAL(18,6) NULL,
        estado      DECIMAL(18,6) NULL,
        marca       BIT NOT NULL,
        tol_seg     INT NOT NULL DEFAULT 0,
        cz          DECIMAL(18,6) NOT NULL DEFAULT 0,
        pe          DECIMAL(9,4) NOT NULL DEFAULT 0
    );
    -- Columnstore vacio (filtro imposible): habilita el modo batch en las
    -- funciones de ventana de la clasificacion. No guarda datos.
    CREATE NONCLUSTERED COLUMNSTORE INDEX ncci_r ON #r (event_time) WHERE marca = 0 AND marca = 1;
    INSERT INTO #r (event_time, corriente, estado, marca)
    SELECT l.event_time,
           MAX(CASE WHEN l.variable_id = @var_corriente THEN l.valor END),
           MAX(CASE WHEN l.variable_id = @var_estado    THEN l.valor END),
           MAX(CASE WHEN u.habilitado = 1 AND (l.valor > u.umbral_max OR l.valor < u.umbral_min) THEN 1 ELSE 0 END)
    FROM dbo.fn_vx_lecturas_equipo(@equipo_id, @s0, @ultimo) l
    OUTER APPLY (SELECT x.habilitado, x.umbral_min, x.umbral_max
                 FROM #uv uv
                 CROSS APPLY dbo.fn_vx_umbral(l.inversor_id, uv.variable_id, l.event_time) x
                 WHERE uv.variable_id = l.variable_id) u
    WHERE (@var_bateria IS NULL OR l.variable_id <> @var_bateria)
    GROUP BY l.event_time
    OPTION (MAXDOP 1);
    -- [V039] POSTURA de la baliza como fuente de EVENTO: el registro que cae dentro de un ACOSTADO del equipo lleva marca (lo da el evento, sin tiempos fijos).
    -- La TEMPERATURA de la sonda ya marca por la via de los umbrales (TEMPERATURA_MOT, umbral UMBRAL_MAX parametrizado) y las variables del inversor tambien.
    UPDATE r SET marca = 1
    FROM #r r
    WHERE r.marca = 0
      AND EXISTS (SELECT 1 FROM dbo.EventosPostura p
                  WHERE p.equipo_id = @equipo_id AND p.postura = 'ACOSTADO'
                    AND p.inicio <= r.event_time AND (p.fin IS NULL OR p.fin > r.event_time));
    UPDATE r SET tol_seg = p.tol_seg, cz = p.cz, pe = p.pe
    FROM #r r
    CROSS APPLY (SELECT TOP (1) b.tol_seg, b.cz, b.pe FROM #pb b WHERE b.desde <= r.event_time ORDER BY b.desde DESC) p;

    -- ---------------- Clasificacion (como sp_vx_resumen_estados) ----------------
    -- ciclo: global, desde c0 (s0 abre siempre un ciclo); solo una intervencion que reinicia el ciclo abre uno nuevo
    CREATE TABLE #c (
        event_time      DATETIME2(3) NOT NULL PRIMARY KEY,
        fin             DATETIME2(3) NULL,
        ciclo           INT NOT NULL,
        sin_dato        BIT NOT NULL,
        marca           BIT NOT NULL,
        reg_enc         INT NOT NULL,
        reg_enc_marca   INT NOT NULL,
        en_evento       BIT NOT NULL,
        segmento        VARCHAR(15) NULL,
        regla           VARCHAR(60) NULL,
        hueco           BIT NOT NULL DEFAULT 0
    );

    WITH a0 AS (
        SELECT event_time, corriente, estado, marca, tol_seg, cz, pe,
               LEAD(event_time) OVER (ORDER BY event_time) AS fin,
               LAG(event_time)  OVER (ORDER BY event_time) AS anterior
        FROM #r
    ), b AS (
        SELECT event_time, marca, tol_seg, pe, fin,
               CASE WHEN corriente IS NULL AND estado IS NULL THEN 1 ELSE 0 END AS sin_dato,
               CASE WHEN corriente IS NOT NULL THEN CASE WHEN corriente > cz THEN 1 ELSE 0 END
                    WHEN estado IS NOT NULL    THEN CASE WHEN estado = 0 THEN 0 ELSE 1 END
                    ELSE 0 END AS encendido,
               -- una intervencion que reinicia el ciclo se cerro entre el registro anterior y este
               CASE WHEN EXISTS (SELECT 1 FROM #man m
                                 WHERE m.corte IS NOT NULL AND m.corte <= event_time
                                   AND m.corte > ISNULL(anterior, event_time))
                    THEN 1 ELSE 0 END AS ciclo_nuevo
        FROM a0
    ), k AS (
        SELECT *, @c0 + SUM(ciclo_nuevo) OVER (ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS ciclo
        FROM b
    ), n AS (
        SELECT *,
               SUM(CAST(encendido AS INT)) OVER (PARTITION BY ciclo ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS reg_enc,
               SUM(CASE WHEN encendido = 1 AND marca = 1 THEN 1 ELSE 0 END)
                   OVER (PARTITION BY ciclo ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS reg_enc_marca,
               SUM(CAST(marca AS INT)) OVER (PARTITION BY ciclo ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS marcas_ciclo,
               CASE WHEN DATEDIFF_BIG(SECOND, event_time, fin) > tol_seg THEN 1 ELSE 0 END AS hueco,
               CASE WHEN EXISTS (SELECT 1 FROM #man m WHERE m.ini < ISNULL(fin, event_time) AND m.fin >= event_time)
                    THEN 1 ELSE 0 END AS mant
        FROM k
    ), e AS (
        SELECT *,
               MAX(CASE WHEN reg_enc > 0 AND reg_enc_marca * 100.0 / reg_enc >= pe THEN 1 ELSE 0 END)
                   OVER (PARTITION BY ciclo ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS en_evento
        FROM n
    )
    INSERT INTO #c (event_time, fin, ciclo, sin_dato, marca, reg_enc, reg_enc_marca, en_evento, segmento, regla, hueco)
    SELECT event_time, fin, ciclo, sin_dato, marca, reg_enc, reg_enc_marca, en_evento,
           CASE WHEN mant = 1         THEN 'MANTENIMIENTO'
                WHEN hueco = 1        THEN 'SIN_SENAL'
                WHEN en_evento = 1    THEN 'EVENTO'
                WHEN encendido = 1    THEN 'ENCENDIDO'
                WHEN marcas_ciclo > 0 THEN 'EVENTO'
                ELSE 'APAGADO' END,
           CASE WHEN mant = 1         THEN '1a mantenimiento registrado'
                WHEN hueco = 1        THEN '1 sin senal'
                WHEN en_evento = 1    THEN '3 ciclo en estado de evento'
                WHEN encendido = 1    THEN '4a corriente > 0'
                WHEN marcas_ciclo > 0 THEN '4b corriente 0 con marca previa'
                ELSE '4c corriente 0 sin marcas' END,
           hueco
    FROM e;

    -- Un hueco dentro de una interrupcion de energia o de red se rotula con su clase
    UPDATE c SET regla = LEFT(N'1 sin senal: ' + q.clase, 60)
    FROM #c c
    CROSS APPLY (SELECT TOP (1) i.clase
                 FROM dbo.InterrupcionesEnergiaRed i
                 WHERE i.inicio <= c.fin AND ISNULL(i.fin, '9999-12-31') >= c.event_time
                   AND ((i.alcance = 'PLANTA' AND i.planta_id = @planta_id)
                        OR EXISTS (SELECT 1 FROM #ub u WHERE (i.caja_id = u.caja_id) OR (i.linea_id = u.linea_id AND i.alcance = 'LINEA')
                                                         OR (i.nodo_num = u.nodo_num)))
                 ORDER BY i.inicio) q
    WHERE c.segmento = 'SIN_SENAL';

    -- bloque: como #t de sp_vx_resumen_estados (cambia con el segmento o el
    -- ciclo), global desde b0. tramo: cambia tambien con la regla.
    CREATE TABLE #b (
        event_time DATETIME2(3) NOT NULL PRIMARY KEY,
        fin        DATETIME2(3) NULL,
        bloque     INT NOT NULL,
        tramo      INT NOT NULL,
        ciclo      INT NOT NULL,
        segmento   VARCHAR(15) NOT NULL,
        regla      VARCHAR(60) NOT NULL,
        marca      BIT NOT NULL
    );
    WITH s AS (
        SELECT *,
               CASE WHEN segmento = LAG(segmento) OVER (ORDER BY event_time)
                     AND ciclo = LAG(ciclo) OVER (ORDER BY event_time) THEN 0 ELSE 1 END AS cambio,
               CASE WHEN segmento = LAG(segmento) OVER (ORDER BY event_time)
                     AND ciclo = LAG(ciclo) OVER (ORDER BY event_time)
                     AND regla = LAG(regla) OVER (ORDER BY event_time) THEN 0 ELSE 1 END AS cambio_tramo
        FROM #c
    ), k AS (
        SELECT *,
               @b0 - 1 + SUM(cambio) OVER (ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS bloque,
               SUM(cambio_tramo) OVER (ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS tramo
        FROM s
    )
    INSERT INTO #b (event_time, fin, bloque, tramo, ciclo, segmento, regla, marca)
    SELECT event_time, fin, bloque, tramo, ciclo, segmento, regla, marca
    FROM k
    OPTION (MAXDOP 1);

    -- ---------------- Escritura ----------------
    -- Parcial: se reemplaza desde s0 (el ciclo c0 en adelante). Todo: el equipo entero.
    DELETE FROM dbo.EstadoRegistros WHERE equipo_id = @equipo_id AND (@parcial = 0 OR event_time >= @s0);
    DELETE FROM dbo.EstadoTramos    WHERE equipo_id = @equipo_id AND (@parcial = 0 OR inicio >= @s0);
    DELETE FROM dbo.EstadoCiclos    WHERE equipo_id = @equipo_id AND (@parcial = 0 OR ciclo >= @c0);

    INSERT INTO dbo.EstadoRegistros (equipo_id, event_time, ciclo, reg_enc, reg_enc_marca, marca, sin_dato)
    SELECT @equipo_id, event_time, ciclo, reg_enc, reg_enc_marca, marca, sin_dato
    FROM #c;

    -- El ultimo registro no tiene tramo (le falta el siguiente), como en #t
    INSERT INTO dbo.EstadoTramos (equipo_id, inicio, fin, bloque, ciclo, segmento, regla, registros, marcas)
    SELECT @equipo_id, MIN(event_time), MAX(fin), MIN(bloque), MIN(ciclo), MIN(segmento), MIN(regla),
           COUNT(*), SUM(CAST(marca AS INT))
    FROM #b
    WHERE fin IS NOT NULL
    GROUP BY tramo;

    INSERT INTO dbo.EstadoCiclos (equipo_id, ciclo, inicio, ultimo_registro, evento_desde, primera_marca)
    SELECT @equipo_id, ciclo, MIN(event_time), MAX(event_time),
           MIN(CASE WHEN en_evento = 1 THEN event_time END),
           MIN(CASE WHEN marca = 1 THEN event_time END)
    FROM #c
    GROUP BY ciclo;

    DECLARE @ultimo_segmento VARCHAR(15) = (SELECT TOP (1) segmento FROM #c ORDER BY event_time DESC);

    -- Si las mediciones cambiaron durante el recalculo (version distinta),
    -- el trigger ya dejo pendiente_desde: se conserva para la siguiente vez
    UPDATE dbo.EstadoCalculo
    SET primer_registro = @primero,
        ultimo_registro = @ultimo,
        ultimo_segmento = @ultimo_segmento,
        parametros      = @parametros,
        pendiente_desde = CASE WHEN version = @version THEN NULL ELSE pendiente_desde END,
        actualizado_en  = SYSUTCDATETIME()
    WHERE equipo_id = @equipo_id;

    COMMIT TRANSACTION;
END
GO
