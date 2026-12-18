SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.recalcular_estados_equipo.sql   (F07, esquema nuevo v2; requiere V051, V052, V053; mantenimiento.Intervenciones = tabla del dia 3)
-- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_estados_recalcular: llena la cache del calculo de estados de UN equipo. Re-ejecutable.
-- CAMBIO DE FIRMA: @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. Resto igual (@desde_cambio, @completo).
-- Mismas reglas de clasificacion y misma version de algoritmo (v3, ver planta.huella_parametros_estados). Al cambiar una regla: cambiarla aqui y subir la version alli.
-- DONDE ESCRIBE (antes EstadoRegistros / EstadoTramos / EstadoCiclos / EstadoCalculo):
--   planta.BloquesEstado clase 'R' = un registro por ventana (ciclo, reg_enc, reg_enc_marca, marca, sin_dato)         (PK equipo_num, clase, inicio)
--   planta.BloquesEstado clase 'T' = un tramo (inicio, fin, bloque, ciclo, segmento, regla, registros, marcas)
--   mantenimiento.CiclosMotor  clase 'E' = ciclo del calculo (ciclo, inicio, ultimo_registro, evento_desde, primera_marca)
--   planta.Equipos.calculo_ultimo / calculo_pendiente_desde / calculo_version  (EstadoCalculo absorbido; calculo_version es el contador del trigger de lecturas)
-- LECTURAS: Mediciones eliminada. Solo red.LecturasInversor5Min del equipo (equipo_num), con la misma conversion de variables que dbo.fn_vx_lecturas_equipo.
--   Parametros (TOLERANCIA_HUECO_MIN, CORRIENTE_CERO_MAX, PORCENTAJE_EVENTO): sistema.Parametros, ambito EQUIPO > GLOBAL, en el instante de cada registro.
--   Umbrales: red.Umbrales (INVERSOR > MODELO) y, si no hay, Variables.ajustes (JSON UMBRAL_MIN / UMBRAL_MAX / HABILITADO), como dbo.fn_vx_umbral.
--   Mantenimiento: mantenimiento.Intervenciones (equipo_num, fecha_inicio, fecha_fin, reinicia_ciclo, fecha_corte_ciclo; SUPUESTO: mismas columnas que la vieja).
--   Postura ACOSTADO: bandeja.EventosInversor tipo POSTURA (inicio = instante). Interrupciones que rotulan un SIN_SENAL: red.EventosRed tipo ENERGIA (nodo = caja; LINEA = SISTEMA).
-- DUDA DE DISENO (huella de parametros y primer registro): planta.Equipos.calculo_* no guarda la huella ni primer_registro (EstadoCalculo los tenia).
--   primer_registro = MIN(inicio) de BloquesEstado clase R (se deduce). La huella se guarda en mantenimiento.CiclosMotor clase E, ciclo 1, motivo_inicio = 'HUELLA:' + hex.
--   Recomendacion: columna calculo_huella varbinary(32) en planta.Equipos (migracion pequena) y quitar ese uso de motivo_inicio.
-- Concurrencia: un recalculo a la vez por equipo (sp_getapplock vx_estados_<equipo_num>); la lectura de cache usa el mismo recurso en modo compartido.
-- ============================================================
CREATE OR ALTER PROCEDURE planta.recalcular_estados_equipo
    @equipo_num   SMALLINT,
    @desde_cambio DATETIME2(3) = NULL,
    @completo     BIT          = 0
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

    -- ---------------- Parametros del equipo (EQUIPO > GLOBAL, con vigencia) ----------------
    DECLARE @eq_txt VARCHAR(40) = CAST(@equipo_num AS VARCHAR(40));
    DECLARE @pp TABLE (clave VARCHAR(80) NOT NULL, ambito VARCHAR(16) NOT NULL, valor NVARCHAR(2000) NOT NULL, desde DATETIME2(3) NOT NULL, hasta DATETIME2(3) NULL);
    INSERT INTO @pp (clave, ambito, valor, desde, hasta)
    SELECT p.clave, p.ambito, p.valor, p.vigente_desde, p.vigente_hasta
    FROM sistema.Parametros p
    WHERE p.clave IN ('PORCENTAJE_EVENTO', 'TOLERANCIA_HUECO_MIN', 'CORRIENTE_CERO_MAX')
      AND ((p.ambito = 'GLOBAL' AND p.ambito_id IS NULL) OR (p.ambito = 'EQUIPO' AND p.ambito_id = @eq_txt));
    IF (SELECT COUNT(DISTINCT clave) FROM @pp) < 3
    BEGIN
        RAISERROR('Faltan parametros del calculo (PORCENTAJE_EVENTO, TOLERANCIA_HUECO_MIN, CORRIENTE_CERO_MAX) en sistema.Parametros.', 16, 1);
        RETURN;
    END
    DECLARE @parametros VARBINARY(32) = planta.huella_parametros_estados();

    -- Variables con umbral (general o por modelo / inversor): solo ellas forman marcas
    DECLARE @uv TABLE (variable_num SMALLINT NOT NULL PRIMARY KEY);
    INSERT INTO @uv (variable_num)
    SELECT v.variable_num FROM red.Variables v
    WHERE ISJSON(v.ajustes) = 1 AND (JSON_VALUE(v.ajustes, '$.UMBRAL_MIN') IS NOT NULL OR JSON_VALUE(v.ajustes, '$.UMBRAL_MAX') IS NOT NULL)
    UNION
    SELECT u.variable_num FROM red.Umbrales u;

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

    -- Estado de la cache, leido ya con el recurso reservado
    DECLARE @version INT, @pendiente DATETIME2(3), @c_ultimo DATETIME2(3), @c_primero DATETIME2(3), @c_parametros VARBINARY(32);
    SELECT @version = e.calculo_version, @pendiente = e.calculo_pendiente_desde, @c_ultimo = e.calculo_ultimo
    FROM planta.Equipos e WHERE e.equipo_num = @equipo_num;
    SELECT @c_primero = MIN(b.inicio) FROM planta.BloquesEstado b WHERE b.equipo_num = @equipo_num AND b.clase = 'R';
    SELECT @c_parametros = TRY_CONVERT(VARBINARY(32), SUBSTRING(c.motivo_inicio, 8, 64), 2)
    FROM mantenimiento.CiclosMotor c
    WHERE c.equipo_num = @equipo_num AND c.clase = 'E' AND c.ciclo = 1 AND LEFT(c.motivo_inicio, 7) = N'HUELLA:';

    IF @desde_cambio IS NOT NULL AND (@pendiente IS NULL OR @desde_cambio < @pendiente)
        SET @pendiente = @desde_cambio;

    -- Rango de registros: toda ventana del equipo trae CORRIENTE o ESTADO (seg_marcha)
    DECLARE @primero DATETIME2(3), @ultimo DATETIME2(3);
    SELECT @primero = MIN(CAST(l.instante AS DATETIME2(3))), @ultimo = MAX(CAST(l.instante AS DATETIME2(3)))
    FROM red.LecturasInversor5Min l
    WHERE l.equipo_num = @equipo_num;

    -- Sin registros: cache vacia
    IF @primero IS NULL
    BEGIN
        DELETE FROM planta.BloquesEstado WHERE equipo_num = @equipo_num AND clase IN ('R', 'T');
        DELETE FROM mantenimiento.CiclosMotor   WHERE equipo_num = @equipo_num AND clase = 'E';
        UPDATE planta.Equipos
        SET calculo_ultimo = NULL,
            calculo_pendiente_desde = CASE WHEN ISNULL(calculo_version, 0) = ISNULL(@version, 0) THEN NULL ELSE calculo_pendiente_desde END
        WHERE equipo_num = @equipo_num;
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
            SELECT TOP (1) b.ciclo FROM planta.BloquesEstado b
            WHERE b.equipo_num = @equipo_num AND b.clase = 'R' AND b.inicio < @t
            ORDER BY b.inicio DESC);
        IF @ciclo_t IS NOT NULL
        BEGIN
            SELECT @s0 = c.inicio FROM mantenimiento.CiclosMotor c WHERE c.equipo_num = @equipo_num AND c.clase = 'E' AND c.ciclo = @ciclo_t;
            IF @s0 IS NOT NULL
            BEGIN
                SET @c0 = @ciclo_t;
                SET @b0 = 1 + ISNULL((SELECT MAX(b.bloque) FROM planta.BloquesEstado b
                                      WHERE b.equipo_num = @equipo_num AND b.clase = 'T' AND b.inicio < @s0), 0);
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
           CAST(TRY_CAST(th.valor AS DECIMAL(9,4)) * 60 AS INT),
           TRY_CAST(cc.valor AS DECIMAL(18,6)),
           TRY_CAST(pe.valor AS DECIMAL(9,4))
    FROM (SELECT CAST('0001-01-01' AS DATETIME2(3)) AS desde
          UNION
          SELECT q.desde FROM @pp q WHERE q.desde > '0001-01-01') d
    OUTER APPLY (SELECT TOP (1) q.valor FROM @pp q WHERE q.clave = 'TOLERANCIA_HUECO_MIN'
                 ORDER BY CASE WHEN q.desde <= d.desde AND (q.hasta IS NULL OR q.hasta > d.desde) THEN 0 ELSE 1 END,
                          CASE WHEN q.ambito = 'EQUIPO' THEN 0 ELSE 1 END, q.desde DESC) th
    OUTER APPLY (SELECT TOP (1) q.valor FROM @pp q WHERE q.clave = 'CORRIENTE_CERO_MAX'
                 ORDER BY CASE WHEN q.desde <= d.desde AND (q.hasta IS NULL OR q.hasta > d.desde) THEN 0 ELSE 1 END,
                          CASE WHEN q.ambito = 'EQUIPO' THEN 0 ELSE 1 END, q.desde DESC) cc
    OUTER APPLY (SELECT TOP (1) q.valor FROM @pp q WHERE q.clave = 'PORCENTAJE_EVENTO'
                 ORDER BY CASE WHEN q.desde <= d.desde AND (q.hasta IS NULL OR q.hasta > d.desde) THEN 0 ELSE 1 END,
                          CASE WHEN q.ambito = 'EQUIPO' THEN 0 ELSE 1 END, q.desde DESC) pe;
    -- #man: intervenciones de mantenimiento del equipo (cubren tramos y, con reinicia_ciclo, reinician el ciclo)
    CREATE TABLE #man (ini DATETIME2(3) NOT NULL, fin DATETIME2(3) NOT NULL, corte DATETIME2(3) NULL);
    INSERT INTO #man (ini, fin, corte)
    SELECT i.fecha_inicio, ISNULL(i.fecha_fin, i.fecha_inicio),
           CASE WHEN i.reinicia_ciclo = 1 THEN ISNULL(i.fecha_corte_ciclo, ISNULL(i.fecha_fin, i.fecha_inicio)) END
    FROM mantenimiento.Intervenciones i
    WHERE i.equipo_num = @equipo_num;
    -- #ub: donde esta el equipo (caja, sistema) para rotular un hueco con su interrupcion (nodo = caja)
    CREATE TABLE #ub (caja_num SMALLINT NULL, sistema_id SMALLINT NULL);
    INSERT INTO #ub (caja_num, sistema_id)
    SELECT DISTINCT c.caja_num, c.sistema_id
    FROM (SELECT DISTINCT li.inversor_num         -- por SONDA: inversores donde el equipo dio lecturas atribuidas
          FROM red.LecturasInversor5Min li
          WHERE li.equipo_num = @equipo_num AND (@desde_cambio IS NULL OR li.instante >= @desde_cambio)) h
    JOIN red.Inversores iv ON iv.inversor_num = h.inversor_num
    JOIN red.Cajas c ON c.caja_num = iv.caja_num;
    -- Planta del equipo: la de su sistema; si no tiene, la de sus cajas
    DECLARE @planta_num TINYINT = COALESCE(
        (SELECT TOP (1) se.planta_num FROM planta.Equipos e JOIN planta.Sistemas s ON s.sistema_id = e.sistema_id JOIN planta.Secciones se ON se.seccion_id = s.seccion_id
         WHERE e.equipo_num = @equipo_num),
        (SELECT TOP (1) se.planta_num FROM #ub u JOIN planta.Sistemas s ON s.sistema_id = u.sistema_id JOIN planta.Secciones se ON se.seccion_id = s.seccion_id));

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
    -- Columnstore vacio (filtro imposible): habilita el modo batch en las funciones de ventana de la clasificacion. No guarda datos.
    CREATE NONCLUSTERED COLUMNSTORE INDEX ncci_r ON #r (event_time) WHERE marca = 0 AND marca = 1;
    -- Cada ventana del equipo se abre en sus variables (misma conversion que dbo.fn_vx_lecturas_equipo); NIVEL_BATERIA no forma registros ni marcas.
    INSERT INTO #r (event_time, corriente, estado, marca)
    SELECT CAST(l.instante AS DATETIME2(3)),
           MAX(CASE WHEN w.codigo = 'CORRIENTE_MOTOR' THEN CAST(w.valor AS DECIMAL(18,6)) END),
           MAX(CASE WHEN w.codigo = 'ESTADO_MOTOR'    THEN CAST(w.valor AS DECIMAL(18,6)) END),
           MAX(CASE WHEN um.habilitado = 1 AND (CAST(w.valor AS DECIMAL(18,6)) > um.umbral_max OR CAST(w.valor AS DECIMAL(18,6)) < um.umbral_min) THEN 1 ELSE 0 END)
    FROM red.LecturasInversor5Min l
    JOIN red.Inversores iv ON iv.inversor_num = l.inversor_num
    CROSS APPLY (VALUES
        ('CORRIENTE_MOTOR',    l.corr_prom_ca / 100.0),
        ('VOLTAJE_MOTOR',      l.volt_sal_prom_dv / 10.0),
        ('FRECUENCIA_SALIDA',  l.frec_prom_chz / 100.0),
        ('POTENCIA_MOT',       l.pot_prom_w / 1000.0),
        ('TEMPERATURA_MOT',    l.temp_motor_prom_dc / 10.0),
        ('ESTADO_MOTOR',       CASE WHEN l.seg_marcha > 0 THEN 1.0 ELSE 0.0 END),
        ('BUS_DC',             CAST(l.bus_dc_prom_v AS FLOAT)),
        ('PAR_PCT',            l.par_prom_dpct / 10.0),
        ('SOBRECARGA_TERMICA', l.sobrecarga_max_dpct / 10.0),
        ('PICO_CORRIENTE',     l.corr_pico_arranque_ca / 100.0),
        ('T_DISIPADOR',        CAST(l.t_disipador_max_c AS FLOAT))
    ) AS w (codigo, valor)
    JOIN red.Variables v ON v.codigo = w.codigo
    OUTER APPLY (SELECT TOP (1) x.habilitado, x.umbral_min, x.umbral_max
                 FROM (SELECT 1 AS orden, k.habilitado, k.umbral_min, k.umbral_max
                       FROM red.Umbrales k
                       WHERE k.ambito = 'INVERSOR' AND k.inversor_num = l.inversor_num AND k.variable_num = v.variable_num
                         AND k.vigente_desde <= l.instante AND (k.vigente_hasta IS NULL OR k.vigente_hasta > l.instante)
                       UNION ALL
                       SELECT 2, k.habilitado, k.umbral_min, k.umbral_max
                       FROM red.Umbrales k
                       WHERE k.ambito = 'MODELO' AND k.modelo_inversor_id = iv.modelo_inversor_id AND k.variable_num = v.variable_num
                         AND k.vigente_desde <= l.instante AND (k.vigente_hasta IS NULL OR k.vigente_hasta > l.instante)
                       UNION ALL
                       SELECT 3, CAST(ISNULL(TRY_CAST(JSON_VALUE(CASE WHEN ISJSON(v.ajustes) = 1 THEN v.ajustes END, '$.HABILITADO') AS INT), 0) AS BIT),
                              TRY_CAST(JSON_VALUE(CASE WHEN ISJSON(v.ajustes) = 1 THEN v.ajustes END, '$.UMBRAL_MIN') AS DECIMAL(18,6)),
                              TRY_CAST(JSON_VALUE(CASE WHEN ISJSON(v.ajustes) = 1 THEN v.ajustes END, '$.UMBRAL_MAX') AS DECIMAL(18,6))
                       WHERE JSON_VALUE(CASE WHEN ISJSON(v.ajustes) = 1 THEN v.ajustes END, '$.UMBRAL_MIN') IS NOT NULL
                          OR JSON_VALUE(CASE WHEN ISJSON(v.ajustes) = 1 THEN v.ajustes END, '$.UMBRAL_MAX') IS NOT NULL
                          OR JSON_VALUE(CASE WHEN ISJSON(v.ajustes) = 1 THEN v.ajustes END, '$.HABILITADO') IS NOT NULL) x
                 WHERE EXISTS (SELECT 1 FROM @uv uv WHERE uv.variable_num = v.variable_num)
                 ORDER BY x.orden) um
    WHERE l.equipo_num = @equipo_num AND l.instante >= @s0 AND l.instante <= @ultimo
      AND w.valor IS NOT NULL AND v.codigo <> 'NIVEL_BATERIA'
    GROUP BY CAST(l.instante AS DATETIME2(3))
    OPTION (MAXDOP 1);
    -- POSTURA de la baliza como fuente de EVENTO: el registro que cae dentro de un ACOSTADO del equipo lleva marca (lo da el evento, sin tiempos fijos).
    UPDATE r SET marca = 1
    FROM #r r
    WHERE r.marca = 0
      AND EXISTS (SELECT 1 FROM bandeja.EventosInversor p
                  WHERE p.equipo_num = @equipo_num AND p.tipo = 'POSTURA' AND p.postura = 'ACOSTADO'
                    AND p.instante <= r.event_time AND (p.fin IS NULL OR p.fin > r.event_time));
    UPDATE r SET tol_seg = p.tol_seg, cz = p.cz, pe = p.pe
    FROM #r r
    CROSS APPLY (SELECT TOP (1) b.tol_seg, b.cz, b.pe FROM #pb b WHERE b.desde <= r.event_time ORDER BY b.desde DESC) p;

    -- ---------------- Clasificacion ----------------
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
        segmento        VARCHAR(15) COLLATE DATABASE_DEFAULT NULL,
        regla           VARCHAR(60) COLLATE DATABASE_DEFAULT NULL,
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
    UPDATE c SET regla = LEFT('1 sin senal: ' + q.clase, 60)
    FROM #c c
    CROSS APPLY (SELECT TOP (1) i.clase
                 FROM red.EventosRed i
                 WHERE i.tipo = 'ENERGIA' AND i.inicio <= c.fin AND ISNULL(i.fin, '9999-12-31') >= c.event_time
                   AND ((i.alcance = 'PLANTA' AND i.planta_num = @planta_num)
                        OR EXISTS (SELECT 1 FROM #ub u WHERE i.caja_num = u.caja_num OR (i.alcance = 'SISTEMA' AND i.sistema_id = u.sistema_id)))
                 ORDER BY i.inicio) q
    WHERE c.segmento = 'SIN_SENAL';

    -- bloque: cambia con el segmento o el ciclo, global desde b0. tramo: cambia tambien con la regla.
    CREATE TABLE #b (
        event_time DATETIME2(3) NOT NULL PRIMARY KEY,
        fin        DATETIME2(3) NULL,
        bloque     INT NOT NULL,
        tramo      INT NOT NULL,
        ciclo      INT NOT NULL,
        segmento   VARCHAR(15) COLLATE DATABASE_DEFAULT NOT NULL,
        regla      VARCHAR(60) COLLATE DATABASE_DEFAULT NOT NULL,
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
    DELETE FROM planta.BloquesEstado WHERE equipo_num = @equipo_num AND clase = 'R' AND (@parcial = 0 OR inicio >= @s0);
    DELETE FROM planta.BloquesEstado WHERE equipo_num = @equipo_num AND clase = 'T' AND (@parcial = 0 OR inicio >= @s0);
    DELETE FROM mantenimiento.CiclosMotor   WHERE equipo_num = @equipo_num AND clase = 'E' AND (@parcial = 0 OR ciclo >= @c0);

    INSERT INTO planta.BloquesEstado (equipo_num, clase, inicio, ciclo, reg_enc, reg_enc_marca, marca, sin_dato)
    SELECT @equipo_num, 'R', event_time, ciclo, reg_enc, reg_enc_marca, marca, sin_dato
    FROM #c;

    -- El ultimo registro no tiene tramo (le falta el siguiente)
    INSERT INTO planta.BloquesEstado (equipo_num, clase, inicio, ciclo, fin, bloque, segmento, regla, registros, marcas)
    SELECT @equipo_num, 'T', MIN(event_time), MIN(ciclo), MAX(fin), MIN(bloque), MIN(segmento), MIN(regla),
           COUNT(*), SUM(CAST(marca AS INT))
    FROM #b
    WHERE fin IS NOT NULL
    GROUP BY tramo;

    INSERT INTO mantenimiento.CiclosMotor (clase, equipo_num, ciclo, inicio, ultimo_registro, evento_desde, primera_marca)
    SELECT 'E', @equipo_num, ciclo, MIN(event_time), MAX(event_time),
           MIN(CASE WHEN en_evento = 1 THEN event_time END),
           MIN(CASE WHEN marca = 1 THEN event_time END)
    FROM #c
    GROUP BY ciclo;

    -- Huella de los parametros con que se calculo (ver DUDA DE DISENO en la cabecera)
    UPDATE mantenimiento.CiclosMotor SET motivo_inicio = CONCAT(N'HUELLA:', CONVERT(NVARCHAR(64), @parametros, 2))
    WHERE equipo_num = @equipo_num AND clase = 'E' AND ciclo = 1;

    -- Si las lecturas cambiaron durante el recalculo (version distinta), el trigger ya dejo pendiente_desde: se conserva para la siguiente vez
    UPDATE planta.Equipos
    SET calculo_ultimo = @ultimo,
        calculo_pendiente_desde = CASE WHEN ISNULL(calculo_version, 0) = ISNULL(@version, 0) THEN NULL ELSE calculo_pendiente_desde END
    WHERE equipo_num = @equipo_num;

    COMMIT TRANSACTION;
END
GO
