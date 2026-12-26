SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__planta.recalcular_estados_equipo.sql  (F07, esquema v2)
-- ESCRITA, SIN APLICAR. Calculo INCREMENTAL de estados de UN equipo, solo del MES ABIERTO. Re-ejecutable.
-- QUE HACE: llena planta.BloquesEstado clase 'T' (tramos, con reg_enc / reg_enc_marca / marca = acumulados y estado de evento del ciclo al cerrar
--   el tramo) y planta.Equipos.calculo_ultimo / calculo_pendiente_desde. No escribe filas por lectura ni mantenimiento.CiclosMotor.
--   Un tramo cubre los registros de [inicio, fin); fin = instante de la lectura siguiente (la ultima lectura no tiene tramo).
--   Todo tramo se parte en cada primero de mes a las 00:00: una lectura atrasada nunca necesita releer un mes cerrado.
-- REGLA DE CLASIFICACION: la de planta.resumen_estados (R__planta.resumen_estados.sql). Al cambiarla alli, cambiarla aqui.
-- MES CERRADO: @piso = primer dia del mes siguiente al ultimo retencion.ArchivosMensuales tipo COMPILACION de la planta (sin ninguno: primera lectura).
--   No se borra ni inserta un tramo con inicio < @piso, salvo anadir despues del ultimo cuando ya tiene acumulados y quedo atrasado.
-- DESDE DONDE: @t0 = fin del ultimo tramo (anadir); con cambio atrasado, el inicio del tramo que lo contiene; sin tramos con acumulados, @piso.
--   Se lee desde la ultima lectura anterior a @t0 (no vuelve a sumar). Solo al arrancar sin tramos con acumulados se toma la semilla de la
--   ultima fila 'R' anterior a @piso (datos del calculo anterior).
-- REQUISITOS: V102, planta.BloquesEstado, mantenimiento.Intervenciones, retencion.ArchivosMensuales, red.LecturasInversor5Min,
--   red.Variables, red.Umbrales, sistema.Parametros, bandeja.EventosInversor, red.EventosRed.
-- Concurrencia: un recalculo a la vez por equipo (sp_getapplock vx_estados_<equipo_num>).
-- REVERSA: DROP PROCEDURE planta.recalcular_estados_equipo;
-- ============================================================
CREATE OR ALTER PROCEDURE planta.recalcular_estados_equipo
    @equipo_num   SMALLINT,
    @desde_cambio DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    -- Opciones que piden los indices filtrados de BloquesEstado
    SET ANSI_WARNINGS ON;
    SET ARITHABORT ON;
    SET CONCAT_NULL_YIELDS_NULL ON;
    SET ANSI_PADDING ON;
    SET NUMERIC_ROUNDABORT OFF;

    IF NOT EXISTS (SELECT 1 FROM planta.Equipos WHERE equipo_num = @equipo_num)
    BEGIN
        RAISERROR('Equipo no encontrado.', 16, 1);
        RETURN;
    END

    DECLARE @eq_txt VARCHAR(40) = CAST(@equipo_num AS VARCHAR(40));
    IF NOT EXISTS (SELECT 1 FROM sistema.Parametros WHERE clave = 'PORCENTAJE_EVENTO' AND vigente_hasta IS NULL AND (ambito = 'GLOBAL' OR (ambito = 'EQUIPO' AND ambito_id = @eq_txt)))
       OR NOT EXISTS (SELECT 1 FROM sistema.Parametros WHERE clave = 'TOLERANCIA_HUECO_MIN' AND vigente_hasta IS NULL AND (ambito = 'GLOBAL' OR (ambito = 'EQUIPO' AND ambito_id = @eq_txt)))
       OR NOT EXISTS (SELECT 1 FROM sistema.Parametros WHERE clave = 'CORRIENTE_CERO_MAX' AND vigente_hasta IS NULL AND (ambito = 'GLOBAL' OR (ambito = 'EQUIPO' AND ambito_id = @eq_txt)))
    BEGIN
        RAISERROR('Faltan parametros del calculo (PORCENTAJE_EVENTO, TOLERANCIA_HUECO_MIN, CORRIENTE_CERO_MAX) en sistema.Parametros.', 16, 1);
        RETURN;
    END

    DECLARE @recurso NVARCHAR(255) = CONCAT(N'vx_estados_', @equipo_num);
    DECLARE @lock INT;

    BEGIN TRANSACTION;

    EXEC @lock = sp_getapplock @Resource = @recurso, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 25000;
    IF @lock < 0
    BEGIN
        ROLLBACK TRANSACTION;
        RAISERROR('El calculo de estados del equipo esta ocupado. Intente de nuevo.', 16, 1);
        RETURN;
    END

    DECLARE @version INT, @pendiente DATETIME2(3);
    SELECT @version = e.calculo_version, @pendiente = e.calculo_pendiente_desde
    FROM planta.Equipos e WHERE e.equipo_num = @equipo_num;

    DECLARE @primero DATETIME2(3), @ultimo DATETIME2(3);
    -- Por separado: cada uno es una busqueda en el indice
    SET @primero = (SELECT MIN(l.instante) FROM red.LecturasInversor5Min l WHERE l.equipo_num = @equipo_num);
    SET @ultimo  = (SELECT MAX(l.instante) FROM red.LecturasInversor5Min l WHERE l.equipo_num = @equipo_num);

    -- ---------------- Mes abierto ----------------
    -- Planta del equipo: la de su sistema; si no tiene, la de la caja de su ultima lectura
    DECLARE @planta_num TINYINT = COALESCE(
        (SELECT sc.planta_num FROM planta.Equipos e JOIN planta.Sistemas s ON s.sistema_id = e.sistema_id
         JOIN planta.Secciones sc ON sc.seccion_id = s.seccion_id WHERE e.equipo_num = @equipo_num),
        (SELECT TOP (1) sc.planta_num FROM red.LecturasInversor5Min l
         JOIN red.Inversores iv ON iv.inversor_num = l.inversor_num
         JOIN red.Cajas c ON c.caja_num = iv.caja_num
         JOIN planta.Sistemas s ON s.sistema_id = c.sistema_id
         JOIN planta.Secciones sc ON sc.seccion_id = s.seccion_id
         WHERE l.equipo_num = @equipo_num ORDER BY l.instante DESC));
    -- Sin planta conocida: se toma la compilacion mas reciente de cualquiera (lo mas conservador)
    DECLARE @piso DATETIME2(3) = (SELECT CAST(DATEADD(MONTH, 1, MAX(a.mes)) AS DATETIME2(3)) FROM retencion.ArchivosMensuales a
                                  WHERE a.tipo = 'COMPILACION' AND (@planta_num IS NULL OR a.planta_num = @planta_num));
    IF @piso IS NULL SET @piso = @primero;

    -- ---------------- Desde donde se reescriben tramos (@t0) ----------------
    IF @desde_cambio IS NOT NULL AND (@pendiente IS NULL OR @desde_cambio < @pendiente)
        SET @pendiente = @desde_cambio;

    DECLARE @u_ini DATETIME2(3), @u_fin DATETIME2(3), @u_enc INT;
    SELECT TOP (1) @u_ini = b.inicio, @u_fin = b.fin, @u_enc = b.reg_enc
    FROM planta.BloquesEstado b
    WHERE b.equipo_num = @equipo_num AND b.clase = 'T'
    ORDER BY b.inicio DESC;

    -- Sin lecturas, o ninguna en el mes abierto y sin tramos que continuar: solo se atiende el pendiente
    IF @ultimo IS NULL OR (@ultimo < @piso AND @u_enc IS NULL)
    BEGIN
        UPDATE planta.Equipos
        SET calculo_pendiente_desde = NULL
        WHERE equipo_num = @equipo_num AND calculo_pendiente_desde IS NOT NULL AND ISNULL(calculo_version, 0) = ISNULL(@version, 0);
        COMMIT TRANSACTION;
        RETURN;
    END
    IF @u_enc IS NOT NULL AND @pendiente IS NULL AND @ultimo = @u_fin      -- al dia
    BEGIN
        COMMIT TRANSACTION;
        RETURN;
    END

    DECLARE @t0 DATETIME2(3) = @piso;      -- arranque de mes
    IF @u_enc IS NOT NULL
    BEGIN
        SET @t0 = @u_fin;
        DECLARE @x DATETIME2(3) = CASE WHEN @pendiente < @piso THEN @piso ELSE @pendiente END;
        IF @x <= @u_fin
        BEGIN
            -- Inicio estricto: una lectura en @x tambien cambia el fin de la anterior
            DECLARE @tx DATETIME2(3) = (SELECT TOP (1) b.inicio FROM planta.BloquesEstado b
                                        WHERE b.equipo_num = @equipo_num AND b.clase = 'T' AND b.inicio < @x ORDER BY b.inicio DESC);
            -- Si la lectura anterior a @x quedo en un tramo previo (corte de mes en medio), se reescribe desde ese
            DECLARE @y DATETIME2(3) = (SELECT MAX(l.instante) FROM red.LecturasInversor5Min l WHERE l.equipo_num = @equipo_num AND l.instante < @x);
            IF @y < @tx
                SET @tx = (SELECT TOP (1) b.inicio FROM planta.BloquesEstado b
                           WHERE b.equipo_num = @equipo_num AND b.clase = 'T' AND b.inicio <= @y ORDER BY b.inicio DESC);
            IF @tx IS NULL OR @tx < @piso SET @tx = @piso;
            IF @tx < @t0 SET @t0 = @tx;
        END
    END

    -- Tramo previo a @t0: da el estado de partida y la numeracion de bloque
    DECLARE @p_ini DATETIME2(3), @p_bloque INT, @p_ciclo INT, @p_seg VARCHAR(15), @p_regla VARCHAR(60),
            @p_enc INT, @p_encm INT, @p_evento BIT;
    SELECT TOP (1) @p_ini = b.inicio, @p_bloque = b.bloque, @p_ciclo = b.ciclo, @p_seg = b.segmento, @p_regla = b.regla,
           @p_enc = b.reg_enc, @p_encm = b.reg_enc_marca, @p_evento = b.marca
    FROM planta.BloquesEstado b
    WHERE b.equipo_num = @equipo_num AND b.clase = 'T' AND b.inicio < @t0
    ORDER BY b.inicio DESC;

    -- Sin acumulados de donde seguir: desde el inicio del mes abierto
    IF @t0 > @piso AND @p_enc IS NULL
    BEGIN
        SET @t0 = @piso;
        SELECT @p_ini = NULL, @p_bloque = NULL, @p_ciclo = NULL, @p_seg = NULL, @p_regla = NULL, @p_encm = NULL, @p_evento = NULL;
        SELECT TOP (1) @p_ini = b.inicio, @p_bloque = b.bloque, @p_ciclo = b.ciclo, @p_seg = b.segmento, @p_regla = b.regla,
               @p_enc = b.reg_enc, @p_encm = b.reg_enc_marca, @p_evento = b.marca
        FROM planta.BloquesEstado b
        WHERE b.equipo_num = @equipo_num AND b.clase = 'T' AND b.inicio < @t0
        ORDER BY b.inicio DESC;
    END

    -- ---------------- Estado de partida ----------------
    -- @bini: registro ya contado que se vuelve a clasificar (su intervalo puede entrar en @t0) sin sumar
    DECLARE @bini DATETIME2(3), @c0 INT = 1, @enc0 INT = 0, @encm0 INT = 0, @marca0 BIT,
            @ya_evento BIT = 0, @ya_marca INT = 0, @desde_lect DATETIME2(3), @purgada BIT = 0;

    IF @p_enc IS NOT NULL
    BEGIN
        SELECT @c0 = @p_ciclo, @enc0 = @p_enc, @encm0 = @p_encm, @ya_evento = @p_evento;
        IF @encm0 > 0 OR EXISTS (SELECT 1 FROM planta.BloquesEstado b
                                 WHERE b.equipo_num = @equipo_num AND b.clase = 'T' AND b.ciclo = @c0 AND b.inicio < @t0
                                   AND (b.marcas > 0 OR b.regla = '4b corriente 0 con marca previa'))
            SET @ya_marca = 1;
        SET @bini = (SELECT MAX(l.instante) FROM red.LecturasInversor5Min l WHERE l.equipo_num = @equipo_num AND l.instante < @t0);
        IF @bini IS NULL SET @purgada = 1;      -- la lectura anterior ya fue purgada
        SET @desde_lect = ISNULL(@bini, @t0);
    END
    ELSE
    BEGIN
        -- Arranque: unica lectura de filas 'R' (dejadas por el calculo anterior)
        SELECT TOP (1) @bini = b.inicio, @c0 = b.ciclo, @enc0 = b.reg_enc, @encm0 = b.reg_enc_marca, @marca0 = b.marca
        FROM planta.BloquesEstado b
        WHERE b.equipo_num = @equipo_num AND b.clase = 'R' AND b.inicio < @piso
        ORDER BY b.inicio DESC;
        -- Sin semilla y con lo anterior purgado, el numero de ciclo sigue al del ultimo tramo
        IF @bini IS NULL AND @p_ini < @primero SET @c0 = @p_ciclo;
        SET @desde_lect = ISNULL(@bini, @primero);
    END

    -- ---------------- Parametros por instante (igual que resumen_estados) ----------------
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

    -- Evento y marca que la semilla 'R' ya traia en su ciclo
    IF @marca0 IS NOT NULL
    BEGIN
        IF EXISTS (SELECT 1 FROM planta.BloquesEstado b
                   CROSS APPLY (SELECT TOP (1) p.pe FROM #pb p WHERE p.desde <= b.inicio ORDER BY p.desde DESC) p
                   WHERE b.equipo_num = @equipo_num AND b.clase = 'R' AND b.inicio <= @bini AND b.ciclo = @c0
                     AND b.reg_enc > 0 AND b.reg_enc_marca * 100.0 / b.reg_enc >= p.pe)
           OR EXISTS (SELECT 1 FROM planta.BloquesEstado b
                      WHERE b.equipo_num = @equipo_num AND b.clase = 'T' AND b.ciclo = @c0 AND b.inicio < @piso
                        AND b.regla = '3 ciclo en estado de evento')
            SET @ya_evento = 1;
        IF EXISTS (SELECT 1 FROM planta.BloquesEstado b
                   WHERE b.equipo_num = @equipo_num AND b.clase = 'R' AND b.marca = 1 AND b.inicio <= @bini AND b.ciclo = @c0)
           OR EXISTS (SELECT 1 FROM planta.BloquesEstado b
                      WHERE b.equipo_num = @equipo_num AND b.clase = 'T' AND b.ciclo = @c0 AND b.inicio < @piso
                        AND (b.marcas > 0 OR b.regla = '4b corriente 0 con marca previa'))
            SET @ya_marca = 1;
    END

    -- ---------------- Mantenimiento y ubicacion ----------------
    CREATE TABLE #man (ini DATETIME2(3) NOT NULL, fin DATETIME2(3) NOT NULL, corte DATETIME2(3) NULL);
    INSERT INTO #man (ini, fin, corte)
    SELECT i.fecha_inicio, ISNULL(i.fecha_fin, i.fecha_inicio),
           CASE WHEN i.reinicia_ciclo = 1 THEN ISNULL(i.fecha_corte_ciclo, ISNULL(i.fecha_fin, i.fecha_inicio)) END
    FROM mantenimiento.Intervenciones i
    WHERE i.equipo_num = @equipo_num;

    CREATE TABLE #ub (caja_num SMALLINT NULL, sistema_id SMALLINT NULL);
    INSERT INTO #ub (caja_num, sistema_id)
    SELECT DISTINCT c.caja_num, c.sistema_id
    FROM (SELECT DISTINCT li.inversor_num FROM red.LecturasInversor5Min li
          WHERE li.equipo_num = @equipo_num AND li.instante >= @desde_lect) h
    JOIN red.Inversores iv ON iv.inversor_num = h.inversor_num
    JOIN red.Cajas c ON c.caja_num = iv.caja_num;

    -- ---------------- Marcas por umbral (igual que resumen_estados) ----------------
    DECLARE @esc_corr DECIMAL(18, 6) = ISNULL((SELECT escala FROM red.Variables WHERE codigo = 'CORRIENTE_MOTOR'), 0.01);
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
        WHERE li.equipo_num = @eq AND li.instante >= @h AND k.valor IS NOT NULL AND u.habilitado = 1
          AND ((u.umbral_max IS NOT NULL AND k.valor > u.umbral_max) OR (u.umbral_min IS NOT NULL AND k.valor < u.umbral_min))');
        EXEC sp_executesql @sql, N'@eq SMALLINT, @h DATETIME2(3)', @eq = @equipo_num, @h = @desde_lect;
    END

    -- ---------------- Registros (desde la semilla) ----------------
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
    WHERE l.equipo_num = @equipo_num AND l.instante >= @desde_lect
    GROUP BY l.instante
    OPTION (MAXDOP 1);
    -- POSTURA ACOSTADO de la baliza como fuente de EVENTO
    UPDATE r SET marca = 1
    FROM #r r
    WHERE r.marca = 0
      AND EXISTS (SELECT 1 FROM bandeja.EventosInversor p
                  WHERE p.tipo = 'POSTURA' AND p.equipo_num = @equipo_num AND p.postura = 'ACOSTADO'
                    AND p.instante <= r.event_time AND (p.fin IS NULL OR p.fin > r.event_time));
    -- La semilla 'R' conserva la marca con que se guardo
    IF @marca0 IS NOT NULL
    BEGIN
        UPDATE #r SET marca = @marca0 WHERE event_time = @bini;
        IF @@ROWCOUNT = 0 INSERT INTO #r (event_time, marca) VALUES (@bini, @marca0);
    END
    UPDATE r SET tol_seg = p.tol_seg, cz = p.cz, pe = p.pe
    FROM #r r
    CROSS APPLY (SELECT TOP (1) b.tol_seg, b.cz, b.pe FROM #pb b WHERE b.desde <= r.event_time ORDER BY b.desde DESC) p;

    -- ---------------- Clasificacion ----------------
    -- @bini se clasifica pero no vuelve a sumar en los acumulados ni abre ciclo (su corte ya esta contado)
    CREATE TABLE #c (
        event_time      DATETIME2(3) NOT NULL PRIMARY KEY,
        fin             DATETIME2(3) NULL,
        ciclo           INT NOT NULL,
        propio          BIT NOT NULL DEFAULT 1,     -- 0 = relleno sin lectura
        marca           BIT NOT NULL,
        reg_enc         INT NOT NULL,
        reg_enc_marca   INT NOT NULL,
        en_evento       BIT NOT NULL,
        segmento        VARCHAR(15) COLLATE DATABASE_DEFAULT NOT NULL,
        regla           VARCHAR(60) COLLATE DATABASE_DEFAULT NOT NULL
    );

    WITH a0 AS (
        SELECT event_time, corriente, estado, marca, tol_seg, cz, pe,
               LEAD(event_time) OVER (ORDER BY event_time) AS fin,
               LAG(event_time)  OVER (ORDER BY event_time) AS anterior
        FROM #r
    ), b AS (
        SELECT event_time, marca, tol_seg, pe, fin,
               CASE WHEN event_time = @bini THEN 0 ELSE 1 END AS suma,
               CASE WHEN corriente IS NOT NULL THEN CASE WHEN corriente > cz THEN 1 ELSE 0 END
                    WHEN estado IS NOT NULL    THEN CASE WHEN estado = 0 THEN 0 ELSE 1 END
                    ELSE 0 END AS encendido,
               CASE WHEN EXISTS (SELECT 1 FROM #man m
                                 WHERE m.corte IS NOT NULL AND m.corte <= event_time
                                   AND m.corte > ISNULL(anterior, CASE WHEN @purgada = 1 THEN @t0 ELSE event_time END))
                    THEN 1 ELSE 0 END AS ciclo_nuevo
        FROM a0
    ), k AS (
        SELECT *, @c0 + SUM(ciclo_nuevo) OVER (ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS ciclo
        FROM b
    ), n AS (
        SELECT *,
               CASE WHEN ciclo = @c0 THEN @enc0 ELSE 0 END
                 + SUM(CASE WHEN suma = 1 THEN encendido ELSE 0 END) OVER (PARTITION BY ciclo ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS reg_enc,
               CASE WHEN ciclo = @c0 THEN @encm0 ELSE 0 END
                 + SUM(CASE WHEN suma = 1 AND encendido = 1 AND marca = 1 THEN 1 ELSE 0 END)
                   OVER (PARTITION BY ciclo ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS reg_enc_marca,
               CASE WHEN ciclo = @c0 THEN @ya_marca ELSE 0 END
                 + SUM(CASE WHEN suma = 1 THEN CAST(marca AS INT) ELSE 0 END) OVER (PARTITION BY ciclo ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS marcas_ciclo,
               CASE WHEN DATEDIFF_BIG(SECOND, event_time, fin) > tol_seg THEN 1 ELSE 0 END AS hueco,
               CASE WHEN EXISTS (SELECT 1 FROM #man m WHERE m.ini < ISNULL(k.fin, k.event_time) AND m.fin >= k.event_time)
                    THEN 1 ELSE 0 END AS mant
        FROM k
    ), e AS (
        SELECT *,
               MAX(CASE WHEN (ciclo = @c0 AND @ya_evento = 1) OR (reg_enc > 0 AND reg_enc_marca * 100.0 / reg_enc >= pe) THEN 1 ELSE 0 END)
                   OVER (PARTITION BY ciclo ORDER BY event_time ROWS UNBOUNDED PRECEDING) AS en_evento
        FROM n
    )
    INSERT INTO #c (event_time, fin, ciclo, marca, reg_enc, reg_enc_marca, en_evento, segmento, regla)
    SELECT event_time, fin, ciclo, marca, reg_enc, reg_enc_marca, en_evento,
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
    FROM e
    OPTION (RECOMPILE);

    UPDATE c SET regla = LEFT(N'1 sin senal: ' + q.clase, 60)
    FROM #c c
    CROSS APPLY (SELECT TOP (1) i.clase
                 FROM red.EventosRed i
                 WHERE i.tipo = 'ENERGIA' AND i.clase IS NOT NULL AND i.inicio <= c.fin AND ISNULL(i.fin, '9999-12-31') >= c.event_time
                   AND ((i.alcance = 'PLANTA' AND i.planta_num = @planta_num)
                        OR EXISTS (SELECT 1 FROM #ub u WHERE i.caja_num = u.caja_num OR (i.alcance = 'SISTEMA' AND i.sistema_id = u.sistema_id)))
                 ORDER BY i.inicio) q
    WHERE c.segmento = 'SIN_SENAL' AND c.regla = '1 sin senal';

    -- Lectura anterior purgada: de @t0 a la primera lectura sigue el tramo previo
    IF @purgada = 1
        INSERT INTO #c (event_time, fin, ciclo, propio, marca, reg_enc, reg_enc_marca, en_evento, segmento, regla)
        SELECT @t0, q.primera, @c0, 0, 0, @enc0, @encm0, @ya_evento, @p_seg, @p_regla
        FROM (SELECT MIN(event_time) AS primera FROM #c) q
        WHERE q.primera > @t0;

    -- ---------------- Tramos nuevos ----------------
    CREATE TABLE #t (
        tramo      INT NOT NULL PRIMARY KEY,
        inicio     DATETIME2(3) NOT NULL,
        fin        DATETIME2(3) NOT NULL,
        bloque     INT NOT NULL,
        ciclo      INT NOT NULL,
        segmento   VARCHAR(15) COLLATE DATABASE_DEFAULT NOT NULL,
        regla      VARCHAR(60) COLLATE DATABASE_DEFAULT NOT NULL,
        registros  INT NOT NULL,
        marcas     INT NOT NULL,
        reg_enc         INT NOT NULL,
        reg_enc_marca   INT NOT NULL,
        en_evento       BIT NOT NULL
    );
    -- v: intervalos recortados a @t0; z: partidos en cada primero de mes
    WITH v AS (
        SELECT c.*, CASE WHEN c.event_time < @t0 THEN @t0 ELSE c.event_time END AS ini
        FROM #c c
        WHERE c.fin > @t0
    ), z AS (
        SELECT v.ciclo, v.segmento, v.regla, v.reg_enc, v.reg_enc_marca, v.en_evento,
               q.lo, CASE WHEN v.fin < q.sig THEN v.fin ELSE q.sig END AS hi, q.mes,
               CASE WHEN v.propio = 1 AND n.k = 0 AND v.event_time >= @t0 THEN 1 ELSE 0 END AS cuenta,
               v.marca
        FROM v
        CROSS APPLY (SELECT CAST(DATEFROMPARTS(YEAR(v.ini), MONTH(v.ini), 1) AS DATETIME2(3)) AS mes1) m
        CROSS APPLY (SELECT TOP (DATEDIFF(MONTH, v.ini, v.fin) + 1) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS k
                     FROM (VALUES (0),(0),(0),(0),(0),(0),(0),(0),(0),(0)) a (x)
                     CROSS JOIN (VALUES (0),(0),(0),(0),(0),(0),(0),(0),(0),(0)) b (x)
                     CROSS JOIN (VALUES (0),(0),(0),(0),(0),(0),(0),(0),(0),(0)) c (x)) n
        CROSS APPLY (SELECT DATEADD(MONTH, n.k, m.mes1) AS mes, DATEADD(MONTH, n.k + 1, m.mes1) AS sig,
                            CASE WHEN n.k = 0 THEN v.ini ELSE DATEADD(MONTH, n.k, m.mes1) END AS lo) q
        WHERE q.lo < v.fin
    ), s AS (
        SELECT *,
               CASE WHEN segmento = LAG(segmento) OVER (ORDER BY lo)
                     AND ciclo = LAG(ciclo) OVER (ORDER BY lo) THEN 0 ELSE 1 END AS cambio,
               CASE WHEN segmento = LAG(segmento) OVER (ORDER BY lo)
                     AND ciclo = LAG(ciclo) OVER (ORDER BY lo)
                     AND regla = LAG(regla) OVER (ORDER BY lo)
                     AND mes = LAG(mes) OVER (ORDER BY lo) THEN 0 ELSE 1 END AS cambio_tramo
        FROM z
    ), k AS (
        SELECT *,
               SUM(cambio) OVER (ORDER BY lo ROWS UNBOUNDED PRECEDING) AS bloque,
               SUM(cambio_tramo) OVER (ORDER BY lo ROWS UNBOUNDED PRECEDING) AS tramo
        FROM s
    )
    INSERT INTO #t (tramo, inicio, fin, bloque, ciclo, segmento, regla, registros, marcas, reg_enc, reg_enc_marca, en_evento)
    SELECT tramo, MIN(lo), MAX(hi), MIN(bloque), MIN(ciclo), MIN(segmento), MIN(regla),
           SUM(cuenta), SUM(cuenta * CAST(marca AS INT)), MAX(reg_enc), MAX(reg_enc_marca), MAX(CAST(en_evento AS INT))
    FROM k
    GROUP BY tramo
    OPTION (MAXDOP 1, RECOMPILE);

    DECLARE @b_base INT = ISNULL(@p_bloque, 0)
        - CASE WHEN EXISTS (SELECT 1 FROM #t WHERE tramo = 1 AND segmento = @p_seg AND ciclo = @p_ciclo) THEN 1 ELSE 0 END;
    UPDATE #t SET bloque = bloque + @b_base;

    -- ---------------- Escritura ----------------
    DELETE FROM planta.BloquesEstado WHERE equipo_num = @equipo_num AND clase = 'T' AND inicio >= @t0;
    -- El tramo previo que pasa de @t0 (tramo viejo que venia de un mes cerrado) solo se recorta
    UPDATE planta.BloquesEstado SET fin = @t0
    WHERE equipo_num = @equipo_num AND clase = 'T' AND inicio = @p_ini AND fin > @t0;
    -- Si el primer tramo nuevo continua al previo, se unen (nunca a traves de un primero de mes)
    IF @t0 <> CAST(DATEFROMPARTS(YEAR(@t0), MONTH(@t0), 1) AS DATETIME2(3))
    BEGIN
        UPDATE b SET fin = t.fin, registros = b.registros + t.registros, marcas = b.marcas + t.marcas,
                     reg_enc = t.reg_enc, reg_enc_marca = t.reg_enc_marca, marca = t.en_evento
        FROM planta.BloquesEstado b
        JOIN #t t ON t.tramo = 1 AND t.inicio = b.fin AND t.ciclo = b.ciclo AND t.segmento = b.segmento AND t.regla = b.regla
        WHERE b.equipo_num = @equipo_num AND b.clase = 'T' AND b.inicio = @p_ini AND b.reg_enc IS NOT NULL;
        IF @@ROWCOUNT > 0 DELETE FROM #t WHERE tramo = 1;
    END
    INSERT INTO planta.BloquesEstado (equipo_num, clase, inicio, ciclo, fin, bloque, segmento, regla, registros, marcas, reg_enc, reg_enc_marca, marca)
    SELECT @equipo_num, 'T', inicio, ciclo, fin, bloque, segmento, regla, registros, marcas, reg_enc, reg_enc_marca, en_evento
    FROM #t;

    -- Si las lecturas cambiaron durante el calculo (version distinta), se conserva el pendiente del trigger
    UPDATE planta.Equipos
    SET calculo_ultimo = @ultimo,
        calculo_pendiente_desde = CASE WHEN ISNULL(calculo_version, 0) = ISNULL(@version, 0) THEN NULL ELSE calculo_pendiente_desde END
    WHERE equipo_num = @equipo_num;

    COMMIT TRANSACTION;
END
GO
