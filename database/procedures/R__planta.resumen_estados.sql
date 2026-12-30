SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__planta.resumen_estados.sql  (F07, esquema v2; version de R__sp_vx_resumen_estados.sql; alimenta el Dashboard)
-- ESTADOS (numero, V107): 1 Activo, 2 Inactivo, 3 Evento, 4 Mantenimiento, 5 Sin senal.
-- ESCRITA, SIN APLICAR. Minutos por estado (ENCENDIDO / APAGADO / EVENTO / SIN_SENAL / MANTENIMIENTO) de un equipo en un periodo, calculados desde las lecturas.
-- MISMA LOGICA (registro = instante; el tiempo hasta el siguiente registro se asigna al primero; hueco > TOLERANCIA_HUECO_MIN = SIN_SENAL sin reiniciar el ciclo;
-- MANTENIMIENTO solo donde una intervencion cubre el tramo y el ciclo se reinicia con reinicia_ciclo = 1; corriente 0 = CORRIENTE_MOTOR <= CORRIENTE_CERO_MAX o, sin
-- corriente, ESTADO_MOTOR = 0; marca = variable habilitada fuera de umbral; ciclo con > PORCENTAJE_EVENTO de registros encendidos con marca = EVENTO;
-- postura ACOSTADO tambien marca). Mismos parametros, 6 resultados y columnas.
-- CAMBIOS v2: lecturas directas de red.LecturasInversor5Min por equipo_num (ya no existen Mediciones ni dbo.fn_vx_lecturas_equipo): CORRIENTE_MOTOR = corr_prom_ca * escala de
--   red.Variables; ESTADO_MOTOR = (seg_marcha > 0); varias lecturas del mismo instante (CERO doble) = MAX, como el GROUP BY viejo. Parametros: sistema.Parametros (EQUIPO con
--   ambito_id = equipo_num en texto, luego GLOBAL). Umbrales: red.Umbrales (INVERSOR, MODELO) y, sin fila, red.Variables.ajustes (JSON UMBRAL_MAX / UMBRAL_MIN / HABILITADO), por SQL
--   dinamico sobre las variables con columna_lectura. Postura: bandeja.EventosInversor tipo POSTURA. Interrupciones: red.EventosRed tipo ENERGIA (clase en la regla).
--   Intervenciones: mantenimiento.Intervenciones (DIA 3; columnas SUPUESTAS = las viejas: equipo_num, fecha_inicio, fecha_fin, reinicia_ciclo, fecha_corte_ciclo).
--   Sin lecturas con periodo dado: delega en planta.resumen_estados_sin_lecturas (@equipo_num, @equipo_codigo, @desde, @hasta, @detalle, @ciclos): NO existe aun, hay que
--   escribirla (la vieja recibe equipo_id guid).
-- FIRMA: igual (@equipo_codigo VARCHAR, periodo, @detalle, @ciclos). Sin cambios en las columnas.
-- Suma de un dia cerrado = 1.440 min: se cumple si se pide el dia completo y existe el registro siguiente (el ultimo tramo se cierra con el primer registro posterior y se
--   recorta a @hasta); el periodo siempre se recorta al rango con datos (primer / ultimo registro), igual que la vieja.
-- REVERSA: DROP PROCEDURE planta.resumen_estados;
-- ============================================================
CREATE OR ALTER PROCEDURE planta.resumen_estados
    @equipo_codigo VARCHAR(30),
    @desde         DATETIME2(3) = NULL,
    @hasta         DATETIME2(3) = NULL,
    @dias          INT          = NULL,
    @detalle       BIT          = 0,
    @ciclos        BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @equipo_num SMALLINT = (SELECT equipo_num FROM planta.Equipos WHERE codigo = @equipo_codigo AND activo = 1);
    IF @equipo_num IS NULL
    BEGIN
        RAISERROR('Equipo no encontrado.', 16, 1);
        RETURN;
    END
    DECLARE @planta_num TINYINT = (SELECT TOP (1) sc.planta_num FROM planta.Equipos e JOIN planta.Sistemas s ON s.sistema_id = e.sistema_id
                                   JOIN planta.Secciones sc ON sc.seccion_id = s.seccion_id WHERE e.equipo_num = @equipo_num);

    -- ---------------- Parametros ----------------
    DECLARE @eq_txt VARCHAR(40) = CAST(@equipo_num AS VARCHAR(40));
    IF NOT EXISTS (SELECT 1 FROM sistema.Parametros WHERE clave = 'PORCENTAJE_EVENTO' AND vigente_hasta IS NULL AND (ambito = 'GLOBAL' OR (ambito = 'EQUIPO' AND ambito_id = @eq_txt)))
       OR NOT EXISTS (SELECT 1 FROM sistema.Parametros WHERE clave = 'TOLERANCIA_HUECO_MIN' AND vigente_hasta IS NULL AND (ambito = 'GLOBAL' OR (ambito = 'EQUIPO' AND ambito_id = @eq_txt)))
       OR NOT EXISTS (SELECT 1 FROM sistema.Parametros WHERE clave = 'CORRIENTE_CERO_MAX' AND vigente_hasta IS NULL AND (ambito = 'GLOBAL' OR (ambito = 'EQUIPO' AND ambito_id = @eq_txt)))
    BEGIN
        RAISERROR('Faltan parametros del calculo (PORCENTAJE_EVENTO, TOLERANCIA_HUECO_MIN, CORRIENTE_CERO_MAX) en sistema.Parametros.', 16, 1);
        RETURN;
    END

    DECLARE @esc_corr DECIMAL(18, 6) = ISNULL((SELECT escala FROM red.Variables WHERE codigo = 'CORRIENTE_MOTOR'), 0.01);

    -- Tramos de vigencia de los tres parametros (instantes en que alguno cambio) con su valor
    CREATE TABLE #pb (desde DATETIME2(3) NOT NULL PRIMARY KEY, tol_seg INT NOT NULL, cz DECIMAL(18,6) NOT NULL, pe DECIMAL(9,4) NOT NULL);
    INSERT INTO #pb (desde, tol_seg, cz, pe)
    SELECT d.desde,
           CAST(ISNULL(TRY_CAST((SELECT TOP (1) q.valor FROM sistema.Parametros q WHERE q.clave = 'TOLERANCIA_HUECO_MIN' AND (q.ambito = 'GLOBAL' OR (q.ambito = 'EQUIPO' AND q.ambito_id = @eq_txt))
                                 AND q.vigente_desde <= d.desde AND (q.vigente_hasta IS NULL OR q.vigente_hasta > d.desde)
                                 ORDER BY CASE q.ambito WHEN 'EQUIPO' THEN 0 ELSE 1 END, q.vigente_desde DESC) AS DECIMAL(9,4)), 30) * 60 AS INT),
           ISNULL(TRY_CAST((SELECT TOP (1) q.valor FROM sistema.Parametros q WHERE q.clave = 'CORRIENTE_CERO_MAX' AND (q.ambito = 'GLOBAL' OR (q.ambito = 'EQUIPO' AND q.ambito_id = @eq_txt))
                            AND q.vigente_desde <= d.desde AND (q.vigente_hasta IS NULL OR q.vigente_hasta > d.desde)
                            ORDER BY CASE q.ambito WHEN 'EQUIPO' THEN 0 ELSE 1 END, q.vigente_desde DESC) AS DECIMAL(18,6)), 0.1),
           ISNULL(TRY_CAST((SELECT TOP (1) q.valor FROM sistema.Parametros q WHERE q.clave = 'PORCENTAJE_EVENTO' AND (q.ambito = 'GLOBAL' OR (q.ambito = 'EQUIPO' AND q.ambito_id = @eq_txt))
                            AND q.vigente_desde <= d.desde AND (q.vigente_hasta IS NULL OR q.vigente_hasta > d.desde)
                            ORDER BY CASE q.ambito WHEN 'EQUIPO' THEN 0 ELSE 1 END, q.vigente_desde DESC) AS DECIMAL(9,4)), 30)
    FROM (SELECT CAST('0001-01-01' AS DATETIME2(3)) AS desde
          UNION
          SELECT p.vigente_desde FROM sistema.Parametros p
          WHERE p.clave IN ('PORCENTAJE_EVENTO', 'TOLERANCIA_HUECO_MIN', 'CORRIENTE_CERO_MAX')
            AND (p.ambito = 'GLOBAL' OR (p.ambito = 'EQUIPO' AND p.ambito_id = @eq_txt))
            AND p.vigente_desde > '0001-01-01') d;

    -- Intervenciones de mantenimiento del equipo (DIA 3: mantenimiento.Intervenciones)
    CREATE TABLE #man (ini DATETIME2(3) NOT NULL, fin DATETIME2(3) NOT NULL, corte DATETIME2(3) NULL);
    INSERT INTO #man (ini, fin, corte)
    SELECT i.fecha_inicio, ISNULL(i.fecha_fin, i.fecha_inicio),
           CASE WHEN i.reinicia_ciclo = 1 THEN ISNULL(i.fecha_corte_ciclo, ISNULL(i.fecha_fin, i.fecha_inicio)) END
    FROM mantenimiento.Intervenciones i
    WHERE i.equipo_num = @equipo_num;

    -- Ubicacion del equipo (para rotular un hueco con su interrupcion): cajas y sistemas donde dio lecturas
    CREATE TABLE #ub (caja_num SMALLINT NULL, sistema_id SMALLINT NULL);
    INSERT INTO #ub (caja_num, sistema_id)
    SELECT DISTINCT c.caja_num, c.sistema_id
    FROM (SELECT DISTINCT li.inversor_num FROM red.LecturasInversor5Min li
          WHERE li.equipo_num = @equipo_num AND (@desde IS NULL OR li.instante >= @desde) AND (@hasta IS NULL OR li.instante < @hasta)) h
    JOIN red.Inversores iv ON iv.inversor_num = h.inversor_num
    JOIN red.Cajas c ON c.caja_num = iv.caja_num;

    -- ---------------- Periodo ----------------
    DECLARE @primero DATETIME2(3), @ultimo DATETIME2(3);
    SELECT @primero = MIN(instante), @ultimo = MAX(instante) FROM red.LecturasInversor5Min WHERE equipo_num = @equipo_num;
    CREATE TABLE #tt (event_time DATETIME2(3) NOT NULL PRIMARY KEY);
    INSERT INTO #tt (event_time) SELECT DISTINCT instante FROM red.LecturasInversor5Min WHERE equipo_num = @equipo_num;

    IF @primero IS NULL
    BEGIN
        IF @desde IS NULL AND @dias IS NOT NULL AND @hasta IS NOT NULL SET @desde = DATEADD(DAY, -@dias, @hasta);
        -- Un tipo sin inversor (tanque) no tiene estado de motor: queda sin datos, no Inactivo
        IF @desde IS NOT NULL AND @hasta IS NOT NULL AND @hasta > @desde
           AND EXISTS (SELECT 1 FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
                       WHERE e.equipo_num = @equipo_num AND t.inversores_esperados > 0)
        BEGIN
            EXEC planta.resumen_estados_sin_lecturas @equipo_num, @equipo_codigo, @desde, @hasta, @detalle, @ciclos;
            RETURN;
        END
        SELECT @equipo_codigo AS equipo_codigo, CAST(NULL AS DATETIME2(3)) AS desde, CAST(NULL AS DATETIME2(3)) AS hasta,
               CAST(NULL AS DATETIME2(3)) AS historia_desde,
               CAST(NULL AS DATETIME2(3)) AS primer_registro, CAST(NULL AS DATETIME2(3)) AS ultimo_registro,
               0.0 AS min_encendido, 0.0 AS min_apagado, 0.0 AS min_evento, 0.0 AS min_mantenimiento,
               CAST(NULL AS TINYINT) AS estado_actual, 0 AS registros_sin_corriente_ni_estado, 0.0 AS min_sin_senal;
        RETURN;
    END

    IF @hasta IS NULL OR @hasta > @ultimo SET @hasta = @ultimo;
    IF @desde IS NULL AND @dias IS NOT NULL SET @desde = DATEADD(DAY, -@dias, @hasta);
    IF @desde IS NULL OR @desde < @primero SET @desde = @primero;
    IF @desde > @hasta SET @desde = @hasta;

    DECLARE @corte_prev DATETIME2(3) = (SELECT MAX(corte) FROM #man WHERE corte IS NOT NULL AND corte <= @desde);
    DECLARE @historia DATETIME2(3) =
        ISNULL((SELECT MIN(event_time) FROM #tt WHERE @corte_prev IS NOT NULL AND event_time >= @corte_prev), @primero);
    DECLARE @siguiente DATETIME2(3) = (SELECT MIN(event_time) FROM #tt WHERE event_time > @hasta);

    DECLARE @lectura_fin DATETIME2(3) = ISNULL(@siguiente, @hasta);
    IF @ciclos = 1 AND @siguiente IS NOT NULL
    BEGIN
        DECLARE @corte_sig DATETIME2(3) = (SELECT MIN(corte) FROM #man WHERE corte IS NOT NULL AND corte > @hasta);
        DECLARE @cierre DATETIME2(3) =
            (SELECT MIN(event_time) FROM #tt WHERE @corte_sig IS NOT NULL AND event_time >= @corte_sig);
        SET @lectura_fin = ISNULL(@cierre, @ultimo);
    END

    -- ---------------- Marcas por umbral (SQL dinamico sobre las variables con columna de lectura) ----------------
    CREATE TABLE #mk (instante DATETIME2(3) NOT NULL PRIMARY KEY);
    DECLARE @vals NVARCHAR(MAX) = (SELECT STRING_AGG(CONVERT(NVARCHAR(MAX), CONCAT(N'(', va.variable_num, N', CAST(li.', QUOTENAME(va.columna_lectura), N' AS FLOAT) * ', CAST(va.escala AS NVARCHAR(40)), N')')), N', ')
                                   FROM red.Variables va
                                   JOIN sys.columns sc ON sc.object_id = OBJECT_ID(N'red.LecturasInversor5Min') AND sc.name = va.columna_lectura
                                   WHERE va.columna_lectura IS NOT NULL
                                     AND (EXISTS (SELECT 1 FROM red.Umbrales u0 WHERE u0.variable_num = va.variable_num)
                                          OR JSON_VALUE(va.ajustes, '$.UMBRAL_MAX') IS NOT NULL OR JSON_VALUE(va.ajustes, '$.UMBRAL_MIN') IS NOT NULL));
    IF @vals IS NOT NULL
    BEGIN
        DECLARE @sql NVARCHAR(MAX) = CONCAT(N'
        INSERT INTO #mk (instante)
        SELECT DISTINCT li.instante
        FROM red.LecturasInversor5Min li
        JOIN red.Inversores iv ON iv.inversor_num = li.inversor_num
        CROSS APPLY (VALUES ', @vals, N') k (variable_num, valor)
        JOIN red.Variables va ON va.variable_num = k.variable_num
        OUTER APPLY (SELECT TOP (1) uu.umbral_num, uu.umbral_min, uu.umbral_max, uu.habilitado FROM red.Umbrales uu
                     WHERE uu.variable_num = va.variable_num AND uu.vigente_desde <= li.instante AND (uu.vigente_hasta IS NULL OR uu.vigente_hasta > li.instante)
                       AND ((uu.ambito = ''INVERSOR'' AND uu.inversor_num = li.inversor_num) OR (uu.ambito = ''MODELO'' AND uu.modelo_inversor_id = iv.modelo_inversor_id))
                     ORDER BY CASE uu.ambito WHEN ''INVERSOR'' THEN 0 ELSE 1 END, uu.vigente_desde DESC) uo
        CROSS APPLY (SELECT CASE WHEN uo.umbral_num IS NOT NULL THEN uo.umbral_max ELSE TRY_CAST(JSON_VALUE(va.ajustes, ''$.UMBRAL_MAX'') AS DECIMAL(18, 6)) END AS umbral_max,
                            CASE WHEN uo.umbral_num IS NOT NULL THEN uo.umbral_min ELSE TRY_CAST(JSON_VALUE(va.ajustes, ''$.UMBRAL_MIN'') AS DECIMAL(18, 6)) END AS umbral_min,
                            CASE WHEN uo.umbral_num IS NOT NULL THEN uo.habilitado ELSE ISNULL(TRY_CAST(JSON_VALUE(va.ajustes, ''$.HABILITADO'') AS BIT), 0) END AS habilitado) u
        WHERE li.equipo_num = @eq AND li.instante >= @h AND li.instante < @f AND k.valor IS NOT NULL AND u.habilitado = 1
          AND ((u.umbral_max IS NOT NULL AND k.valor > u.umbral_max) OR (u.umbral_min IS NOT NULL AND k.valor < u.umbral_min))');
        EXEC sp_executesql @sql, N'@eq SMALLINT, @h DATETIME2(3), @f DATETIME2(3)', @eq = @equipo_num, @h = @historia, @f = @lectura_fin;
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
    CREATE NONCLUSTERED COLUMNSTORE INDEX ncci_r ON #r (event_time) WHERE marca = 0 AND marca = 1;
    INSERT INTO #r (event_time, corriente, estado, marca)
    SELECT l.instante,
           MAX(CAST(l.corr_prom_ca AS DECIMAL(18,6)) * @esc_corr),
           MAX(CASE WHEN l.seg_marcha > 0 THEN 1.0 ELSE 0.0 END),
           CASE WHEN EXISTS (SELECT 1 FROM #mk m WHERE m.instante = l.instante) THEN 1 ELSE 0 END
    FROM red.LecturasInversor5Min l
    WHERE l.equipo_num = @equipo_num AND l.instante >= @historia AND l.instante <= @lectura_fin
    GROUP BY l.instante
    OPTION (MAXDOP 1);
    -- POSTURA ACOSTADO de la baliza como fuente de EVENTO (bandeja.EventosInversor tipo POSTURA)
    UPDATE r SET marca = 1
    FROM #r r
    WHERE r.marca = 0
      AND EXISTS (SELECT 1 FROM bandeja.EventosInversor p
                  WHERE p.tipo = 'POSTURA' AND p.equipo_num = @equipo_num AND p.postura = 'ACOSTADO'
                    AND p.instante <= r.event_time AND (p.fin IS NULL OR p.fin > r.event_time));
    UPDATE r SET tol_seg = p.tol_seg, cz = p.cz, pe = p.pe
    FROM #r r
    CROSS APPLY (SELECT TOP (1) b.tol_seg, b.cz, b.pe FROM #pb b WHERE b.desde <= r.event_time ORDER BY b.desde DESC) p;

    -- ---------------- Clasificacion ----------------
    CREATE TABLE #c (
        event_time      DATETIME2(3) NOT NULL PRIMARY KEY,
        fin             DATETIME2(3) NULL,
        ciclo           INT NOT NULL,
        encendido       BIT NOT NULL,
        sin_dato        BIT NOT NULL,
        marca           BIT NOT NULL,
        hueco           BIT NOT NULL,
        reg_enc         INT NOT NULL,
        reg_enc_marca   INT NOT NULL,
        marcas_ciclo    INT NOT NULL,
        en_evento       BIT NOT NULL,
        segmento        TINYINT NULL,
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
               CASE WHEN EXISTS (SELECT 1 FROM #man m WHERE m.ini < ISNULL(k.fin, k.event_time) AND m.fin >= k.event_time)
                    THEN 1 ELSE 0 END AS mant
        FROM k
    ), e AS (
        SELECT *,
               MAX(CASE WHEN reg_enc > 0 AND reg_enc_marca * 100.0 / reg_enc >= pe THEN 1 ELSE 0 END)
                   OVER (PARTITION BY ciclo ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS en_evento
        FROM n
    )
    INSERT INTO #c (event_time, fin, ciclo, encendido, sin_dato, marca, hueco, reg_enc, reg_enc_marca, marcas_ciclo, en_evento, segmento, regla)
    SELECT event_time, fin, ciclo, encendido, sin_dato, marca, hueco, reg_enc, reg_enc_marca, marcas_ciclo, en_evento,
           CASE WHEN mant = 1         THEN 4
                WHEN hueco = 1        THEN 5
                WHEN en_evento = 1    THEN 3
                WHEN encendido = 1    THEN 1
                WHEN marcas_ciclo > 0 THEN 3
                ELSE 2 END,
           CASE WHEN mant = 1         THEN '1a mantenimiento registrado'
                WHEN hueco = 1        THEN '1 sin senal'
                WHEN en_evento = 1    THEN '3 ciclo en estado de evento'
                WHEN encendido = 1    THEN '4a corriente > 0'
                WHEN marcas_ciclo > 0 THEN '4b corriente 0 con marca previa'
                ELSE '4c corriente 0 sin marcas' END
    FROM e;

    -- Un hueco dentro de una interrupcion de energia o de red se rotula con su clase (red.EventosRed)
    UPDATE c SET regla = LEFT(N'1 sin senal: ' + q.clase, 60)
    FROM #c c
    CROSS APPLY (SELECT TOP (1) i.clase
                 FROM red.EventosRed i
                 WHERE i.tipo = 'ENERGIA' AND i.clase IS NOT NULL AND i.inicio <= c.fin AND ISNULL(i.fin, '9999-12-31') >= c.event_time
                   AND ((i.alcance = 'PLANTA' AND i.planta_num = @planta_num)
                        OR EXISTS (SELECT 1 FROM #ub u WHERE i.caja_num = u.caja_num OR (i.alcance = 'SISTEMA' AND i.sistema_id = u.sistema_id)))
                 ORDER BY i.inicio) q
    WHERE c.segmento = 5 AND c.regla = '1 sin senal';

    CREATE TABLE #t (
        bloque     INT NOT NULL,
        event_time DATETIME2(3) NOT NULL,
        fin        DATETIME2(3) NOT NULL,
        a          DATETIME2(3) NOT NULL,
        b          DATETIME2(3) NOT NULL,
        en_periodo BIT NOT NULL,
        segmento   TINYINT NOT NULL,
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
        ISNULL(SUM(CASE WHEN segmento = 1     THEN DATEDIFF_BIG(SECOND, a, b) END), 0) / 60.0 AS min_encendido,
        ISNULL(SUM(CASE WHEN segmento = 2       THEN DATEDIFF_BIG(SECOND, a, b) END), 0) / 60.0 AS min_apagado,
        ISNULL(SUM(CASE WHEN segmento = 3        THEN DATEDIFF_BIG(SECOND, a, b) END), 0) / 60.0 AS min_evento,
        ISNULL(SUM(CASE WHEN segmento = 4 THEN DATEDIFF_BIG(SECOND, a, b) END), 0) / 60.0 AS min_mantenimiento,
        (SELECT TOP 1 segmento FROM #c WHERE event_time <= @hasta ORDER BY event_time DESC) AS estado_actual,
        (SELECT COUNT(*) FROM #c WHERE sin_dato = 1 AND event_time >= @desde AND event_time <= @hasta) AS registros_sin_corriente_ni_estado,
        ISNULL(SUM(CASE WHEN segmento = 5     THEN DATEDIFF_BIG(SECOND, a, b) END), 0) / 60.0 AS min_sin_senal
    FROM #t
    WHERE en_periodo = 1;

    -- ---------------- 2) Ciclos que tocan el periodo ----------------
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

    -- ---------------- 3) Mantenimientos en el periodo ----------------
    SELECT event_time AS inicio, fin,
           DATEDIFF_BIG(SECOND, event_time, fin) / 60.0 AS duracion_min
    FROM #c
    WHERE segmento = 4 AND fin > @desde AND event_time < @hasta
    ORDER BY event_time;

    -- ---------------- 4) Bloques (opcional) ----------------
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
    IF @ciclos = 1
    BEGIN
        DECLARE @ciclo_min INT, @ciclo_max INT;
        SELECT @ciclo_min = MIN(ciclo), @ciclo_max = MAX(ciclo) FROM #t WHERE en_periodo = 1;

        SELECT ciclo,
               MIN(event_time)                        AS inicio,
               MAX(fin)                               AS fin,
               CAST(CASE WHEN EXISTS (SELECT 1 FROM #c x WHERE x.ciclo > #t.ciclo) THEN 1 ELSE 0 END AS BIT) AS completo,
               ISNULL(SUM(CASE WHEN segmento = 1     THEN DATEDIFF_BIG(SECOND, event_time, fin) END), 0) / 60.0 AS min_encendido,
               ISNULL(SUM(CASE WHEN segmento = 2       THEN DATEDIFF_BIG(SECOND, event_time, fin) END), 0) / 60.0 AS min_apagado,
               ISNULL(SUM(CASE WHEN segmento = 3        THEN DATEDIFF_BIG(SECOND, event_time, fin) END), 0) / 60.0 AS min_evento,
               ISNULL(SUM(CASE WHEN segmento = 4 THEN DATEDIFF_BIG(SECOND, event_time, fin) END), 0) / 60.0 AS min_mantenimiento,
               ISNULL(SUM(CASE WHEN segmento = 5     THEN DATEDIFF_BIG(SECOND, event_time, fin) END), 0) / 60.0 AS min_sin_senal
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
