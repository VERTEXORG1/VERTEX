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
-- R__sp_vx_resumen_estados_cache_v2.sql  (F07, esquema v2; version de R__sp_vx_resumen_estados_cache.sql)
-- ESCRITA, SIN APLICAR. Mismos parametros, columnas, tipos y orden que dbo.sp_vx_resumen_estados_v2, leidos de la cache (v2.BloquesEstado + v2.CiclosMotor) en vez de
-- clasificar las lecturas en cada consulta. Numeros de ciclo relativos (1 = el ciclo que contiene el inicio del periodo); 'completo' = lo cierra un ciclo posterior.
-- MAPEO: EstadoTramos -> v2.BloquesEstado clase 'T' (inicio, fin, ciclo, bloque, segmento, regla, registros, marcas); EstadoRegistros -> clase 'R' (inicio = event_time,
--   reg_enc, reg_enc_marca, marca, sin_dato); EstadoCiclos -> v2.CiclosMotor clase 'E' (ciclo, inicio, ultimo_registro, evento_desde, primera_marca);
--   EstadoCalculo -> v2.Equipos.calculo_ultimo / calculo_pendiente_desde / calculo_version.
-- CAMBIOS: el equipo se pide por codigo (igual); ya no hay EstadoCalculo.ultimo_segmento ni primer_registro ni huella de parametros: el estado_actual sale del ultimo
--   bloque T con inicio <= @hasta y la cache se considera al dia si calculo_pendiente_desde IS NULL y calculo_ultimo = ultimo registro del equipo
--   (calculo_version no se compara: ver duda de diseno en el informe). Si no esta al dia llama a dbo.sp_vx_estados_recalcular_v2 @equipo_num (NO ESCRITO en este encargo: la
--   version vieja recibe equipo_id guid). Sin lecturas con periodo: dbo.sp_vx_resumen_estados_sin_lecturas_v2 (tampoco existe aun).
-- REVERSA: DROP PROCEDURE dbo.sp_vx_resumen_estados_cache_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_resumen_estados_cache_v2
    @equipo_codigo VARCHAR(30),
    @desde         DATETIME2(3) = NULL,
    @hasta         DATETIME2(3) = NULL,
    @dias          INT          = NULL,
    @detalle       BIT          = 0,
    @ciclos        BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @equipo_num SMALLINT = (SELECT equipo_num FROM v2.Equipos WHERE codigo = @equipo_codigo AND activo = 1);
    IF @equipo_num IS NULL
    BEGIN
        RAISERROR('Equipo no encontrado.', 16, 1);
        RETURN;
    END
    DECLARE @eq_txt VARCHAR(40) = CAST(@equipo_num AS VARCHAR(40));
    IF NOT EXISTS (SELECT 1 FROM v2.Parametros WHERE clave = 'PORCENTAJE_EVENTO' AND vigente_hasta IS NULL AND (ambito = 'GLOBAL' OR (ambito = 'EQUIPO' AND ambito_id = @eq_txt)))
       OR NOT EXISTS (SELECT 1 FROM v2.Parametros WHERE clave = 'TOLERANCIA_HUECO_MIN' AND vigente_hasta IS NULL AND (ambito = 'GLOBAL' OR (ambito = 'EQUIPO' AND ambito_id = @eq_txt)))
       OR NOT EXISTS (SELECT 1 FROM v2.Parametros WHERE clave = 'CORRIENTE_CERO_MAX' AND vigente_hasta IS NULL AND (ambito = 'GLOBAL' OR (ambito = 'EQUIPO' AND ambito_id = @eq_txt)))
    BEGIN
        RAISERROR('Faltan parametros del calculo (PORCENTAJE_EVENTO, TOLERANCIA_HUECO_MIN, CORRIENTE_CERO_MAX) en v2.Parametros.', 16, 1);
        RETURN;
    END

    DECLARE @primero DATETIME2(3), @ultimo DATETIME2(3);
    SELECT @primero = MIN(instante), @ultimo = MAX(instante) FROM v2.LecturasInversor5min WHERE equipo_num = @equipo_num;

    IF @primero IS NULL
    BEGIN
        IF @desde IS NULL AND @dias IS NOT NULL AND @hasta IS NOT NULL SET @desde = DATEADD(DAY, -@dias, @hasta);
        IF @desde IS NOT NULL AND @hasta IS NOT NULL AND @hasta > @desde
        BEGIN
            EXEC dbo.sp_vx_resumen_estados_sin_lecturas_v2 @equipo_num, @equipo_codigo, @desde, @hasta, @detalle, @ciclos;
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
    IF NOT EXISTS (SELECT 1 FROM v2.Equipos WHERE equipo_num = @equipo_num AND calculo_pendiente_desde IS NULL AND calculo_ultimo = @ultimo)
        EXEC dbo.sp_vx_estados_recalcular_v2 @equipo_num = @equipo_num;

    -- Lectura con el recurso del equipo en modo compartido
    DECLARE @recurso NVARCHAR(255) = CONCAT(N'vx_estados_', @equipo_num);
    DECLARE @lock INT;
    BEGIN TRANSACTION;
    EXEC @lock = sp_getapplock @Resource = @recurso, @LockMode = 'Shared', @LockOwner = 'Transaction', @LockTimeout = 25000;
    IF @lock < 0
    BEGIN
        ROLLBACK TRANSACTION;
        RAISERROR('El calculo de estados del equipo esta ocupado. Intente de nuevo.', 16, 1);
        RETURN;
    END

    -- Historia: inicio del ciclo que contiene @desde. Su ciclo es el 1 de esta consulta.
    DECLARE @historia DATETIME2(3), @ciclo_base INT;
    SELECT TOP (1) @historia = inicio, @ciclo_base = ciclo
    FROM v2.CiclosMotor
    WHERE clase = 'E' AND equipo_num = @equipo_num AND inicio <= @desde
    ORDER BY inicio DESC;
    IF @historia IS NULL SELECT @historia = @primero, @ciclo_base = 1;

    DECLARE @desde_reg DATETIME2(3) =
        (SELECT MAX(inicio) FROM v2.BloquesEstado WHERE equipo_num = @equipo_num AND clase = 'R' AND inicio <= @desde);
    IF @desde_reg IS NULL SET @desde_reg = @desde;

    -- Tramos que tocan el periodo, recortados (a, b)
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
                ELSE (SELECT COUNT(*) FROM v2.BloquesEstado r
                      WHERE r.equipo_num = @equipo_num AND r.clase = 'R' AND r.marca = 1
                        AND r.inicio >= CASE WHEN t.inicio > @desde_reg THEN t.inicio ELSE @desde_reg END
                        AND r.inicio <  CASE WHEN t.fin < @hasta THEN t.fin ELSE @hasta END) END
    FROM v2.BloquesEstado t
    WHERE t.equipo_num = @equipo_num AND t.clase = 'T' AND t.fin > @desde AND t.inicio < @hasta;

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
        (SELECT TOP (1) segmento FROM v2.BloquesEstado
         WHERE equipo_num = @equipo_num AND clase = 'T' AND inicio <= @hasta ORDER BY inicio DESC) AS estado_actual,
        (SELECT COUNT(*) FROM v2.BloquesEstado
         WHERE equipo_num = @equipo_num AND clase = 'R' AND sin_dato = 1 AND inicio >= @desde AND inicio <= @hasta) AS registros_sin_corriente_ni_estado,
        ISNULL(SUM(CASE WHEN segmento = 'SIN_SENAL'     THEN DATEDIFF_BIG(SECOND, a, b) END), 0) / 60.0 AS min_sin_senal
    FROM #p;

    -- ---------------- 2) Ciclos que tocan el periodo ----------------
    SELECT
        x.ciclo - @ciclo_base + 1 AS ciclo,
        c.inicio,
        u.inicio        AS ultimo_registro,
        u.reg_enc       AS registros_encendido,
        u.reg_enc_marca AS registros_encendido_con_evento,
        CAST(CASE WHEN u.reg_enc > 0
                  THEN u.reg_enc_marca * 100.0 / u.reg_enc END AS DECIMAL(9,4)) AS porcentaje,
        CAST(CASE WHEN c.evento_desde <= @hasta THEN 1 ELSE 0 END AS BIT) AS estado_evento,
        CASE WHEN c.evento_desde  <= @hasta THEN c.evento_desde  END AS estado_evento_desde,
        CASE WHEN c.primera_marca <= @hasta THEN c.primera_marca END AS primera_marca
    FROM (SELECT DISTINCT ciclo FROM #p) x
    JOIN v2.CiclosMotor c ON c.clase = 'E' AND c.equipo_num = @equipo_num AND c.ciclo = x.ciclo
    CROSS APPLY (
        SELECT TOP (1) r.inicio, r.reg_enc, r.reg_enc_marca
        FROM v2.BloquesEstado r
        WHERE r.equipo_num = @equipo_num AND r.clase = 'R'
          AND r.inicio >= c.inicio
          AND r.inicio <= CASE WHEN c.ultimo_registro < @hasta THEN c.ultimo_registro ELSE @hasta END
        ORDER BY r.inicio DESC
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
               CAST(CASE WHEN EXISTS (SELECT 1 FROM v2.CiclosMotor x WHERE x.clase = 'E' AND x.equipo_num = @equipo_num AND x.ciclo > t.ciclo)
                         THEN 1 ELSE 0 END AS BIT) AS completo,
               ISNULL(SUM(CASE WHEN segmento = 'ENCENDIDO'     THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_encendido,
               ISNULL(SUM(CASE WHEN segmento = 'APAGADO'       THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_apagado,
               ISNULL(SUM(CASE WHEN segmento = 'EVENTO'        THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_evento,
               ISNULL(SUM(CASE WHEN segmento = 'MANTENIMIENTO' THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_mantenimiento,
               ISNULL(SUM(CASE WHEN segmento = 'SIN_SENAL'     THEN DATEDIFF_BIG(SECOND, inicio, fin) END), 0) / 60.0 AS min_sin_senal
        FROM v2.BloquesEstado t
        WHERE t.equipo_num = @equipo_num AND t.clase = 'T' AND t.ciclo BETWEEN @ciclo_min AND @ciclo_max
        GROUP BY t.ciclo
        ORDER BY t.ciclo;

        SELECT MIN(inicio) AS inicio, MAX(fin) AS fin, MIN(segmento) AS segmento,
               MIN(ciclo) - @ciclo_base + 1 AS ciclo,
               CASE WHEN MIN(regla) = MAX(regla) THEN MIN(regla)
                    ELSE CONCAT(MIN(regla), ' / ', MAX(regla)) END AS regla,
               SUM(marcas) AS marcas
        FROM v2.BloquesEstado
        WHERE equipo_num = @equipo_num AND clase = 'T' AND ciclo BETWEEN @ciclo_min AND @ciclo_max
        GROUP BY bloque
        ORDER BY bloque;
    END

    COMMIT TRANSACTION;
END
GO
