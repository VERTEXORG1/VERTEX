SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__sp_vx_resultados_individuales_recalcular.sql   (F07 / V041, 10/12/2026)
-- Mantiene dbo.ResultadosIndividuales (horas por motor y por CERO) a partir de DATOS REALES del sistema; nada se inventa:
--   * HORAS_CICLO (entidad MOTOR): horas en marcha del ciclo vigente (dbo.ContadoresCicloMotor activo = 1) = SUM(seg_marcha)/3600 de
--     dbo.LecturasInversor5min del CERO (Equipos.equipo_num) con instante > inicio_ciclo y <= corte. Un CERO que no envia lecturas
--     (apagado, en banco) da 0 h. Lo leen vw_EstadoMotores y sp_vx_get_estado_datos (@motor_id).
--   * HORAS_EQUIPO_AGREGADO (entidad EQUIPO): horas en marcha acumuladas del CERO = SUM(seg_marcha)/3600 de sus lecturas. Solo CEROS con
--     lecturas. INCREMENTAL: suma el valor vigente + las lecturas posteriores a su period_end (no relee lo ya procesado).
--     Lo leen sp_vx_get_estado_datos (@equipo_id) y sp_vx_get_horas_motor.
-- Versionado (como esperan los lectores: is_current = 1 es el vigente, UX_ResultadoVigente* garantiza uno solo): si el valor o el inicio
-- cambian, el vigente pasa a is_current = 0 y se inserta la version siguiente (version_number + 1, previous_version_id); si no cambia
-- nada solo se adelanta period_end del ciclo (no se crea version). Re-ejecutable: sin lecturas nuevas no escribe nada.
-- Filas derivadas, no precargadas (precargado_demo = 0), estado_confianza PROVISIONAL (nadie las ha validado), unidad HORAS, execution_id NULL.
-- Parametros: @equipo_id (NULL = todos los CEROS), @hasta (tope del "ahora": guiones de minado por lote; NULL = ultima lectura),
--             @completo = 1 ignora el valor vigente y recalcula desde las lecturas (para recuperar lecturas tardias), @silencioso = 1 sin resumen.
-- [V042] Ademas actualiza dbo.ContadoresCicloMotor.horas_acumuladas (activo = 1) con el MISMO valor de HORAS_CICLO (DECIMAL(12,4)); cerrados no se tocan.
-- Devuelve: versiones_nuevas, cursos_adelantados, sin_cambios.
-- IntervalosFuncionamiento NO se toca: esta CONGELADA desde V021 (la marcha sale de SesionesMarcha por vw_IntervalosFuncionamiento).
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_resultados_individuales_recalcular
    @equipo_id  UNIQUEIDENTIFIER = NULL,
    @hasta      DATETIME2(0)     = NULL,
    @completo   BIT              = 0,
    @silencioso BIT              = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @corte DATETIME2(0) = (SELECT MAX(l.instante) FROM dbo.LecturasInversor5min l WHERE @hasta IS NULL OR l.instante <= @hasta);
    DECLARE @nuevas INT = 0, @adel INT = 0, @sin INT = 0;
    IF @corte IS NULL
    BEGIN
        IF @silencioso = 0 SELECT 0 AS versiones_nuevas, 0 AS cursos_adelantados, 0 AS sin_cambios;
        RETURN;
    END
    CREATE TABLE #c (entidad_tipo VARCHAR(10) COLLATE DATABASE_DEFAULT NOT NULL, motor_id UNIQUEIDENTIFIER NULL, equipo_id UNIQUEIDENTIFIER NULL, tipo_resultado VARCHAR(30) COLLATE DATABASE_DEFAULT NOT NULL,
                     ps DATETIME2(3) NOT NULL, pe DATETIME2(3) NOT NULL, valor DECIMAL(18, 6) NOT NULL,
                     v_id UNIQUEIDENTIFIER NULL, v_ver INT NULL, v_ps DATETIME2(3) NULL, v_val DECIMAL(18, 6) NULL, v_pe DATETIME2(3) NULL, accion VARCHAR(8) COLLATE DATABASE_DEFAULT NULL);
    -- HORAS_CICLO: recalculo total del ciclo vigente (una fila por contador activo)
    INSERT INTO #c (entidad_tipo, motor_id, equipo_id, tipo_resultado, ps, pe, valor)
    SELECT 'MOTOR', k.motor_id, NULL, 'HORAS_CICLO', CAST(k.inicio_ciclo AS DATETIME2(3)), CAST(@corte AS DATETIME2(3)),
           CAST(ISNULL(s.seg, 0) / 3600.0 AS DECIMAL(18, 6))
    FROM dbo.ContadoresCicloMotor k
    OUTER APPLY (SELECT SUM(l.seg_marcha) AS seg
                 FROM (SELECT l.instante, MAX(CAST(l.seg_marcha AS BIGINT)) AS seg_marcha   -- tiempo de reloj: un CERO leido en 2 tomas a la vez cuenta una sola vez
                       FROM dbo.LecturasInversor5min l JOIN dbo.Equipos q ON q.equipo_num = l.equipo_num
                       WHERE q.equipo_id = k.equipo_id AND l.instante > k.inicio_ciclo AND l.instante <= @corte
                       GROUP BY l.instante) l) s
    WHERE k.activo = 1 AND k.inicio_ciclo < @corte AND (@equipo_id IS NULL OR k.equipo_id = @equipo_id);
    -- vigente del motor: el de mayor version entre los is_current = 1; v_ver = ultima version de la serie (vigente o no)
    UPDATE c SET v_id = r.resultado_id, v_ps = r.period_start, v_val = r.valor, v_pe = r.period_end,
                 v_ver = (SELECT MAX(x.version_number) FROM dbo.ResultadosIndividuales x WHERE x.entidad_tipo = 'MOTOR' AND x.motor_id = c.motor_id AND x.tipo_resultado = c.tipo_resultado)
    FROM #c c
    CROSS APPLY (SELECT TOP (1) r1.resultado_id, r1.period_start, r1.valor, r1.period_end FROM dbo.ResultadosIndividuales r1
                 WHERE r1.entidad_tipo = 'MOTOR' AND r1.motor_id = c.motor_id AND r1.tipo_resultado = c.tipo_resultado AND r1.is_current = 1
                 ORDER BY r1.version_number DESC) r;
    -- HORAS_EQUIPO_AGREGADO: incremental (vigente + lecturas posteriores a su period_end); solo CEROS con lecturas nuevas
    INSERT INTO #c (entidad_tipo, motor_id, equipo_id, tipo_resultado, ps, pe, valor, v_id, v_ver, v_ps, v_val, v_pe)
    SELECT 'EQUIPO', NULL, q.equipo_id, 'HORAS_EQUIPO_AGREGADO',
           CAST(CASE WHEN @completo = 1 OR v.period_start IS NULL THEN DATEADD(MINUTE, -5, MIN(l.instante)) ELSE v.period_start END AS DATETIME2(3)),
           CAST(MAX(l.instante) AS DATETIME2(3)),
           CAST(CASE WHEN @completo = 1 THEN 0 ELSE ISNULL(v.valor, 0) END + SUM(CAST(l.seg_marcha AS BIGINT)) / 3600.0 AS DECIMAL(18, 6)),
           v.resultado_id, v.version_number, CAST(v.period_start AS DATETIME2(3)), v.valor, CAST(v.period_end AS DATETIME2(3))
    FROM (SELECT q.equipo_id, l.instante, MAX(CAST(l.seg_marcha AS BIGINT)) AS seg_marcha   -- tiempo de reloj: MAX entre las tomas que leen el CERO a la vez
          FROM dbo.LecturasInversor5min l JOIN dbo.Equipos q ON q.equipo_num = l.equipo_num
          WHERE l.instante <= @corte AND (@equipo_id IS NULL OR q.equipo_id = @equipo_id)
          GROUP BY q.equipo_id, l.instante) l
    JOIN dbo.Equipos q ON q.equipo_id = l.equipo_id
    LEFT JOIN dbo.ResultadosIndividuales v ON v.entidad_tipo = 'EQUIPO' AND v.equipo_id = q.equipo_id AND v.tipo_resultado = 'HORAS_EQUIPO_AGREGADO' AND v.is_current = 1
    WHERE l.instante > COALESCE(CASE WHEN @completo = 1 THEN NULL ELSE v.period_end END, CAST('0001-01-02' AS DATETIME2(0)))
    GROUP BY q.equipo_id, v.resultado_id, v.version_number, v.period_start, v.valor, v.period_end;
    UPDATE #c SET accion = CASE WHEN v_id IS NULL THEN 'NUEVA' WHEN v_ps = ps AND v_val = valor THEN 'IGUAL' ELSE 'VERSION' END;
    BEGIN TRANSACTION;
    DECLARE @lock INT;
    EXEC @lock = sp_getapplock @Resource = 'vx_resultados_individuales', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 20000;
    IF @lock < 0
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50409, N'OCUPADO: otro calculo de resultados individuales esta en curso.', 1;
    END
    -- [V042] horas_acumuladas del contador ACTIVO = el mismo valor de HORAS_CICLO (horas por reloj desde inicio_ciclo; CERO doble cuenta una vez).
    --        Solo contadores activos (los cerrados no se tocan); se escribe aunque la accion sea IGUAL, y solo si el valor cambia.
    UPDATE k SET horas_acumuladas = CAST(c.valor AS DECIMAL(12, 4))
    FROM dbo.ContadoresCicloMotor k JOIN #c c ON c.entidad_tipo = 'MOTOR' AND c.tipo_resultado = 'HORAS_CICLO' AND c.motor_id = k.motor_id
    WHERE k.activo = 1 AND k.horas_acumuladas <> CAST(c.valor AS DECIMAL(12, 4));
    -- sin cambio de valor: solo se adelanta el fin del periodo
    UPDATE r SET period_end = c.pe
    FROM dbo.ResultadosIndividuales r JOIN #c c ON c.v_id = r.resultado_id
    WHERE c.accion = 'IGUAL' AND r.period_end < c.pe;
    SET @adel = @@ROWCOUNT;
    SELECT @sin = COUNT(*) FROM #c WHERE accion = 'IGUAL';
    -- version nueva: el vigente deja de serlo (antes del INSERT: indice unico filtrado) y entra la siguiente
    UPDATE r SET is_current = 0
    FROM dbo.ResultadosIndividuales r JOIN #c c ON c.accion = 'VERSION' AND r.is_current = 1 AND r.tipo_resultado = c.tipo_resultado
         AND ((c.entidad_tipo = 'MOTOR' AND r.entidad_tipo = 'MOTOR' AND r.motor_id = c.motor_id) OR (c.entidad_tipo = 'EQUIPO' AND r.entidad_tipo = 'EQUIPO' AND r.equipo_id = c.equipo_id));
    INSERT INTO dbo.ResultadosIndividuales (resultado_id, execution_id, entidad_tipo, motor_id, equipo_id, period_start, period_end, tipo_resultado,
                                            estado_confianza, estado_actualidad, valor, unidad, version_number, is_current, previous_version_id, precargado_demo, creado_en)
    SELECT NEWID(), NULL, c.entidad_tipo, c.motor_id, c.equipo_id, c.ps, c.pe, c.tipo_resultado,
           'PROVISIONAL', 'ACTUALIZADO', c.valor, 'HORAS', ISNULL(c.v_ver, 0) + 1, 1, c.v_id, 0, SYSUTCDATETIME()
    FROM #c c WHERE c.accion IN ('NUEVA', 'VERSION');
    SET @nuevas = @@ROWCOUNT;
    COMMIT TRANSACTION;
    IF @silencioso = 0 SELECT @nuevas AS versiones_nuevas, @adel AS cursos_adelantados, @sin AS sin_cambios;
END
GO
