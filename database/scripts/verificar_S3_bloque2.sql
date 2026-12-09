-- verificar_S3_bloque2.sql  (F07 / S3 / bloque 2) · solo lectura: esperado vs real
SET NOCOUNT ON;
DECLARE @r TABLE (n INT IDENTITY, chequeo NVARCHAR(200), esperado INT, real INT);
DECLARE @pid INT = (SELECT programa_id FROM dbo.ProgramasMensuales WHERE mes = '2026-07-01');

-- Calendario
INSERT @r SELECT N'Periodos de calendario MINADO (2+2+3+3+3+3)', 16, COUNT(*) FROM dbo.CalendarioLineas WHERE origen = 'MINADO';
INSERT @r SELECT N'Lineas con un solo periodo vigente', 6, COUNT(*) FROM (SELECT linea_id FROM dbo.CalendarioLineas WHERE hasta IS NULL GROUP BY linea_id HAVING COUNT(*) = 1) x;
INSERT @r SELECT N'Periodos solapados en una misma linea', 0, COUNT(*) FROM dbo.CalendarioLineas a JOIN dbo.CalendarioLineas b
    ON b.linea_id = a.linea_id AND b.cal_id > a.cal_id AND a.desde < ISNULL(b.hasta, '9999-12-31') AND b.desde < ISNULL(a.hasta, '9999-12-31');
INSERT @r SELECT N'Calendario empieza 01/07 05:00 UTC en las 6 lineas', 6, COUNT(*) FROM (SELECT linea_id FROM dbo.CalendarioLineas GROUP BY linea_id HAVING MIN(desde) = '2026-07-01T05:00:00') x;
DECLARE @t TABLE (instante DATETIME2(0), apagadas VARCHAR(20));
INSERT @t VALUES ('2026-07-05T12:00:00', 'L2,L4'), ('2026-07-15T12:00:00', 'L3,L5'), ('2026-07-28T12:00:00', 'L1,L6'), ('2026-08-15T12:00:00', '');
INSERT @r SELECT N'Apagadas el ' + CONVERT(VARCHAR(10), t.instante, 103) + N' = ' + IIF(t.apagadas = '', N'ninguna', t.apagadas), 1,
    IIF(ISNULL((SELECT STRING_AGG(l.codigo, ',') WITHIN GROUP (ORDER BY l.codigo) FROM dbo.CalendarioLineas c JOIN dbo.Lineas l ON l.linea_id = c.linea_id
                WHERE c.estado = 'APAGADA_PROGRAMA' AND c.desde <= t.instante AND (c.hasta IS NULL OR c.hasta > t.instante)), '') = t.apagadas, 1, 0)
FROM @t t;

-- Capacidades
INSERT @r SELECT N'Capacidades vigentes desde 01/07 (una por linea)', 6, COUNT(*) FROM dbo.CapacidadLineaFormato WHERE vigente_desde = '2026-07-01' AND vigente_hasta IS NULL;

-- Programa
INSERT @r SELECT N'Programa de julio CONFIRMADO', 1, COUNT(*) FROM dbo.ProgramasMensuales WHERE mes = '2026-07-01' AND estado = 'CONFIRMADO';
INSERT @r SELECT N'5 variables del programa (lanzamiento 26/06, 3 turnos, 8 h, 85 %)', 1, COUNT(*) FROM dbo.ProgramasMensuales
    WHERE programa_id = @pid AND fecha_lanzamiento = '2026-06-26' AND turnos_dia = 3 AND horas_turno = 8 AND rendimiento_pct = 85;
INSERT @r SELECT N'Lotes del programa (> 0)', 1, IIF(COUNT(*) > 0, 1, 0) FROM dbo.ProduccionLotes WHERE programa_id = @pid;
INSERT @r SELECT N'Lotes en las 6 lineas', 6, COUNT(DISTINCT linea_id) FROM dbo.ProduccionLotes WHERE programa_id = @pid;
INSERT @r SELECT N'Lotes PROGRAMADO', (SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE programa_id = @pid), COUNT(*) FROM dbo.ProduccionLotes WHERE programa_id = @pid AND estado = 'PROGRAMADO';
INSERT @r SELECT N'Lotes con m2_stock, umbral, m2_esperados, duracion y fin_tentativo', (SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE programa_id = @pid), COUNT(*)
    FROM dbo.ProduccionLotes WHERE programa_id = @pid AND m2_stock IS NOT NULL AND umbral_pct IS NOT NULL AND m2_esperados IS NOT NULL AND duracion_estimada_h IS NOT NULL AND fin_tentativo IS NOT NULL;
INSERT @r SELECT N'Lotes dentro de un periodo ACTIVA de su linea', (SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE programa_id = @pid), COUNT(*)
    FROM dbo.ProduccionLotes p WHERE p.programa_id = @pid AND EXISTS (SELECT 1 FROM dbo.CalendarioLineas c WHERE c.linea_id = p.linea_id AND c.estado = 'ACTIVA'
        AND c.desde <= p.inicio_prog AND (c.hasta IS NULL OR c.hasta >= p.fin_prog));
INSERT @r SELECT N'Lotes solapados en una misma linea', 0, COUNT(*) FROM dbo.ProduccionLotes a JOIN dbo.ProduccionLotes b
    ON b.linea_id = a.linea_id AND b.lote_id > a.lote_id AND a.inicio_prog < b.fin_prog AND b.inicio_prog < a.fin_prog WHERE a.programa_id = @pid AND b.programa_id = @pid;
INSERT @r SELECT N'Lotes de julio (inicio en julio, hora de Colombia)', (SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE programa_id = @pid), COUNT(*)
    FROM dbo.ProduccionLotes WHERE programa_id = @pid AND inicio_prog >= '2026-07-01T05:00:00' AND fin_prog <= '2026-08-01T05:00:00';
INSERT @r SELECT N'm2_total del programa = suma de lotes', 1, IIF(ABS((SELECT m2_total FROM dbo.ProgramasMensuales WHERE programa_id = @pid)
    - (SELECT SUM(m2_programados) FROM dbo.ProduccionLotes WHERE programa_id = @pid)) < 1, 1, 0);

INSERT @r SELECT N'fin_tentativo no pisa el lote siguiente de la linea', 0, COUNT(*) FROM (SELECT fin_tentativo, LEAD(inicio_prog) OVER (PARTITION BY linea_id ORDER BY inicio_prog) AS sig
    FROM dbo.ProduccionLotes WHERE programa_id = @pid) x WHERE x.sig IS NOT NULL AND x.fin_tentativo > x.sig;
INSERT @r SELECT N'fin_tentativo dentro de un periodo ACTIVA', (SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE programa_id = @pid), COUNT(*)
    FROM dbo.ProduccionLotes p WHERE p.programa_id = @pid AND EXISTS (SELECT 1 FROM dbo.CalendarioLineas c WHERE c.linea_id = p.linea_id AND c.estado = 'ACTIVA'
        AND c.desde <= p.inicio_prog AND (c.hasta IS NULL OR c.hasta >= p.fin_tentativo));
INSERT @r SELECT N'Lotes con necesidad + stock = programados', (SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE programa_id = @pid), COUNT(*)
    FROM dbo.ProduccionLotes WHERE programa_id = @pid AND ABS(m2_necesidad + m2_stock - m2_programados) < 1;

-- Edicion reautenticada
INSERT @r SELECT N'Ediciones reautenticadas del programa (1 lote)', 1, COUNT(*) FROM dbo.ProgramaMensualHistorial WHERE programa_id = @pid AND lote_id IS NOT NULL;
INSERT @r SELECT N'Edicion con motivo y huella', 1, COUNT(*) FROM dbo.ProgramaMensualHistorial WHERE programa_id = @pid AND LEN(motivo) >= 10 AND hash_sha256 IS NOT NULL;
INSERT @r SELECT N'Auditoria PROD_PROGRAMA_CARGAR y PROD_PROGRAMA_MODIFICAR', 2, COUNT(DISTINCT accion) FROM dbo.Auditoria WHERE accion IN ('PROD_PROGRAMA_CARGAR', 'PROD_PROGRAMA_MODIFICAR');

-- Fuera del bloque
INSERT @r SELECT N'Sin cierres de lote ni lecturas fuera de julio (bloques 3 y 6)', 0, (SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE estado <> 'PROGRAMADO') + (SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante < '2026-07-01T05:05:00' OR instante > '2026-08-01T05:00:00');   -- las lecturas de julio son del bloque 3 (su verificador las prueba); aqui ninguna fuera de julio
-- V030: en el bloque 2 los lotes solo estan programados (rige el plan: vigentes y reales NULL, origen PROGRAMA, sin bitacora)
INSERT @r SELECT N'V030: lotes sin fechas vigentes ni reales, origen PROGRAMA', 38, (SELECT COUNT(*) FROM dbo.ProduccionLotes
    WHERE inicio_vigente IS NULL AND fin_vigente IS NULL AND inicio_real IS NULL AND fin_real IS NULL AND fin_abierto_en IS NULL AND origen_lote = 'PROGRAMA');
INSERT @r SELECT N'V030: bitacora de fechas vacia', 0, (SELECT COUNT(*) FROM dbo.ProduccionLoteFechas);

SELECT IIF(esperado = real, 'PASS', 'FAIL') + '|' + chequeo + '|esperado=' + CAST(esperado AS VARCHAR(12)) + '|real=' + CAST(real AS VARCHAR(12)) FROM @r ORDER BY n;
SELECT 'RESUMEN|chequeos=' + CAST(COUNT(*) AS VARCHAR(5)) + '|fallos=' + CAST(SUM(IIF(esperado = real, 0, 1)) AS VARCHAR(5)) FROM @r;
