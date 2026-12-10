-- 10_calendario_programa.sql (minado L2 jul-ago): calendario (L1 y L4 APAGADAS fijas; L2, L3, L5, L6 ACTIVAS; sin rotacion, dec. 117), capacidad de L2 coherente con el plan,
-- umbral de CORRIENTE_MOTOR del modelo (para que el sistema avise SOBRECORRIENTE) y los 3 lotes de L2 cargados al programa como PROGRAMADO (julio: A y B; agosto: C).
-- Solo procedimientos sp_vx_*. Una transaccion; guarda al final.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
--#INCLUDE plan_L2.inc.sql
DECLARE @dp UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1'), @adm UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @dp IS NULL OR @adm IS NULL THROW 50404, N'Falta director.produccion1 o admin.', 1;
IF (SELECT COUNT(*) FROM dbo.Lineas WHERE numero BETWEEN 1 AND 6) <> 6 THROW 50404, N'Faltan lineas.', 1;
IF EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE linea = 2) OR EXISTS (SELECT 1 FROM dbo.CalendarioLineas WHERE desde < @t1 AND ISNULL(hasta, '9999-12-31') > @t0)
    THROW 50005, N'Julio o agosto no estan vacios: corre antes 00_vaciar.', 1;
BEGIN TRAN;
DECLARE @mot NVARCHAR(300) = N'Minado L2 jul-ago: L1 y L4 apagadas fijas, sin rotacion (dec. 117)';
DECLARE @n INT = 1, @lid UNIQUEIDENTIFIER, @est VARCHAR(20);
WHILE @n <= 6
BEGIN
    SET @lid = (SELECT linea_id FROM dbo.Lineas WHERE numero = @n);
    SET @est = CASE WHEN @n IN (1, 4) THEN 'APAGADA_PROGRAMA' ELSE 'ACTIVA' END;
    EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @t0, @estado = @est, @motivo = @mot, @origen = 'MINADO';
    SET @n += 1;
END
PRINT '# calendario listo (L1 y L4 apagadas; L2, L3, L5, L6 activas)';
-- Capacidad de L2 (piezas/min) tal que duracion = m2 x 1,10 / (cap x area x 60 x 0,85) cuadre con las horas del plan (A: 60x60; B y C comparten 30x60: promedio)
DECLARE @l2 UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = 2), @cA DECIMAL(7, 2), @cBC DECIMAL(7, 2);
SELECT @cA = CAST(ROUND(m2 * 1.10 / (DATEDIFF(MINUTE, ini, fin) / 60.0 * 0.36 * 60 * 0.85), 2) AS DECIMAL(7, 2)) FROM #plan WHERE letra = 'A';
SELECT @cBC = CAST(ROUND(AVG(m2 * 1.10 / (DATEDIFF(MINUTE, ini, fin) / 60.0 * 0.18 * 60 * 0.85)), 2) AS DECIMAL(7, 2)) FROM #plan WHERE letra IN ('B', 'C');
EXEC dbo.sp_vx_capacidad_linea_formato_guardar @actor_id = @dp, @linea_id = @l2, @piezas_min = @cA, @formato = N'60x60', @vigente_desde = '2026-07-01', @instante = '2026-06-20T15:00:00';
EXEC dbo.sp_vx_capacidad_linea_formato_guardar @actor_id = @dp, @linea_id = @l2, @piezas_min = @cBC, @formato = N'30x60', @vigente_desde = '2026-07-01', @instante = '2026-06-20T15:00:00';
PRINT '# capacidad de L2: 60x60=' + CAST(@cA AS VARCHAR(12)) + ' pz/min, 30x60=' + CAST(@cBC AS VARCHAR(12)) + ' pz/min';
-- Umbral de corriente del motor (modelo GA500): 2,4 A; la corriente normal maxima del modelo es ~2,37 A y las anomalias del escenario pasan de 2,6 A
DECLARE @mid SMALLINT = (SELECT modelo_inversor_id FROM dbo.ModelosInversor WHERE marca = N'Yaskawa' AND modelo = N'GA500');
IF @mid IS NULL THROW 50404, N'Falta el modelo GA500.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.UmbralesInversor u JOIN dbo.Variables v ON v.variable_id = u.variable_id WHERE v.codigo = 'CORRIENTE_MOTOR' AND u.ambito = 'MODELO' AND u.modelo_inversor_id = @mid AND u.vigente_hasta IS NULL)
    EXEC dbo.sp_vx_umbral_inversor_guardar @ambito = 'MODELO', @variable_codigo = 'CORRIENTE_MOTOR', @modelo_inversor_id = @mid, @umbral_max = 2.4, @habilitado = 1,
         @motivo = N'Minado L2 jul-ago: umbral de corriente del motor 2,4 A para avisar SOBRECORRIENTE', @usuario_id = @adm, @vigente_desde = '2026-01-01';
-- Programas (julio: A y B; agosto: C). Productos y formatos nuevos los crea el procedimiento de carga.
DECLARE @filas NVARCHAR(MAX), @ms DATETIME2(0), @me DATETIME2(0), @mes DATE, @lanz DATE, @insp DATETIME2(0), @i INT = 0;
WHILE @i < 2
BEGIN
    SELECT @mes = CASE WHEN @i = 0 THEN '2026-07-01' ELSE '2026-08-01' END, @lanz = CASE WHEN @i = 0 THEN '2026-06-26' ELSE '2026-07-27' END,
           @insp = CASE WHEN @i = 0 THEN '2026-06-26T17:00:00' ELSE '2026-07-27T17:00:00' END,
           @ms = CASE WHEN @i = 0 THEN '2026-07-01T05:00:00' ELSE '2026-08-01T05:00:00' END, @me = CASE WHEN @i = 0 THEN '2026-08-01T05:00:00' ELSE '2026-09-01T05:00:00' END;
    SET @filas = (SELECT ROW_NUMBER() OVER (ORDER BY p.ini) AS fila, p.producto AS producto, p.formato AS formato, N'2' AS linea,
                         FORMAT(DATEADD(HOUR, -5, p.ini), 'dd/MM/yyyy HH:mm') AS inicio, FORMAT(DATEADD(HOUR, -5, p.fin), 'dd/MM/yyyy HH:mm') AS fin,
                         CAST(CAST(p.m2 AS INT) AS NVARCHAR(20)) AS m2, CAST(CAST(ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_necesidad,
                         CAST(CAST(p.m2 - ROUND(p.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_stock, N'10' AS umbral_pct
                  FROM #plan p WHERE p.ini >= @ms AND p.ini < @me ORDER BY p.ini FOR JSON PATH);
    IF @filas IS NULL THROW 50006, N'Programa sin filas.', 1;
    EXEC dbo.sp_vx_produccion_programa_cargar @actor_id = @dp, @filas = @filas, @confirmar = 1, @mes = @mes, @fecha_lanzamiento = @lanz,
         @turnos_dia = 3, @horas_turno = 8, @rendimiento_pct = 85.00, @instante = @insp;
    SET @i += 1;
END
-- Guarda: 3 lotes de L2, PROGRAMADO, con las horas exactas del plan (inicio_prog/fin_prog); ninguna hora NULL ni fuera de la ventana
IF (SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE linea = 2) <> 3 THROW 50006, N'La carga no dejo exactamente 3 lotes en L2.', 1;
IF EXISTS (SELECT 1 FROM dbo.ProduccionLotes l WHERE l.linea = 2 AND (l.estado <> 'PROGRAMADO' OR l.inicio_prog IS NULL OR l.fin_prog IS NULL OR l.inicio_prog < @t0 OR l.fin_prog > @t1
              OR NOT EXISTS (SELECT 1 FROM #plan p WHERE p.ini = l.inicio_prog AND p.fin = l.fin_prog)))
    THROW 50006, N'Un lote no quedo PROGRAMADO o sus horas no son las del plan.', 1;
COMMIT;
PRINT '# programas listos: lotes de L2 = 3, todos PROGRAMADO con las horas del plan';
