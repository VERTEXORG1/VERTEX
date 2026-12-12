-- 25_unir_sesiones.sql (minado de tramos): la captura dia a dia cerraba la sesion del MT con SIN_SENAL en algunos cortes de dia (05:00 UTC)
-- porque al recibir cada dia comparaba con la ultima lectura de TODA la tabla. Correccion directa (demo): por MT del alcance se conserva la
-- primera sesion que llega al inicio del rango de la linea, se borran las posteriores, se reabre y sp_vx_sesiones_revisar la prolonga una sola vez
-- con todas las lecturas ya presentes. Sin paros (los MT no paran). Una toma a la vez; nada fuera del alcance.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
IF dbo.fn_vx_modo_demo() <> 1 THROW 50001, N'Modo demo apagado: el disparador no deja borrar sesiones.', 1;
--#INCLUDE plan.inc.sql
IF NOT EXISTS (SELECT 1 FROM #mt) BEGIN PRINT '# 25 sin tramos en el alcance'; RETURN; END
CREATE TABLE #keep (toma_num SMALLINT PRIMARY KEY, sesion_id BIGINT NOT NULL, inicio DATETIME2(0) NOT NULL, ldesde DATETIME2(0) NOT NULL);
INSERT #keep
SELECT m.toma_num, k.sesion_id, k.inicio, l.desde
FROM #mt m JOIN #lin l ON l.linea = m.linea
CROSS APPLY (SELECT TOP (1) s.sesion_id, s.inicio FROM dbo.SesionesMarcha s WHERE s.toma_num = m.toma_num AND (s.fin IS NULL OR s.fin >= l.desde) ORDER BY s.inicio) k;
IF EXISTS (SELECT 1 FROM dbo.Paros p JOIN dbo.SesionesMarcha s ON s.sesion_id = p.sesion_id JOIN #keep k ON k.toma_num = s.toma_num WHERE s.inicio > k.inicio)
    THROW 50002, N'Hay paros enlazados a sesiones que se borrarian.', 1;
DECLARE @n INT;
BEGIN TRAN;
DELETE s FROM dbo.SesionesMarcha s JOIN #keep k ON k.toma_num = s.toma_num WHERE s.inicio > k.inicio;
SET @n = @@ROWCOUNT; PRINT '# 25 sesiones partidas borradas: ' + CAST(@n AS VARCHAR(9));
UPDATE s SET fin = NULL, fin_motivo = NULL, estado = 'ABIERTA' FROM dbo.SesionesMarcha s JOIN #keep k ON k.sesion_id = s.sesion_id;
PRINT '# 25 sesiones reabiertas: ' + CAST(@@ROWCOUNT AS VARCHAR(9));
COMMIT;
CREATE TABLE #ses (nuevas INT, actualizadas INT, cerradas INT, abiertas INT, huerfanas_nuevas INT, asignadas_por_historial INT);
DECLARE @tn SMALLINT, @td DATETIME2(0);
DECLARE cs CURSOR LOCAL FAST_FORWARD FOR SELECT toma_num, ldesde FROM #keep ORDER BY toma_num;
OPEN cs; FETCH cs INTO @tn, @td;
WHILE @@FETCH_STATUS = 0
BEGIN
    DELETE #ses; INSERT #ses EXEC dbo.sp_vx_sesiones_revisar @desde = @td, @hasta = NULL, @toma_num = @tn;
    FETCH cs INTO @tn, @td;
END
CLOSE cs; DEALLOCATE cs;
SELECT '# 25 ' + m.cod + ' L' + CAST(m.linea AS VARCHAR(2)) + ': sesiones_desde_rango=' + CAST(COUNT(s.sesion_id) AS VARCHAR(5))
     + ' abiertas=' + CAST(SUM(CASE WHEN s.fin IS NULL THEN 1 ELSE 0 END) AS VARCHAR(5))
     + ' fin=' + ISNULL(CONVERT(VARCHAR(16), MAX(s.fin), 120), 'abierta') + ' ' + ISNULL(MAX(s.fin_motivo), '')
FROM #mt m JOIN #keep k ON k.toma_num = m.toma_num LEFT JOIN dbo.SesionesMarcha s ON s.toma_num = m.toma_num AND s.inicio >= k.inicio
GROUP BY m.cod, m.linea ORDER BY m.cod;
