SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__planta.recalcular_estados_equipo.sql  (F07, esquema v2)
-- ESCRITA, SIN APLICAR. Calculo INCREMENTAL de estados de UN equipo, solo del MES ABIERTO. Re-ejecutable.
-- QUE HACE: llena planta.BloquesEstado clase 'T' (tramos [inicio, fin), hasta la ultima lectura) y planta.Equipos.calculo_ultimo /
--   calculo_pendiente_desde. No lee ni escribe filas 'R' ni mantenimiento.CiclosMotor. reg_enc, reg_enc_marca, marca y sin_dato quedan NULL.
--   Todo tramo se parte en cada primero de mes a las 00:00: una lectura atrasada nunca necesita releer un mes cerrado.
-- REGLA (la del Dashboard, series.service construirBloques; ya no es la de planta.resumen_estados):
--   base de cada lectura hasta la siguiente: SIN_SENAL (hueco > TOLERANCIA_HUECO_MIN), ENCENDIDO (corriente > CORRIENTE_CERO_MAX; sin
--   corriente, seg_marcha > 0) o APAGADO. Encima, por fecha exacta: MANTENIMIENTO (intervencion no anulada con fin) > EVENTO (FALLA,
--   SOBRECARGA, ALARMA, mientras dura; sin fin, 5 minutos). ciclo = 1 + intervenciones con reinicia_ciclo ya cortadas.
-- MES CERRADO: @piso = primer dia del mes siguiente al ultimo retencion.ArchivosMensuales tipo COMPILACION de la planta (sin ninguno: primera lectura).
-- DESDE DONDE (@t0): sin tramos, @piso; si no, el fin del ultimo tramo; con cambio atrasado, el inicio del tramo de la lectura anterior a el.
--   Un tramo atrasado que termina antes de @piso solo se continua si empieza en el ultimo mes cerrado o despues.
--   @desde_cambio = @piso rehace el mes abierto completo.
-- REQUISITOS: planta.BloquesEstado, mantenimiento.Intervenciones, retencion.ArchivosMensuales, red.LecturasInversor5Min, red.Variables,
--   sistema.Parametros, bandeja.EventosInversor, red.EventosRed. Los cambios de eventos y mantenimientos los marcan los triggers de V102.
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
    IF NOT EXISTS (SELECT 1 FROM sistema.Parametros WHERE clave = 'TOLERANCIA_HUECO_MIN' AND vigente_hasta IS NULL AND (ambito = 'GLOBAL' OR (ambito = 'EQUIPO' AND ambito_id = @eq_txt)))
       OR NOT EXISTS (SELECT 1 FROM sistema.Parametros WHERE clave = 'CORRIENTE_CERO_MAX' AND vigente_hasta IS NULL AND (ambito = 'GLOBAL' OR (ambito = 'EQUIPO' AND ambito_id = @eq_txt)))
    BEGIN
        RAISERROR('Faltan parametros del calculo (TOLERANCIA_HUECO_MIN, CORRIENTE_CERO_MAX) en sistema.Parametros.', 16, 1);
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

    DECLARE @u_ini DATETIME2(3), @u_fin DATETIME2(3);
    SELECT TOP (1) @u_ini = b.inicio, @u_fin = b.fin
    FROM planta.BloquesEstado b
    WHERE b.equipo_num = @equipo_num AND b.clase = 'T'
    ORDER BY b.inicio DESC;

    -- Sin lecturas, o ninguna en el mes abierto y sin tramos que continuar: solo se atiende el pendiente
    IF @ultimo IS NULL OR (@ultimo < @piso AND @u_ini IS NULL)
    BEGIN
        UPDATE planta.Equipos
        SET calculo_pendiente_desde = NULL
        WHERE equipo_num = @equipo_num AND calculo_pendiente_desde IS NOT NULL AND ISNULL(calculo_version, 0) = ISNULL(@version, 0);
        COMMIT TRANSACTION;
        RETURN;
    END
    IF @u_ini IS NOT NULL AND @pendiente IS NULL AND @ultimo = @u_fin      -- al dia
    BEGIN
        COMMIT TRANSACTION;
        RETURN;
    END

    -- Se sigue desde el ultimo tramo salvo que venga de un mes cerrado y cruce @piso, o sea anterior al ultimo mes cerrado
    DECLARE @t0 DATETIME2(3) = @piso;
    IF @u_ini IS NOT NULL
       AND NOT (@u_ini < @piso AND @u_fin > @piso)
       AND NOT (@u_fin <= @piso AND @u_ini < DATEADD(MONTH, -1, @piso))
    BEGIN
        SET @t0 = @u_fin;
        DECLARE @x DATETIME2(3) = CASE WHEN @pendiente < @piso THEN @piso ELSE @pendiente END;
        IF @x <= @u_fin
        BEGIN
            -- Tramo de la lectura anterior a @x (un cambio en @x tambien cambia el intervalo de esa lectura)
            DECLARE @y DATETIME2(3) = (SELECT MAX(l.instante) FROM red.LecturasInversor5Min l WHERE l.equipo_num = @equipo_num AND l.instante < @x);
            DECLARE @tx DATETIME2(3) = (SELECT TOP (1) b.inicio FROM planta.BloquesEstado b
                                        WHERE b.equipo_num = @equipo_num AND b.clase = 'T' AND b.inicio <= @y ORDER BY b.inicio DESC);
            IF @tx IS NULL OR @tx < @piso SET @tx = @piso;
            IF @tx < @t0 SET @t0 = @tx;
        END
    END

    -- Tramo previo a @t0: numeracion de bloque y union
    DECLARE @p_ini DATETIME2(3), @p_fin DATETIME2(3), @p_bloque INT, @p_ciclo INT, @p_seg VARCHAR(15), @p_regla VARCHAR(60);
    SELECT TOP (1) @p_ini = b.inicio, @p_fin = b.fin, @p_bloque = b.bloque, @p_ciclo = b.ciclo, @p_seg = b.segmento, @p_regla = b.regla
    FROM planta.BloquesEstado b
    WHERE b.equipo_num = @equipo_num AND b.clase = 'T' AND b.inicio < @t0
    ORDER BY b.inicio DESC;

    -- La lectura anterior a @t0 da el estado en @t0
    DECLARE @bini DATETIME2(3) = (SELECT MAX(l.instante) FROM red.LecturasInversor5Min l WHERE l.equipo_num = @equipo_num AND l.instante < @t0);
    DECLARE @desde_lect DATETIME2(3) = ISNULL(@bini, @t0);

    -- ---------------- Parametros por instante (igual que resumen_estados) ----------------
    CREATE TABLE #pb (desde DATETIME2(3) NOT NULL PRIMARY KEY, tol_seg INT NOT NULL, cz DECIMAL(18,6) NOT NULL);
    INSERT INTO #pb (desde, tol_seg, cz)
    SELECT d.desde,
           CAST(ISNULL(TRY_CAST((SELECT TOP (1) q.valor FROM sistema.Parametros q WHERE q.clave = 'TOLERANCIA_HUECO_MIN' AND (q.ambito = 'GLOBAL' OR (q.ambito = 'EQUIPO' AND q.ambito_id = @eq_txt))
                                 AND q.vigente_desde <= d.desde AND (q.vigente_hasta IS NULL OR q.vigente_hasta > d.desde)
                                 ORDER BY CASE q.ambito WHEN 'EQUIPO' THEN 0 ELSE 1 END, q.vigente_desde DESC) AS DECIMAL(9,4)), 30) * 60 AS INT),
           ISNULL(TRY_CAST((SELECT TOP (1) q.valor FROM sistema.Parametros q WHERE q.clave = 'CORRIENTE_CERO_MAX' AND (q.ambito = 'GLOBAL' OR (q.ambito = 'EQUIPO' AND q.ambito_id = @eq_txt))
                            AND q.vigente_desde <= d.desde AND (q.vigente_hasta IS NULL OR q.vigente_hasta > d.desde)
                            ORDER BY CASE q.ambito WHEN 'EQUIPO' THEN 0 ELSE 1 END, q.vigente_desde DESC) AS DECIMAL(18,6)), 0.1)
    FROM (SELECT CAST('0001-01-01' AS DATETIME2(3)) AS desde
          UNION
          SELECT p.vigente_desde FROM sistema.Parametros p
          WHERE p.clave IN ('TOLERANCIA_HUECO_MIN', 'CORRIENTE_CERO_MAX')
            AND (p.ambito = 'GLOBAL' OR (p.ambito = 'EQUIPO' AND p.ambito_id = @eq_txt))
            AND p.vigente_desde > '0001-01-01') d;

    -- ---------------- Lecturas y estado base ----------------
    CREATE TABLE #l (t DATETIME2(3) NOT NULL PRIMARY KEY, corriente DECIMAL(18,6) NULL, marcha BIT NULL);
    DECLARE @esc_corr DECIMAL(18, 6) = ISNULL((SELECT escala FROM red.Variables WHERE codigo = 'CORRIENTE_MOTOR'), 0.01);
    INSERT INTO #l (t, corriente, marcha)
    SELECT l.instante,
           MAX(CAST(l.corr_prom_ca AS DECIMAL(18,6)) * @esc_corr),
           MAX(CASE WHEN l.seg_marcha > 0 THEN 1 ELSE 0 END)
    FROM red.LecturasInversor5Min l
    WHERE l.equipo_num = @equipo_num AND l.instante >= @desde_lect
    GROUP BY l.instante
    OPTION (MAXDOP 1, RECOMPILE);

    -- propio = 0: relleno sin lectura
    CREATE TABLE #r (
        t       DATETIME2(3) NOT NULL PRIMARY KEY,
        fin     DATETIME2(3) NULL,
        propio  BIT NOT NULL,
        segmento VARCHAR(15) COLLATE DATABASE_DEFAULT NOT NULL,
        regla    VARCHAR(60) COLLATE DATABASE_DEFAULT NOT NULL
    );
    INSERT INTO #r (t, fin, propio, segmento, regla)
    SELECT l.t, l.fin, 1,
           CASE WHEN DATEDIFF_BIG(SECOND, l.t, l.fin) > p.tol_seg THEN 'SIN_SENAL'
                WHEN l.corriente > p.cz OR (l.corriente IS NULL AND l.marcha = 1) THEN 'ENCENDIDO'
                ELSE 'APAGADO' END,
           CASE WHEN DATEDIFF_BIG(SECOND, l.t, l.fin) > p.tol_seg THEN '1 sin senal'
                WHEN l.corriente > p.cz OR (l.corriente IS NULL AND l.marcha = 1) THEN '4a corriente > 0'
                ELSE '4c corriente 0' END
    FROM (SELECT t, corriente, marcha, LEAD(t) OVER (ORDER BY t) AS fin FROM #l) l
    CROSS APPLY (SELECT TOP (1) b.tol_seg, b.cz FROM #pb b WHERE b.desde <= l.t ORDER BY b.desde DESC) p
    OPTION (MAXDOP 1, RECOMPILE);

    -- Rotulo de los huecos con un corte de energia registrado
    IF EXISTS (SELECT 1 FROM #r WHERE segmento = 'SIN_SENAL')
    BEGIN
        CREATE TABLE #ub (caja_num SMALLINT NULL, sistema_id SMALLINT NULL);
        INSERT INTO #ub (caja_num, sistema_id)
        SELECT DISTINCT c.caja_num, c.sistema_id
        FROM (SELECT DISTINCT li.inversor_num FROM red.LecturasInversor5Min li
              WHERE li.equipo_num = @equipo_num AND li.instante >= @desde_lect) h
        JOIN red.Inversores iv ON iv.inversor_num = h.inversor_num
        JOIN red.Cajas c ON c.caja_num = iv.caja_num;

        UPDATE r SET regla = LEFT(N'1 sin senal: ' + q.clase, 60)
        FROM #r r
        CROSS APPLY (SELECT TOP (1) i.clase
                     FROM red.EventosRed i
                     WHERE i.tipo = 'ENERGIA' AND i.clase IS NOT NULL AND i.inicio <= r.fin AND ISNULL(i.fin, '9999-12-31') >= r.t
                       AND ((i.alcance = 'PLANTA' AND i.planta_num = @planta_num)
                            OR EXISTS (SELECT 1 FROM #ub u WHERE i.caja_num = u.caja_num OR (i.alcance = 'SISTEMA' AND i.sistema_id = u.sistema_id)))
                     ORDER BY i.inicio) q
        WHERE r.segmento = 'SIN_SENAL';
    END

    -- Lectura anterior purgada: de @t0 a la primera lectura sigue el tramo previo
    IF @bini IS NULL AND @p_fin >= @t0 AND NOT EXISTS (SELECT 1 FROM #r WHERE t = @t0)
        INSERT INTO #r (t, fin, propio, segmento, regla)
        VALUES (@t0, (SELECT MIN(t) FROM #r), 0, @p_seg, @p_regla);

    -- ---------------- Mantenimientos (tipo 1) y eventos (tipo 2), unidos en islas dentro de [@t0, @ultimo) ----------------
    CREATE TABLE #iv (tipo TINYINT NOT NULL, ini DATETIME2(3) NOT NULL, fin DATETIME2(3) NOT NULL, PRIMARY KEY (tipo, ini));
    WITH x AS (
        SELECT CAST(1 AS TINYINT) AS tipo, COALESCE(i.retirado_en, i.fecha_inicio) AS a, COALESCE(i.regreso_en, i.fecha_fin) AS b
        FROM mantenimiento.Intervenciones i
        WHERE i.equipo_num = @equipo_num AND i.estado <> 'ANULADA'
        UNION ALL
        SELECT CAST(2 AS TINYINT), e.instante, COALESCE(e.fin, DATEADD(MINUTE, 5, e.instante))
        FROM bandeja.EventosInversor e
        WHERE e.equipo_num = @equipo_num AND e.instante < @ultimo AND e.tipo IN ('FALLA', 'SOBRECARGA', 'ALARMA')
    ), r AS (
        SELECT tipo, CASE WHEN a < @t0 THEN @t0 ELSE a END AS a, CASE WHEN b > @ultimo THEN @ultimo ELSE b END AS b
        FROM x
        WHERE b > @t0 AND a < @ultimo AND b > a
    ), o AS (
        SELECT tipo, a, b, MAX(b) OVER (PARTITION BY tipo ORDER BY a, b ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS tope
        FROM r
        WHERE b > a
    ), g AS (
        SELECT tipo, a, b, SUM(CASE WHEN a <= tope THEN 0 ELSE 1 END) OVER (PARTITION BY tipo ORDER BY a, b ROWS UNBOUNDED PRECEDING) AS isla
        FROM o
    )
    INSERT INTO #iv (tipo, ini, fin)
    SELECT tipo, MIN(a), MAX(b) FROM g GROUP BY tipo, isla
    OPTION (RECOMPILE);

    -- Cortes de ciclo, con el numero acumulado
    CREATE TABLE #cor (corte DATETIME2(3) NOT NULL PRIMARY KEY, n INT NOT NULL);
    INSERT INTO #cor (corte, n)
    SELECT q.corte, SUM(COUNT(*)) OVER (ORDER BY q.corte ROWS UNBOUNDED PRECEDING)
    FROM (SELECT COALESCE(i.regreso_en, i.fecha_fin, i.fecha_corte_ciclo) AS corte
          FROM mantenimiento.Intervenciones i
          WHERE i.equipo_num = @equipo_num AND i.estado <> 'ANULADA' AND i.reinicia_ciclo = 1) q
    WHERE q.corte IS NOT NULL
    GROUP BY q.corte;

    -- ---------------- Puntos de corte ----------------
    CREATE TABLE #p (t DATETIME2(3) NOT NULL PRIMARY KEY);
    DECLARE @mes1 DATETIME2(3) = CAST(DATEFROMPARTS(YEAR(@t0), MONTH(@t0), 1) AS DATETIME2(3));
    DECLARE @meses INT = CASE WHEN @ultimo > @t0 THEN DATEDIFF(MONTH, @t0, @ultimo) ELSE 0 END;
    INSERT INTO #p (t)
    SELECT q.t
    FROM (SELECT t FROM #r
          UNION SELECT @t0
          UNION SELECT ini FROM #iv
          UNION SELECT fin FROM #iv
          UNION SELECT corte FROM #cor
          UNION SELECT DATEADD(MONTH, n.k, @mes1)
                FROM (SELECT TOP (@meses) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS INT) AS k FROM sys.all_objects) n) q
    WHERE q.t >= @t0 AND q.t < @ultimo
    OPTION (RECOMPILE);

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
        marcas     INT NOT NULL
    );
    -- El estado de cada punto: ultima lectura <= punto, y encima mantenimiento > evento
    WITH z AS (
        SELECT p.t AS lo, LEAD(p.t, 1, @ultimo) OVER (ORDER BY p.t) AS hi,
               CAST(DATEFROMPARTS(YEAR(p.t), MONTH(p.t), 1) AS DATETIME2(3)) AS mes,
               1 + ISNULL(c.n, 0) AS ciclo,
               CASE WHEN m.fin > p.t THEN 'MANTENIMIENTO' WHEN e.fin > p.t THEN 'EVENTO' ELSE r.segmento END AS segmento,
               CASE WHEN m.fin > p.t THEN '1a mantenimiento registrado' WHEN e.fin > p.t THEN '2 evento' ELSE r.regla END AS regla,
               CASE WHEN r.t = p.t AND r.propio = 1 THEN 1 ELSE 0 END AS registro
        FROM #p p
        CROSS APPLY (SELECT TOP (1) x.t, x.propio, x.segmento, x.regla FROM #r x WHERE x.t <= p.t ORDER BY x.t DESC) r
        OUTER APPLY (SELECT TOP (1) x.fin FROM #iv x WHERE x.tipo = 1 AND x.ini <= p.t ORDER BY x.ini DESC) m
        OUTER APPLY (SELECT TOP (1) x.fin FROM #iv x WHERE x.tipo = 2 AND x.ini <= p.t ORDER BY x.ini DESC) e
        OUTER APPLY (SELECT TOP (1) x.n FROM #cor x WHERE x.corte <= p.t ORDER BY x.corte DESC) c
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
    INSERT INTO #t (tramo, inicio, fin, bloque, ciclo, segmento, regla, registros, marcas)
    SELECT tramo, MIN(lo), MAX(hi), MIN(bloque), MIN(ciclo), MIN(segmento), MIN(regla),
           SUM(registro), CASE WHEN MIN(segmento) = 'EVENTO' THEN SUM(registro) ELSE 0 END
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
    IF @t0 <> @mes1
    BEGIN
        UPDATE b SET fin = t.fin, registros = b.registros + t.registros, marcas = b.marcas + t.marcas
        FROM planta.BloquesEstado b
        JOIN #t t ON t.tramo = 1 AND t.inicio = b.fin AND t.ciclo = b.ciclo AND t.segmento = b.segmento AND t.regla = b.regla
        WHERE b.equipo_num = @equipo_num AND b.clase = 'T' AND b.inicio = @p_ini;
        IF @@ROWCOUNT > 0 DELETE FROM #t WHERE tramo = 1;
    END
    INSERT INTO planta.BloquesEstado (equipo_num, clase, inicio, ciclo, fin, bloque, segmento, regla, registros, marcas)
    SELECT @equipo_num, 'T', inicio, ciclo, fin, bloque, segmento, regla, registros, marcas
    FROM #t;

    -- Si las lecturas cambiaron durante el calculo (version distinta), se conserva el pendiente del trigger
    UPDATE planta.Equipos
    SET calculo_ultimo = @ultimo,
        calculo_pendiente_desde = CASE WHEN ISNULL(calculo_version, 0) = ISNULL(@version, 0) THEN NULL ELSE calculo_pendiente_desde END
    WHERE equipo_num = @equipo_num;

    COMMIT TRANSACTION;
END
GO
