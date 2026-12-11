SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_resumen_estados.sql
-- SP: Minutos por estado (ENCENDIDO / APAGADO / EVENTO / SIN_SENAL / MANTENIMIENTO)
-- de un equipo en un periodo, calculados desde las lecturas del CERO (dbo.Mediciones del piloto y la tabla ancha
-- dbo.LecturasInversor5min, via dbo.fn_vx_lecturas_equipo).
-- Re-ejecutable (CREATE OR ALTER). Solo lectura.
--
-- Reglas (parametros con dbo.fn_vx_parametro y umbrales con dbo.fn_vx_umbral, evaluados en el instante de cada registro;
-- ver database/scripts/05_parametros_calculo_estados.sql):
--   - REGISTRO: filas del equipo con el mismo event_time. Hora de referencia: siempre event_time.
--   - El tiempo entre un registro y el siguiente se asigna al primero.
--   - [S2] Hueco > TOLERANCIA_HUECO_MIN entre registros consecutivos: SIN_SENAL (ya no MANTENIMIENTO); NO reinicia el
--     ciclo. Dentro de una InterrupcionesEnergiaRed la regla lo rotula con su clase. Huecos menores conservan la regla del
--     registro anterior.
--   - [S2] MANTENIMIENTO solo donde una IntervencionesMantenimiento del equipo cubre el tramo; el ciclo se reinicia (el
--     siguiente registro abre uno nuevo) cuando una intervencion con reinicia_ciclo = 1 se cerro entre dos registros.
--   - Corriente 0: CORRIENTE_MOTOR <= CORRIENTE_CERO_MAX; sin lectura de corriente, ESTADO_MOTOR = 0. Sin ninguna de las
--     dos: se reporta y se trata como corriente 0.
--   - Marca de evento: alguna variable habilitada fuera de su umbral (UMBRAL_MAX / UMBRAL_MIN).
--   - Ciclo en estado de evento (registros encendidos con marca / registros encendidos > PORCENTAJE_EVENTO, desde ese
--     registro hasta el fin del ciclo): EVENTO.
--   - Si no: corriente > 0 -> ENCENDIDO; corriente 0 con alguna marca desde el inicio del ciclo -> EVENTO; si no -> APAGADO.
--
-- [V044] Equipo sin ninguna lectura con periodo dado: se delega en sp_vx_resumen_estados_sin_lecturas (apagado + mantenimiento registrado).
-- Parametros: @equipo_codigo y el periodo con @desde/@hasta, o con @dias (hasta = ultimo registro del equipo, desde = hasta -
-- @dias). El periodo se recorta siempre al rango con datos. @detalle = 1 agrega los bloques del periodo. @ciclos = 1 agrega
-- los ciclos completos que toca el periodo.
--
-- Resultados (se conservan las columnas; [S2] se agrega min_sin_senal al final de 1 y 5):
--   1) Resumen: periodo, primer y ultimo registro, minutos por segmento, estado actual, registros sin corriente ni estado,
--      min_sin_senal.
--   2) Ciclos que tocan el periodo: contadores, porcentaje y estado de evento.
--   3) Mantenimientos del periodo (inicio, fin, duracion): tramos MANTENIMIENTO (ya no son los huecos).
--   4) Solo con @detalle = 1: bloques consecutivos con su segmento y la regla.
--   5) Solo con @ciclos = 1: ciclos completos que tocan el periodo (completo = lo cierra un ciclo posterior) y minutos por
--      segmento de todo el ciclo (+ min_sin_senal).
--   6) Solo con @ciclos = 1: bloques de esos ciclos completos.
-- ============================================================

SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE dbo.sp_vx_resumen_estados
    @equipo_codigo VARCHAR(30),
    @desde         DATETIME2(3) = NULL,
    @hasta         DATETIME2(3) = NULL,
    @dias          INT          = NULL,
    @detalle       BIT          = 0,
    @ciclos        BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @equipo_id UNIQUEIDENTIFIER =
        (SELECT equipo_id FROM dbo.EquiposCero WHERE codigo = @equipo_codigo AND activo = 1);
    DECLARE @equipo_num SMALLINT, @planta_id UNIQUEIDENTIFIER;
    SELECT @equipo_num = equipo_num, @planta_id = planta_id FROM dbo.Equipos WHERE equipo_id = @equipo_id;
    IF @equipo_id IS NULL OR @equipo_num IS NULL
    BEGIN
        RAISERROR('Equipo no encontrado.', 16, 1);
        RETURN;
    END

    -- ---------------- Parametros ----------------
    DECLARE @eq_txt VARCHAR(40) = CAST(@equipo_num AS VARCHAR(40));
    IF dbo.fn_vx_parametro('PORCENTAJE_EVENTO', 'EQUIPO', @eq_txt, NULL) IS NULL
       OR dbo.fn_vx_parametro('TOLERANCIA_HUECO_MIN', 'EQUIPO', @eq_txt, NULL) IS NULL
       OR dbo.fn_vx_parametro('CORRIENTE_CERO_MAX', 'EQUIPO', @eq_txt, NULL) IS NULL
    BEGIN
        RAISERROR('Faltan parametros del calculo. Ejecute database/scripts/05_parametros_calculo_estados.sql.', 16, 1);
        RETURN;
    END

    DECLARE @var_corriente UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'CORRIENTE_MOTOR');
    DECLARE @var_estado    UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'ESTADO_MOTOR');

    -- Variables con umbral (general o por modelo / inversor)
    CREATE TABLE #uv (variable_id UNIQUEIDENTIFIER PRIMARY KEY);
    INSERT INTO #uv (variable_id)
    SELECT variable_id FROM dbo.ConfiguracionVariables WHERE clave IN ('UMBRAL_MIN', 'UMBRAL_MAX')
    UNION
    SELECT variable_id FROM dbo.UmbralesInversor;

    -- Tramos de vigencia de los tres parametros (instantes en que alguno cambio) con su valor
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

    -- Intervenciones de mantenimiento del equipo
    CREATE TABLE #man (ini DATETIME2(3) NOT NULL, fin DATETIME2(3) NOT NULL, corte DATETIME2(3) NULL);
    INSERT INTO #man (ini, fin, corte)
    SELECT i.fecha_inicio, ISNULL(i.fecha_fin, i.fecha_inicio),
           CASE WHEN i.reinicia_ciclo = 1 THEN ISNULL(i.fecha_corte_ciclo, ISNULL(i.fecha_fin, i.fecha_inicio)) END
    FROM dbo.IntervencionesMantenimiento i
    WHERE i.equipo_id = @equipo_id;

    -- Ubicacion del equipo (para rotular un hueco con su interrupcion)
    CREATE TABLE #ub (caja_id UNIQUEIDENTIFIER NULL, linea_id UNIQUEIDENTIFIER NULL, nodo_num SMALLINT NULL);
    INSERT INTO #ub (caja_id, linea_id, nodo_num)
    SELECT DISTINCT c.caja_id, c.linea_id, n.nodo_num
    FROM (SELECT DISTINCT li.toma_num                      -- [V038] por SONDA: tomas donde el equipo dio lecturas atribuidas
          FROM dbo.Equipos q JOIN dbo.LecturasInversor5min li ON li.equipo_num = q.equipo_num
          WHERE q.equipo_id = @equipo_id AND (@desde IS NULL OR li.instante >= @desde) AND (@hasta IS NULL OR li.instante < @hasta)) h
    JOIN dbo.Tomas t ON t.toma_num = h.toma_num
    JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
    LEFT JOIN dbo.AsignacionNodoCaja a ON a.caja_id = c.caja_id
    LEFT JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id;

    -- ---------------- Periodo ----------------
    -- Tiempos de registro de CORRIENTE_MOTOR y ESTADO_MOTOR (las variables que deciden el estado)
    CREATE TABLE #tt (event_time DATETIME2(3) NOT NULL PRIMARY KEY);
    INSERT INTO #tt (event_time)
    SELECT DISTINCT event_time
    FROM dbo.fn_vx_lecturas_equipo(@equipo_id, '0001-01-01', '9999-12-31')
    WHERE variable_id IN (@var_corriente, @var_estado);

    DECLARE @primero DATETIME2(3), @ultimo DATETIME2(3);
    SELECT @primero = MIN(event_time), @ultimo = MAX(event_time) FROM #tt;

    IF @primero IS NULL
    BEGIN
        -- [V044] Sin lecturas pero con periodo: apagado todo el periodo, salvo el mantenimiento registrado (sp_vx_resumen_estados_sin_lecturas)
        IF @desde IS NULL AND @dias IS NOT NULL AND @hasta IS NOT NULL SET @desde = DATEADD(DAY, -@dias, @hasta);
        IF @desde IS NOT NULL AND @hasta IS NOT NULL AND @hasta > @desde
        BEGIN
            EXEC dbo.sp_vx_resumen_estados_sin_lecturas @equipo_id, @equipo_codigo, @desde, @hasta, @detalle, @ciclos;
            RETURN;
        END
        -- Sin registros: periodo vacio, minutos en cero
        SELECT @equipo_codigo AS equipo_codigo, CAST(NULL AS DATETIME2(3)) AS desde, CAST(NULL AS DATETIME2(3)) AS hasta,
               CAST(NULL AS DATETIME2(3)) AS historia_desde,
               CAST(NULL AS DATETIME2(3)) AS primer_registro, CAST(NULL AS DATETIME2(3)) AS ultimo_registro,
               0.0 AS min_encendido, 0.0 AS min_apagado, 0.0 AS min_evento, 0.0 AS min_mantenimiento,
               CAST(NULL AS VARCHAR(15)) AS estado_actual, 0 AS registros_sin_corriente_ni_estado, 0.0 AS min_sin_senal;
        RETURN;
    END

    -- El periodo nunca pasa del ultimo registro: despues no hay datos que clasificar
    IF @hasta IS NULL OR @hasta > @ultimo SET @hasta = @ultimo;
    IF @desde IS NULL AND @dias IS NOT NULL SET @desde = DATEADD(DAY, -@dias, @hasta);
    IF @desde IS NULL OR @desde < @primero SET @desde = @primero;
    -- Periodo sin datos (empieza despues del ultimo registro): minutos en cero
    IF @desde > @hasta SET @desde = @hasta;

    -- Historia: desde el primer registro del ciclo que contiene @desde (el ciclo se reinicia con una intervencion
    -- con reinicia_ciclo = 1), o desde el primer registro del equipo si no hubo ninguna
    DECLARE @corte_prev DATETIME2(3) = (SELECT MAX(corte) FROM #man WHERE corte IS NOT NULL AND corte <= @desde);
    DECLARE @historia DATETIME2(3) =
        ISNULL((SELECT MIN(event_time) FROM #tt WHERE @corte_prev IS NOT NULL AND event_time >= @corte_prev), @primero);

    -- El primer registro posterior a @hasta cierra el ultimo tramo
    DECLARE @siguiente DATETIME2(3) = (SELECT MIN(event_time) FROM #tt WHERE event_time > @hasta);

    -- Con @ciclos = 1 la lectura sigue hasta el cierre del ciclo que contiene @hasta: el primer registro tras la
    -- siguiente intervencion que reinicia el ciclo. Sin ella, el ciclo sigue en curso: hasta el ultimo registro.
    DECLARE @lectura_fin DATETIME2(3) = ISNULL(@siguiente, @hasta);
    IF @ciclos = 1 AND @siguiente IS NOT NULL
    BEGIN
        DECLARE @corte_sig DATETIME2(3) = (SELECT MIN(corte) FROM #man WHERE corte IS NOT NULL AND corte > @hasta);
        DECLARE @cierre DATETIME2(3) =
            (SELECT MIN(event_time) FROM #tt WHERE @corte_sig IS NOT NULL AND event_time >= @corte_sig);
        SET @lectura_fin = ISNULL(@cierre, @ultimo);
    END

    -- ---------------- Registros ----------------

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
    FROM dbo.fn_vx_lecturas_equipo(@equipo_id, @historia, @lectura_fin) l
    OUTER APPLY (SELECT x.habilitado, x.umbral_min, x.umbral_max
                 FROM #uv uv
                 CROSS APPLY dbo.fn_vx_umbral(l.inversor_id, uv.variable_id, l.event_time) x
                 WHERE uv.variable_id = l.variable_id) u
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

    -- ---------------- Clasificacion ----------------
    CREATE TABLE #c (
        event_time      DATETIME2(3) NOT NULL PRIMARY KEY,
        fin             DATETIME2(3) NULL,     -- siguiente registro
        ciclo           INT NOT NULL,
        encendido       BIT NOT NULL,
        sin_dato        BIT NOT NULL,
        marca           BIT NOT NULL,
        hueco           BIT NOT NULL,          -- el tramo hasta el siguiente es SIN_SENAL
        reg_enc         INT NOT NULL,
        reg_enc_marca   INT NOT NULL,
        marcas_ciclo    INT NOT NULL,
        en_evento       BIT NOT NULL,
        segmento        VARCHAR(15) NULL,
        regla           VARCHAR(60) NULL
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
        SELECT *, 1 + SUM(ciclo_nuevo) OVER (ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS ciclo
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
               -- sticky: once over the percentage, the rest of the cycle is in event state
               MAX(CASE WHEN reg_enc > 0 AND reg_enc_marca * 100.0 / reg_enc >= pe THEN 1 ELSE 0 END)
                   OVER (PARTITION BY ciclo ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS en_evento
        FROM n
    )
    INSERT INTO #c (event_time, fin, ciclo, encendido, sin_dato, marca, hueco, reg_enc, reg_enc_marca, marcas_ciclo, en_evento, segmento, regla)
    SELECT event_time, fin, ciclo, encendido, sin_dato, marca, hueco, reg_enc, reg_enc_marca, marcas_ciclo, en_evento,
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
                ELSE '4c corriente 0 sin marcas' END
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
    WHERE c.segmento = 'SIN_SENAL' AND c.regla = '1 sin senal';

    -- Tramo de cada registro recortado al periodo (a, b). bloque: numero de la
    -- racha de registros consecutivos con el mismo segmento y ciclo (cambia
    -- cuando cambia alguno); la clave (bloque, event_time) deja #t ordenada
    -- por bloque, asi los bloques de los resultados 4 y 6 se agrupan sin
    -- ordenar ni pedir memoria. Con @ciclos = 1 tambien guarda los registros
    -- de los ciclos completos fuera del periodo (en_periodo = 0): #c ya va
    -- del inicio del primer ciclo al cierre del ultimo.
    CREATE TABLE #t (
        bloque     INT NOT NULL,
        event_time DATETIME2(3) NOT NULL,
        fin        DATETIME2(3) NOT NULL,
        a          DATETIME2(3) NOT NULL,
        b          DATETIME2(3) NOT NULL,
        en_periodo BIT NOT NULL,
        segmento   VARCHAR(15) NOT NULL,
        regla      VARCHAR(60) NOT NULL,
        ciclo      INT NOT NULL,
        marca      BIT NOT NULL,
        PRIMARY KEY (bloque, event_time)
    );
    WITH s AS (
        SELECT *, CASE WHEN segmento = LAG(segmento) OVER (ORDER BY event_time)
                        AND ciclo = LAG(ciclo) OVER (ORDER BY event_time) THEN 0 ELSE 1 END AS cambio
        FROM #c
    ), k AS (
        SELECT *, SUM(cambio) OVER (ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS bloque
        FROM s
    )
    INSERT INTO #t (bloque, event_time, fin, a, b, en_periodo, segmento, regla, ciclo, marca)
    SELECT bloque, event_time, fin,
           CASE WHEN event_time < @desde THEN @desde ELSE event_time END,
           CASE WHEN fin > @hasta THEN @hasta ELSE fin END,
           CASE WHEN fin > @desde AND event_time < @hasta THEN 1 ELSE 0 END,
           segmento, regla, ciclo, marca
    FROM k
    WHERE fin IS NOT NULL AND (@ciclos = 1 OR (fin > @desde AND event_time < @hasta))
    OPTION (MAXDOP 1, RECOMPILE);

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
        (SELECT TOP 1 segmento FROM #c WHERE event_time <= @hasta ORDER BY event_time DESC) AS estado_actual,
        (SELECT COUNT(*) FROM #c WHERE sin_dato = 1 AND event_time >= @desde AND event_time <= @hasta) AS registros_sin_corriente_ni_estado,
        ISNULL(SUM(CASE WHEN segmento = 'SIN_SENAL'     THEN DATEDIFF_BIG(SECOND, a, b) END), 0) / 60.0 AS min_sin_senal
    FROM #t
    WHERE en_periodo = 1;

    -- ---------------- 2) Ciclos que tocan el periodo ----------------
    -- Contadores al final del periodo (sin el registro posterior a @hasta).
    -- ciclo: numero dentro de esta consulta; lo identifica su inicio.
    SELECT
        c.ciclo,
        MIN(c.event_time)                                   AS inicio,
        MAX(c.event_time)                                   AS ultimo_registro,
        MAX(c.reg_enc)                                      AS registros_encendido,
        MAX(c.reg_enc_marca)                                AS registros_encendido_con_evento,
        CAST(CASE WHEN MAX(c.reg_enc) > 0
                  THEN MAX(c.reg_enc_marca) * 100.0 / MAX(c.reg_enc) END AS DECIMAL(9,4)) AS porcentaje,
        CAST(MAX(CAST(c.en_evento AS INT)) AS BIT)          AS estado_evento,
        MIN(CASE WHEN c.en_evento = 1 THEN c.event_time END) AS estado_evento_desde,
        MIN(CASE WHEN c.marca = 1 THEN c.event_time END)    AS primera_marca
    FROM #c c
    WHERE c.ciclo IN (SELECT DISTINCT ciclo FROM #t WHERE en_periodo = 1)
      AND c.event_time <= @hasta
    GROUP BY c.ciclo
    ORDER BY c.ciclo;

    -- ---------------- 3) Mantenimientos en el periodo (tramos MANTENIMIENTO) ----------------
    SELECT event_time AS inicio, fin,
           DATEDIFF_BIG(SECOND, event_time, fin) / 60.0 AS duracion_min
    FROM #c
    WHERE segmento = 'MANTENIMIENTO' AND fin > @desde AND event_time < @hasta
    ORDER BY event_time;

    -- ---------------- 4) Bloques (opcional) ----------------
    -- Registros consecutivos con el mismo segmento, recortados al periodo.
    -- regla: la que decidio el bloque (dos si cambio dentro de el, p. ej.
    -- EVENTO por 4b y luego por estado de evento). marcas: registros del
    -- bloque con marca de evento.
    IF @detalle = 1
    BEGIN
        SELECT MIN(a) AS inicio, MAX(b) AS fin, MIN(segmento) AS segmento,
               CASE WHEN MIN(regla) = MAX(regla) THEN MIN(regla)
                    ELSE CONCAT(MIN(regla), ' / ', MAX(regla)) END AS regla,
               SUM(DATEDIFF_BIG(SECOND, a, b)) / 60.0 AS minutos,
               SUM(CAST(marca AS INT)) AS marcas,
               MIN(ciclo) AS ciclo
        FROM #t
        WHERE en_periodo = 1
        GROUP BY bloque
        ORDER BY bloque
        OPTION (MAXDOP 1, ORDER GROUP);
    END

    -- ---------------- 5) y 6) Ciclos completos (opcional) ----------------
    -- Los ciclos con algun tramo en el periodo, enteros (son consecutivos).
    IF @ciclos = 1
    BEGIN
        DECLARE @ciclo_min INT, @ciclo_max INT;
        SELECT @ciclo_min = MIN(ciclo), @ciclo_max = MAX(ciclo) FROM #t WHERE en_periodo = 1;

        -- fin: el registro que cierra el mantenimiento final, o el ultimo
        -- registro del ciclo si sigue en curso
        SELECT ciclo,
               MIN(event_time)                        AS inicio,
               MAX(fin)                               AS fin,
               CAST(CASE WHEN EXISTS (SELECT 1 FROM #c x WHERE x.ciclo > #t.ciclo) THEN 1 ELSE 0 END AS BIT) AS completo,
               ISNULL(SUM(CASE WHEN segmento = 'ENCENDIDO'     THEN DATEDIFF_BIG(SECOND, event_time, fin) END), 0) / 60.0 AS min_encendido,
               ISNULL(SUM(CASE WHEN segmento = 'APAGADO'       THEN DATEDIFF_BIG(SECOND, event_time, fin) END), 0) / 60.0 AS min_apagado,
               ISNULL(SUM(CASE WHEN segmento = 'EVENTO'        THEN DATEDIFF_BIG(SECOND, event_time, fin) END), 0) / 60.0 AS min_evento,
               ISNULL(SUM(CASE WHEN segmento = 'MANTENIMIENTO' THEN DATEDIFF_BIG(SECOND, event_time, fin) END), 0) / 60.0 AS min_mantenimiento,
               ISNULL(SUM(CASE WHEN segmento = 'SIN_SENAL'     THEN DATEDIFF_BIG(SECOND, event_time, fin) END), 0) / 60.0 AS min_sin_senal
        FROM #t
        WHERE ciclo BETWEEN @ciclo_min AND @ciclo_max
        GROUP BY ciclo
        ORDER BY ciclo
        OPTION (MAXDOP 1);

        SELECT MIN(event_time) AS inicio, MAX(fin) AS fin, MIN(segmento) AS segmento, MIN(ciclo) AS ciclo,
               CASE WHEN MIN(regla) = MAX(regla) THEN MIN(regla)
                    ELSE CONCAT(MIN(regla), ' / ', MAX(regla)) END AS regla,
               SUM(CAST(marca AS INT)) AS marcas
        FROM #t
        WHERE ciclo BETWEEN @ciclo_min AND @ciclo_max
        GROUP BY bloque
        ORDER BY bloque
        OPTION (MAXDOP 1, ORDER GROUP);
    END
END
GO
