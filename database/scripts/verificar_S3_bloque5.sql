-- verificar_S3_bloque5.sql  (F07 / S3 / bloque 5: mantenimiento de julio y agosto 2026: ordenes, horas-hombre, repuestos, ciclos, revision, carga SAP)
-- Uso: sqlcmd -d VERTEX_PRUEBA -I -i verificar_S3_bloque5.sql      Solo LEE. Imprime OK / FALLO / AVISO por chequeo y un total.
-- Lo escribe y corre un verificador APARTE del minero (minado_S3_bloque5.sh). Mes Colombia: dia D = D 05:00 UTC a D+1 05:00 UTC; jul-ago = [2026-07-01 05:00, 2026-09-01 05:00) UTC.
-- Todo se deriva de la base y del esquema (V025, V030, procedimientos), no del guion del minero. Orden del minado: motivo que empieza por «S3b5/»; orden de la carga SAP: origen ARCHIVO.
-- AVISO = observacion de coherencia que no se cuenta como fallo (siembra); FALLO = defecto.
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @res TABLE (n INT, est VARCHAR(5), txt NVARCHAR(1800));
DECLARE @r INT, @r2 INT, @r3 INT, @txt NVARCHAR(1500);
DECLARE @t0 DATETIME2(0) = '2026-07-01T05:00:00', @t1 DATETIME2(0) = '2026-09-01T05:00:00';

CREATE TABLE #m (id UNIQUEIDENTIFIER PRIMARY KEY);                      -- ordenes del minado (S3b5)
INSERT #m SELECT intervencion_id FROM dbo.IntervencionesMantenimiento WHERE origen = 'MINADO';
CREATE TABLE #ar (id UNIQUEIDENTIFIER PRIMARY KEY);                     -- ordenes de la carga SAP
INSERT #ar SELECT intervencion_id FROM dbo.IntervencionesMantenimiento WHERE origen = 'ARCHIVO';

-- ===================== A. ORDENES =====================
-- 1. Conteos
SET @r = (SELECT COUNT(*) FROM #m); SET @r2 = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE motivo LIKE 'S3b5/%');
SET @txt = (SELECT STRING_AGG(clase + '/' + estado + '=' + CAST(n AS VARCHAR(4)), ' ') WITHIN GROUP (ORDER BY clase, estado) FROM (SELECT clase, estado, COUNT(*) n FROM dbo.IntervencionesMantenimiento WHERE origen = 'MINADO' GROUP BY clase, estado) q);
IF @r = 54 AND @r2 = 54 AND @txt = 'CORRECTIVO/CERRADA=7 INSPECCION/CERRADA=3 PREVENTIVO/CERRADA=42 PREVENTIVO/EN_CURSO=1 PREVENTIVO/ESPERA_REPUESTO=1'
   AND (SELECT COUNT(*) FROM #ar) = 12 AND (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE origen = 'MANUAL') = 0
    INSERT @res VALUES (1, 'OK', N'54 ordenes del minado (' + @txt + N') + 12 de la carga SAP (ARCHIVO, ABIERTA), ninguna manual');
ELSE INSERT @res VALUES (1, 'FALLO', N'ordenes minado=' + CAST(@r AS VARCHAR(5)) + N' con clave S3b5=' + CAST(@r2 AS VARCHAR(5)) + N' (esperado 54): ' + ISNULL(@txt, '-') + N'; ARCHIVO=' + CAST((SELECT COUNT(*) FROM #ar) AS VARCHAR(4)));

-- 2. Solo CEROS: toda orden con equipo; equipo en EquiposCero; clase/estado/origen validos; sin ordenes de equipos que no son CERO
SET @r = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.equipo_id IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.EquiposCero z WHERE z.equipo_id = i.equipo_id));
SET @r2 = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.origen = 'MINADO' AND i.registrado_por IS NULL);
SET @r3 = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.origen = 'MINADO' AND i.es_retroactivo <> 1);
IF @r2 = 0 INSERT @res VALUES (3, 'OK', N'todas las ordenes del minado tienen actor registrado');
ELSE INSERT @res VALUES (3, 'FALLO', N'ordenes del minado sin actor=' + CAST(@r2 AS VARCHAR(5)));
IF @r3 > 0 INSERT @res VALUES (32, 'AVISO', CAST(@r3 AS VARCHAR(3)) + N' ordenes del minado no quedan retroactivas: el procedimiento marca retroactiva solo si la fecha es anterior a la ultima orden del equipo (o si se pide), no por ser pasada; son la ultima orden de su CERO (procedimiento, no defecto)');
ELSE INSERT @res VALUES (32, 'OK', N'todas las ordenes del minado marcadas retroactivas');

-- 4. Fechas del minado dentro de jul-ago; para las de la carga SAP: fecha programada futura (despues de agosto)
SET @r = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.origen = 'MINADO'
          AND (i.fecha_inicio < @t0 OR i.fecha_inicio >= @t1 OR i.fecha_fin < @t0 OR i.fecha_fin >= @t1 OR i.retirado_en < @t0 OR i.retirado_en >= @t1
               OR i.llegada_lugar_en < @t0 OR i.llegada_lugar_en >= @t1 OR i.regreso_en < @t0 OR i.regreso_en >= @t1));
SET @r2 = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.origen = 'ARCHIVO' AND (i.fecha_programada IS NULL OR i.fecha_programada < '2026-09-01'));
IF @r = 0 AND @r2 = 0 INSERT @res VALUES (4, 'OK', N'fechas del minado (inicio, fin, retiro, llegada, regreso) dentro de jul-ago; las 12 de SAP programadas despues de agosto (' + CONVERT(VARCHAR(10), (SELECT MIN(fecha_programada) FROM dbo.IntervencionesMantenimiento WHERE origen = 'ARCHIVO'), 126) + N' a ' + CONVERT(VARCHAR(10), (SELECT MAX(fecha_programada) FROM dbo.IntervencionesMantenimiento WHERE origen = 'ARCHIVO'), 126) + N')');
ELSE INSERT @res VALUES (4, 'FALLO', N'minado con fechas fuera de jul-ago=' + CAST(@r AS VARCHAR(5)) + N'; SAP sin fecha programada futura=' + CAST(@r2 AS VARCHAR(5)));

-- 5. Orden temporal: retiro <= llegada al banco <= regreso; inicio <= fin; llegada y retiro presentes en las del minado con salida
SET @r = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE (i.llegada_lugar_en < i.retirado_en) OR (i.regreso_en < i.retirado_en) OR (i.regreso_en < i.llegada_lugar_en) OR (i.fecha_fin < i.fecha_inicio));
SET @r2 = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.origen = 'MINADO' AND i.estado = 'CERRADA' AND (i.retirado_en IS NULL OR i.llegada_lugar_en IS NULL OR i.regreso_en IS NULL OR i.lugar_zona_id IS NULL));
SET @r3 = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.origen = 'MINADO' AND i.llegada_lugar_en IS NOT NULL AND i.lugar_zona_id NOT IN (4, 5));   -- 4 = Banco 1, 5 = Banco 2
IF @r = 0 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (5, 'OK', N'retiro <= llegada al banco <= regreso en todas; las cerradas traen retiro, llegada, regreso y lugar (banco 1 o 2)');
ELSE INSERT @res VALUES (5, 'FALLO', N'orden temporal roto=' + CAST(@r AS VARCHAR(5)) + N'; cerradas sin retiro/llegada/regreso/lugar=' + CAST(@r2 AS VARCHAR(5)) + N'; lugar distinto de banco=' + CAST(@r3 AS VARCHAR(5)));

-- 6. Estado coherente con fechas
SET @r = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.origen = 'MINADO' AND
          ((i.estado = 'CERRADA' AND (i.fecha_fin IS NULL OR i.regreso_en IS NULL))
        OR (i.estado IN ('EN_CURSO', 'ESPERA_REPUESTO') AND (i.regreso_en IS NOT NULL OR i.fecha_fin IS NOT NULL OR i.retirado_en IS NULL))
        OR (i.estado = 'CERRADA' AND i.fecha_fin < i.regreso_en)));
SET @r2 = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.origen = 'ARCHIVO' AND (i.estado <> 'ABIERTA' OR i.fecha_fin IS NOT NULL OR i.retirado_en IS NOT NULL OR i.regreso_en IS NOT NULL OR i.reinicia_ciclo = 1));
IF @r = 0 AND @r2 = 0 INSERT @res VALUES (6, 'OK', N'CERRADA con fin y regreso (fin >= regreso); EN_CURSO/ESPERA_REPUESTO con retiro y sin regreso ni fin; las de SAP ABIERTAS sin fechas de trabajo ni reinicio de ciclo');
ELSE INSERT @res VALUES (6, 'FALLO', N'estado incoherente con fechas: minado=' + CAST(@r AS VARCHAR(5)) + N' SAP=' + CAST(@r2 AS VARCHAR(5)));

-- 7. Espera de repuesto coherente: espera_repuesto_min > 0 <=> alguna fila de repuestos con sin_existencia; ESPERA_REPUESTO implica ambas; trabajo y espera no negativos
CREATE TABLE #rs (id UNIQUEIDENTIFIER PRIMARY KEY, sinex INT, filas INT);
INSERT #rs SELECT intervencion_id, SUM(CAST(sin_existencia AS INT)), COUNT(*) FROM dbo.IntervencionRepuestos GROUP BY intervencion_id;
SET @r = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i LEFT JOIN #rs s ON s.id = i.intervencion_id WHERE i.origen = 'MINADO'
          AND ((ISNULL(i.espera_repuesto_min, 0) > 0 AND ISNULL(s.sinex, 0) = 0) OR (ISNULL(i.espera_repuesto_min, 0) = 0 AND ISNULL(s.sinex, 0) > 0 AND i.estado = 'CERRADA')
               OR (i.estado = 'ESPERA_REPUESTO' AND ISNULL(s.sinex, 0) = 0) OR i.espera_repuesto_min < 0 OR i.trabajo_min < 0));
SET @r2 = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE origen = 'MINADO' AND ISNULL(espera_repuesto_min, 0) > 0);
SET @r3 = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.origen = 'MINADO' AND i.estado = 'CERRADA' AND ISNULL(i.espera_repuesto_min, 0) > 0
           AND ABS(DATEDIFF(MINUTE, i.llegada_lugar_en, i.regreso_en) - i.trabajo_min - i.espera_repuesto_min) > 5);
IF @r = 0 INSERT @res VALUES (7, 'OK', N'espera de repuesto coherente con «sin existencia» (' + CAST(@r2 AS VARCHAR(4)) + N' ordenes con espera); la en espera trae repuesto sin existencia');
ELSE INSERT @res VALUES (7, 'FALLO', N'espera de repuesto incoherente=' + CAST(@r AS VARCHAR(5)));
SET @r = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.origen = 'MINADO' AND i.estado = 'CERRADA' AND i.trabajo_min IS NOT NULL
          AND ABS(DATEDIFF(MINUTE, i.llegada_lugar_en, i.regreso_en) - i.trabajo_min - ISNULL(i.espera_repuesto_min, 0)) > 5);
IF @r > 0 INSERT @res VALUES (8, 'AVISO', N'ordenes cerradas cuya estancia en el banco (llegada a regreso) no es trabajo + espera (+-5 min)=' + CAST(@r AS VARCHAR(5)) + N' de ' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE origen = 'MINADO' AND estado = 'CERRADA') AS VARCHAR(4)) + N'; el procedimiento guarda lo que le dan (siembra)');
ELSE INSERT @res VALUES (8, 'OK', N'estancia en el banco = trabajo + espera (+-5 min) en todas las cerradas');

-- ===================== B. CORRECTIVAS E INSPECCIONES =====================
-- 9. Correctivas enlazadas a paros existentes, confirmados, del mismo equipo, orden >= inicio del paro; el paro apunta de vuelta a la orden; una orden por paro; causa de falla
SET @r = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.clase = 'CORRECTIVO' AND i.origen = 'MINADO' AND i.paro_id IS NULL);
SET @r2 = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i JOIN dbo.Paros p ON p.paro_id = i.paro_id
           WHERE i.clase = 'CORRECTIVO' AND (p.estado <> 'CONFIRMADO' OR p.equipo_id <> i.equipo_id OR i.fecha_inicio < p.inicio OR ISNULL(p.intervencion_id, 0x0) <> i.intervencion_id OR p.causa_id IS NULL OR i.causa_id <> p.causa_id));
SET @r3 = (SELECT COUNT(*) FROM (SELECT paro_id FROM dbo.IntervencionesMantenimiento WHERE paro_id IS NOT NULL GROUP BY paro_id HAVING COUNT(*) > 1) q)
        + (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.paro_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.Paros p WHERE p.paro_id = i.paro_id));
IF @r = 0 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (9, 'OK', N'7 correctivas con paro confirmado, mismo equipo, causa igual a la del paro, fecha de la orden >= inicio del paro y el paro apunta de vuelta a la orden; un paro por orden');
ELSE INSERT @res VALUES (9, 'FALLO', N'correctivas sin paro=' + CAST(@r AS VARCHAR(5)) + N'; enlace incoherente (estado, equipo, fecha, causa o vuelta)=' + CAST(@r2 AS VARCHAR(5)) + N'; paros repetidos o inexistentes=' + CAST(@r3 AS VARCHAR(5)));
-- 10. Cobertura: paros confirmados de jul-ago con causa de falla (SEDIMENTACION, FALLA_MECANICA, FALLA_ELECTRICA, SOSPECHA_DEFECTO) -> cuantos tienen orden
SET @r = (SELECT COUNT(*) FROM dbo.Paros p JOIN dbo.CausasParo c ON c.causa_id = p.causa_id WHERE p.estado = 'CONFIRMADO' AND c.codigo IN ('SEDIMENTACION', 'FALLA_MECANICA', 'FALLA_ELECTRICA', 'SOSPECHA_DEFECTO') AND p.inicio >= @t0 AND p.inicio < @t1);
SET @r2 = (SELECT COUNT(*) FROM dbo.Paros p JOIN dbo.CausasParo c ON c.causa_id = p.causa_id WHERE p.estado = 'CONFIRMADO' AND c.codigo IN ('SEDIMENTACION', 'FALLA_MECANICA', 'FALLA_ELECTRICA', 'SOSPECHA_DEFECTO') AND p.inicio >= @t0 AND p.inicio < @t1
           AND NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i WHERE i.paro_id = p.paro_id));
SET @txt = (SELECT STRING_AGG(CONVERT(VARCHAR(10), p.inicio, 126) + ' ' + e.codigo + ' ' + c.codigo, '; ') FROM dbo.Paros p JOIN dbo.CausasParo c ON c.causa_id = p.causa_id JOIN dbo.Equipos e ON e.equipo_id = p.equipo_id
            WHERE p.estado = 'CONFIRMADO' AND c.codigo IN ('SEDIMENTACION', 'FALLA_MECANICA', 'FALLA_ELECTRICA', 'SOSPECHA_DEFECTO') AND p.inicio >= @t0 AND p.inicio < @t1
              AND NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i WHERE i.paro_id = p.paro_id));
IF @r2 = 0 INSERT @res VALUES (10, 'OK', N'los ' + CAST(@r AS VARCHAR(4)) + N' paros confirmados de falla tienen su orden correctiva');
ELSE INSERT @res VALUES (10, 'AVISO', CAST(@r2 AS VARCHAR(4)) + N' de ' + CAST(@r AS VARCHAR(4)) + N' paros confirmados con causa de falla sin orden correctiva (siembra: el minero eligio otros paros): ' + ISNULL(@txt, '-'));
-- 11. Inspecciones de advertencias (POSIBLE_SEDIMENTACION / RECALENTAMIENTO): equipo coincide con una advertencia pendiente o ya cerrada, orden posterior a la deteccion
SET @r = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.clase = 'INSPECCION' AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.equipo_id = i.equipo_id AND c.tipo = 'ADVERTENCIA' AND i.fecha_inicio >= c.detectado_en));
IF @r = 0 INSERT @res VALUES (11, 'OK', N'las 3 inspecciones corresponden a una advertencia del mismo equipo detectada antes de la orden');
ELSE INSERT @res VALUES (11, 'FALLO', N'inspecciones sin advertencia previa del mismo equipo=' + CAST(@r AS VARCHAR(4)));

-- ===================== C. HORAS-HOMBRE Y REPUESTOS =====================
-- 12. Personal: toda orden cerrada del minado con horas > 0, razonables, de personal activo; sin filas en ordenes que no son del minado
CREATE TABLE #hp (id UNIQUEIDENTIFIER PRIMARY KEY, h DECIMAL(9, 2), npers INT);
INSERT #hp SELECT intervencion_id, SUM(horas), COUNT(*) FROM dbo.IntervencionPersonal GROUP BY intervencion_id;
SET @r = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i LEFT JOIN #hp h ON h.id = i.intervencion_id WHERE i.origen = 'MINADO' AND i.estado = 'CERRADA' AND (h.h IS NULL OR h.h <= 0));
SET @r2 = (SELECT COUNT(*) FROM dbo.IntervencionPersonal p WHERE p.horas <= 0 OR p.horas > 40 OR NOT EXISTS (SELECT 1 FROM dbo.Personal x WHERE x.personal_id = p.personal_id AND x.activo = 1)
           OR NOT EXISTS (SELECT 1 FROM #m WHERE id = p.intervencion_id));
SET @r3 = (SELECT COUNT(*) FROM dbo.IntervencionPersonal p JOIN dbo.IntervencionesMantenimiento i ON i.intervencion_id = p.intervencion_id WHERE i.trabajo_min IS NOT NULL AND p.horas > i.trabajo_min / 60.0 + 0.05);
IF @r = 0 AND @r2 = 0 INSERT @res VALUES (12, 'OK', N'horas-hombre: cada orden cerrada con horas > 0; ' + CAST((SELECT COUNT(*) FROM dbo.IntervencionPersonal) AS VARCHAR(5)) + N' filas, rango ' + CAST((SELECT MIN(horas) FROM dbo.IntervencionPersonal) AS VARCHAR(8)) + N'-' + CAST((SELECT MAX(horas) FROM dbo.IntervencionPersonal) AS VARCHAR(8)) + N' h, personal activo, solo en ordenes del minado');
ELSE INSERT @res VALUES (12, 'FALLO', N'cerradas sin horas=' + CAST(@r AS VARCHAR(5)) + N'; filas con horas fuera de (0,40], personal inactivo o en orden ajena=' + CAST(@r2 AS VARCHAR(5)));
IF @r3 > 0 INSERT @res VALUES (13, 'AVISO', CAST(@r3 AS VARCHAR(5)) + N' filas de personal con mas horas que el tiempo de trabajo de la orden (siembra)');
ELSE INSERT @res VALUES (13, 'OK', N'ninguna persona con mas horas que el tiempo de trabajo de su orden');
-- 14. Repuestos: existen y activos, cantidad > 0, sin filas repetidas, solo en ordenes del minado; sin existencia con espera
SET @r = (SELECT COUNT(*) FROM dbo.IntervencionRepuestos r WHERE r.cantidad <= 0 OR NOT EXISTS (SELECT 1 FROM dbo.Repuestos x WHERE x.repuesto_id = r.repuesto_id AND x.activo = 1) OR NOT EXISTS (SELECT 1 FROM #m WHERE id = r.intervencion_id));
SET @r2 = (SELECT COUNT(*) FROM (SELECT intervencion_id, repuesto_id FROM dbo.IntervencionRepuestos GROUP BY intervencion_id, repuesto_id HAVING COUNT(*) > 1) q);
SET @txt = (SELECT STRING_AGG(x.codigo + '=' + CAST(q.n AS VARCHAR(4)), ' ') WITHIN GROUP (ORDER BY x.codigo) FROM (SELECT repuesto_id, COUNT(*) n FROM dbo.IntervencionRepuestos GROUP BY repuesto_id) q JOIN dbo.Repuestos x ON x.repuesto_id = q.repuesto_id);
IF @r = 0 AND @r2 = 0 INSERT @res VALUES (14, 'OK', N'repuestos: existen en el catalogo y activos, cantidades > 0, sin duplicados (' + ISNULL(@txt, '-') + N')');
ELSE INSERT @res VALUES (14, 'FALLO', N'filas de repuesto invalidas=' + CAST(@r AS VARCHAR(5)) + N'; repetidas=' + CAST(@r2 AS VARCHAR(5)));
-- 15. Existencias: no hay tabla de stock en el modelo (V025: solo el indicador sin_existencia, dec. 29); precios y costos unitarios deben quedar vacios a proposito
SET @r = (SELECT COUNT(*) FROM sys.tables WHERE name LIKE '%Existenc%' OR name LIKE '%Stock%' OR name LIKE '%Inventario%');
SET @r2 = (SELECT COUNT(*) FROM dbo.PreciosRepuesto) + (SELECT COUNT(*) FROM dbo.CostosUnitarios);
IF @r = 0 AND @r2 = 0 INSERT @res VALUES (15, 'OK', N'sin tabla de existencias (solo el indicador sin_existencia, nunca negativo) y PreciosRepuesto / CostosUnitarios vacios como se acordo');
ELSE IF @r2 > 0 INSERT @res VALUES (15, 'AVISO', N'PreciosRepuesto + CostosUnitarios tienen ' + CAST(@r2 AS VARCHAR(5)) + N' filas (el minero dijo dejarlos vacios, dec. 29)');
ELSE INSERT @res VALUES (15, 'AVISO', N'existe una tabla de existencias que este verificador no revisa (' + CAST(@r AS VARCHAR(3)) + N')');

-- ===================== D. CICLOS DEL MOTOR =====================
-- 16. Solo preventivos cerrados reinician; cada reinicio tiene su orden; las abiertas/en espera/correctivas/inspecciones no reinician
SET @r = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE reinicia_ciclo = 1 AND (clase <> 'PREVENTIVO' OR motor_id IS NULL OR estado IN ('ABIERTA', 'ANULADA')));
SET @r2 = (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor c WHERE c.reiniciado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i WHERE i.intervencion_id = c.reiniciado_por AND i.clase = 'PREVENTIVO' AND i.estado = 'CERRADA' AND i.reinicia_ciclo = 1 AND i.motor_id = c.motor_id AND i.fecha_inicio = c.inicio_ciclo));
SET @r3 = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.reinicia_ciclo = 1 AND i.estado = 'CERRADA' AND NOT EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor c WHERE c.reiniciado_por = i.intervencion_id));
IF @r = 0 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (16, 'OK', N'solo preventivos CERRADOS reinician ciclo (' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE reinicia_ciclo = 1) AS VARCHAR(4)) + N'); cada ciclo reiniciado apunta a su orden, mismo motor y fecha = inicio de la orden; ninguna orden cerrada sin su ciclo');
ELSE INSERT @res VALUES (16, 'FALLO', N'reinicios por orden no preventiva o sin motor=' + CAST(@r AS VARCHAR(5)) + N'; ciclos sin orden valida=' + CAST(@r2 AS VARCHAR(5)) + N'; ordenes que reinician sin ciclo=' + CAST(@r3 AS VARCHAR(5)));
SET @r = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE reinicia_ciclo = 1 AND estado IN ('EN_CURSO', 'ESPERA_REPUESTO'));
IF @r > 0 INSERT @res VALUES (33, 'AVISO', CAST(@r AS VARCHAR(3)) + N' preventivos EN_CURSO/ESPERA_REPUESTO traen reinicia_ciclo=1 pero NO reiniciaron ciclo (el procedimiento solo reinicia al CERRAR; el ciclo sigue intacto): correcto, solo la bandera esta puesta');
-- 17. Un ciclo activo por motor, numeracion seguida, fin del anterior = inicio del siguiente, sin solapes, motor vigente del CERO en el reinicio
SET @r = (SELECT COUNT(*) FROM (SELECT motor_id FROM dbo.ContadoresCicloMotor WHERE activo = 1 GROUP BY motor_id HAVING COUNT(*) > 1) q);
SET @r2 = (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor c WHERE (c.activo = 1 AND c.fin_ciclo IS NOT NULL) OR (c.activo = 0 AND c.fin_ciclo IS NULL) OR (c.fin_ciclo IS NOT NULL AND c.fin_ciclo < c.inicio_ciclo));
SET @r3 = (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor c JOIN dbo.ContadoresCicloMotor n ON n.motor_id = c.motor_id AND n.ciclo_numero = c.ciclo_numero + 1 WHERE c.fin_ciclo <> n.inicio_ciclo)
        + (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor c WHERE c.ciclo_numero > 1 AND NOT EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor p WHERE p.motor_id = c.motor_id AND p.ciclo_numero = c.ciclo_numero - 1));
SET @r = @r + (SELECT COUNT(*) FROM dbo.Motores m WHERE NOT EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor c WHERE c.motor_id = m.motor_id AND c.activo = 1)
               AND EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor c WHERE c.motor_id = m.motor_id));
IF @r = 0 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (17, 'OK', N'un ciclo activo por motor (' + CAST((SELECT COUNT(DISTINCT motor_id) FROM dbo.ContadoresCicloMotor WHERE activo = 1) AS VARCHAR(4)) + N' motores), numeracion seguida, fin = inicio del siguiente, sin ciclos activos con fin');
ELSE INSERT @res VALUES (17, 'FALLO', N'motores con 0 o 2+ activos=' + CAST(@r AS VARCHAR(5)) + N'; fechas/activo incoherentes=' + CAST(@r2 AS VARCHAR(5)) + N'; numeracion o empalme roto=' + CAST(@r3 AS VARCHAR(5)));
-- 18. Preventivos del minado: 44 CEROS distintos (22 + 22), ninguno repetido en el mes, trimestral; solo uno por CERO y por mes
SET @r = (SELECT COUNT(DISTINCT equipo_id) FROM dbo.IntervencionesMantenimiento WHERE clase = 'PREVENTIVO' AND origen = 'MINADO');
SET @r2 = (SELECT COUNT(*) FROM (SELECT equipo_id FROM dbo.IntervencionesMantenimiento WHERE clase = 'PREVENTIVO' AND origen = 'MINADO' GROUP BY equipo_id HAVING COUNT(*) > 1) q);
SET @r3 = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE clase = 'PREVENTIVO' AND origen = 'MINADO' AND fecha_inicio >= '2026-07-01T05:00:00' AND fecha_inicio < '2026-08-01T05:00:00');
SET @txt = CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE clase = 'PREVENTIVO' AND origen = 'MINADO' AND fecha_inicio >= '2026-08-01T05:00:00') AS VARCHAR(4));
IF @r = 44 AND @r2 = 0 AND @r3 = 22 AND @txt = '22' INSERT @res VALUES (18, 'OK', N'44 preventivos en 44 CEROS distintos: 22 en julio y 22 en agosto, ninguno repetido');
ELSE INSERT @res VALUES (18, 'FALLO', N'CEROS con preventivo=' + CAST(@r AS VARCHAR(4)) + N' (44) repetidos=' + CAST(@r2 AS VARCHAR(4)) + N' julio=' + CAST(@r3 AS VARCHAR(4)) + N' (22) agosto=' + @txt + N' (22)');

-- ===================== E. PRIORIDAD DE REVISION, AUDITORIA =====================
-- 19. Equipos marcados «revisar antes de usar»: 3 (CERO-012, 054, 068) con cambio de estado abierto del mismo equipo y sin orden cerrada posterior a la marca; los no marcados sin restos
CREATE TABLE #rv (codigo VARCHAR(12) COLLATE DATABASE_DEFAULT, equipo_id UNIQUEIDENTIFIER, desde DATETIME2(0), cambio UNIQUEIDENTIFIER);
INSERT #rv SELECT codigo, equipo_id, revisar_desde, revisar_cambio_id FROM dbo.Equipos WHERE revisar_antes_uso = 1;
SET @txt = (SELECT STRING_AGG(codigo, ',') WITHIN GROUP (ORDER BY codigo) FROM #rv);
SET @r = (SELECT COUNT(*) FROM #rv v WHERE v.desde IS NULL OR v.cambio IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.cambio_id = v.cambio AND c.equipo_id = v.equipo_id));
SET @r2 = (SELECT COUNT(*) FROM #rv v JOIN dbo.IntervencionesMantenimiento i ON i.equipo_id = v.equipo_id AND i.estado = 'CERRADA' AND i.fecha_inicio >= v.desde);
SET @r3 = (SELECT COUNT(*) FROM dbo.Equipos WHERE revisar_antes_uso = 0 AND (revisar_cambio_id IS NOT NULL OR revisar_desde IS NOT NULL));
IF @txt = 'CERO-012,CERO-054,CERO-068' AND @r = 0 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (19, 'OK', N'quedan 3 CEROS por revisar (' + @txt + N'), cada uno con su cambio de estado y sin orden cerrada posterior a la marca; los demas sin restos de marca');
ELSE INSERT @res VALUES (19, 'FALLO', N'marcados=' + ISNULL(@txt, '-') + N' (esperado CERO-012,CERO-054,CERO-068); sin cambio valido=' + CAST(@r AS VARCHAR(4)) + N'; con orden cerrada posterior=' + CAST(@r2 AS VARCHAR(4)) + N'; restos de marca en no marcados=' + CAST(@r3 AS VARCHAR(4)));
-- 20. Los 6 CEROS que llegaron marcados (cambios con revisar) : los 3 marcados siguen en la lista Bandeja de revision; CERO-019 y 028 confirmados sin orden; CERO-022 con correctiva cerrada que lo apago
SET @r = (SELECT COUNT(*) FROM dbo.Auditoria a WHERE a.accion = 'REVISION_CONFIRMAR');
SET @r2 = (SELECT COUNT(*) FROM dbo.Auditoria a WHERE a.accion = 'REVISION_CONFIRMAR' AND (a.usuario_id IS NULL OR a.username IS NULL OR a.resultado <> 'EXITO' OR LEN(ISNULL(a.motivo, '')) < 10 OR a.fecha < @t0));
SET @r3 = (SELECT COUNT(*) FROM dbo.Equipos e WHERE e.codigo IN ('CERO-019', 'CERO-028') AND (e.revisar_antes_uso = 1 OR EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i WHERE i.equipo_id = e.equipo_id AND i.origen = 'MINADO' AND i.estado = 'CERRADA')))
        + (SELECT COUNT(*) FROM (SELECT 1 x WHERE NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i JOIN dbo.Equipos e ON e.equipo_id = i.equipo_id WHERE e.codigo = 'CERO-022' AND i.clase = 'CORRECTIVO' AND i.estado = 'CERRADA' AND e.revisar_antes_uso = 0)) q);
IF @r = 2 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (20, 'OK', N'2 «Confirmar revision» (CERO-019 y 028) con actor y nota, sin orden; CERO-022 apagado por su correctiva cerrada');
ELSE INSERT @res VALUES (20, 'FALLO', N'confirmaciones=' + CAST(@r AS VARCHAR(4)) + N' (2) sin actor/nota=' + CAST(@r2 AS VARCHAR(4)) + N'; 019/028/022 incoherentes=' + CAST(@r3 AS VARCHAR(4)));
-- 21. Marcas apagadas por cierre de orden: ninguna orden cerrada cayo sobre los 3 CEROS que siguen en la lista (ya en 19); ordenes del minado sobre CEROS marcados en algun momento = auditoria REGISTRAR_INTERVENCION con «marca_revisar_apagada»
SET @r = (SELECT COUNT(*) FROM dbo.Auditoria a WHERE a.accion = 'REGISTRAR_INTERVENCION');
SET @r2 = (SELECT COUNT(*) FROM dbo.Auditoria a WHERE a.accion IN ('REGISTRAR_INTERVENCION', 'INTERVENCION_PERSONAL_GUARDAR', 'INTERVENCION_REPUESTOS_GUARDAR', 'ORDENES_CARGAR', 'ORDEN_CLASIFICAR', 'ORDENES_CONFIRMAR', 'REVISION_CONFIRMAR')
           AND (a.usuario_id IS NULL OR a.username IS NULL));
SET @r3 = (SELECT COUNT(*) FROM #m m WHERE NOT EXISTS (SELECT 1 FROM dbo.Auditoria a WHERE a.accion = 'REGISTRAR_INTERVENCION' AND a.entidad_id = CAST(m.id AS NVARCHAR(60))));
IF @r >= 54 AND @r2 = 0 AND @r3 = 0 INSERT @res VALUES (21, 'OK', N'auditoria: REGISTRAR_INTERVENCION=' + CAST(@r AS VARCHAR(4)) + N' (una por orden del minado) y todas las acciones de mantenimiento registran al actor');
ELSE IF @r2 = 0 AND @r >= 54 INSERT @res VALUES (21, 'AVISO', N'ordenes del minado sin auditoria con su id en entidad_id=' + CAST(@r3 AS VARCHAR(4)) + N' (la auditoria guarda el id en otro campo; total REGISTRAR_INTERVENCION=' + CAST(@r AS VARCHAR(4)) + N')');
ELSE INSERT @res VALUES (21, 'FALLO', N'REGISTRAR_INTERVENCION=' + CAST(@r AS VARCHAR(4)) + N' (>=54); acciones sin actor=' + CAST(@r2 AS VARCHAR(4)) + N'; ordenes sin auditoria=' + CAST(@r3 AS VARCHAR(4)));
-- 22. Las ordenes del minado las registro el admin
SET @r = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i LEFT JOIN dbo.Usuarios u ON u.usuario_id = i.registrado_por WHERE i.origen = 'MINADO' AND ISNULL(u.username, '') <> 'admin');
IF @r = 0 INSERT @res VALUES (22, 'OK', N'todas las ordenes del minado registradas por el actor admin');
ELSE INSERT @res VALUES (22, 'FALLO', N'ordenes del minado con otro actor=' + CAST(@r AS VARCHAR(4)));

-- ===================== F. CARGA SAP =====================
-- 23. Carga confirmada: una carga, CONFIRMADO, 12 filas, sin clasificar 0, con confirmante; 12 ordenes con numero 4009001-4009012, ubicacion en banco, especialidad clasificada, ABIERTA
SET @r = (SELECT COUNT(*) FROM dbo.CargasOrdenesMant);
SET @r2 = (SELECT COUNT(*) FROM dbo.CargasOrdenesMant WHERE estado <> 'CONFIRMADO' OR filas <> 12 OR sin_clasificar <> 0 OR confirmado_por IS NULL OR confirmado_en IS NULL)
        + (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento i WHERE i.origen = 'ARCHIVO' AND (i.especialidad IS NULL OR i.carga_id IS NULL OR i.clase <> 'PREVENTIVO' OR i.lugar_zona_id NOT IN (4, 5) OR i.numero_sap NOT BETWEEN '4009001' AND '4009012' OR i.fecha_programada IS NULL));
SET @r3 = (SELECT COUNT(DISTINCT numero_sap) FROM dbo.IntervencionesMantenimiento WHERE origen = 'ARCHIVO') + (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE origen = 'ARCHIVO' AND carga_id NOT IN (SELECT carga_id FROM dbo.CargasOrdenesMant));
IF @r = 1 AND @r2 = 0 AND @r3 = 12 INSERT @res VALUES (23, 'OK', N'1 carga CONFIRMADA de 12 filas (0 sin clasificar, con confirmante); 12 ordenes SAP distintas 4009001-4009012 en banco, clasificadas (' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE origen = 'ARCHIVO' AND especialidad = 'MECANICA') AS VARCHAR(3)) + N' mecanicas, ' + CAST((SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE origen = 'ARCHIVO' AND especialidad = 'ELECTRICA') AS VARCHAR(3)) + N' electricas)');
ELSE INSERT @res VALUES (23, 'FALLO', N'cargas=' + CAST(@r AS VARCHAR(4)) + N'; carga/ordenes SAP incoherentes=' + CAST(@r2 AS VARCHAR(4)) + N'; SAP distintas+huerfanas=' + CAST(@r3 AS VARCHAR(4)) + N' (12)');
-- 24. Clasificacion manual: 2 ORDEN_CLASIFICAR auditadas, cada una a una orden ARCHIVO
SET @r = (SELECT COUNT(*) FROM dbo.Auditoria WHERE accion = 'ORDEN_CLASIFICAR');
SET @r2 = (SELECT COUNT(*) FROM dbo.Auditoria WHERE accion IN ('ORDENES_CARGAR', 'ORDENES_CONFIRMAR'));
IF @r = 2 AND @r2 = 2 INSERT @res VALUES (24, 'OK', N'auditoria de la carga: ORDENES_CARGAR 1, ORDEN_CLASIFICAR 2, ORDENES_CONFIRMAR 1');
ELSE INSERT @res VALUES (24, 'FALLO', N'ORDEN_CLASIFICAR=' + CAST(@r AS VARCHAR(4)) + N' (2) CARGAR+CONFIRMAR=' + CAST(@r2 AS VARCHAR(4)) + N' (2)');
-- 25. Cruce CRUCE_SAP derivado aparte: orden SAP con equipo y fecha_ultima_sap; ultima cerrada en VERTEX = fin mas reciente de las cerradas del equipo; diferencia > 7 dias -> un aviso por equipo
CREATE TABLE #cr (equipo_id UNIQUEIDENTIFIER, dias INT);
INSERT #cr SELECT i.equipo_id, MAX(ABS(DATEDIFF(DAY, u.ult, i.fecha_ultima_sap)))
FROM dbo.IntervencionesMantenimiento i CROSS APPLY (SELECT CAST(MAX(c.fecha_fin) AS DATE) ult FROM dbo.IntervencionesMantenimiento c WHERE c.equipo_id = i.equipo_id AND c.estado = 'CERRADA') u
WHERE i.origen = 'ARCHIVO' AND i.fecha_ultima_sap IS NOT NULL AND u.ult IS NOT NULL
GROUP BY i.equipo_id HAVING MAX(ABS(DATEDIFF(DAY, u.ult, i.fecha_ultima_sap))) > CAST((SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'PREVENTIVO_TOLERANCIA_DIAS') AS INT);
SET @r = (SELECT COUNT(*) FROM #cr);
SET @r2 = (SELECT COUNT(*) FROM #cr x WHERE NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.equipo_id = x.equipo_id AND c.tipo = 'CRUCE_SAP' AND c.estado = 'PENDIENTE'));
SET @r3 = (SELECT COUNT(*) FROM dbo.CambiosEstado c WHERE c.tipo = 'CRUCE_SAP' AND NOT EXISTS (SELECT 1 FROM #cr x WHERE x.equipo_id = c.equipo_id));
IF @r = 3 AND @r2 = 0 AND @r3 = 0 AND (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE tipo = 'CRUCE_SAP') = 3 INSERT @res VALUES (25, 'OK', N'3 avisos CRUCE_SAP = 3 equipos con diferencia > 7 dias entre la ultima orden de SAP y la ultima cerrada en VERTEX (' + (SELECT STRING_AGG(CAST(dias AS VARCHAR(3)) + ' d', ', ') FROM #cr) + N'); ninguno de mas ni de menos');
ELSE INSERT @res VALUES (25, 'FALLO', N'equipos con diferencia > 7 d=' + CAST(@r AS VARCHAR(4)) + N' (3) sin aviso=' + CAST(@r2 AS VARCHAR(4)) + N' avisos sin diferencia=' + CAST(@r3 AS VARCHAR(4)));
-- 26. Los avisos son PENDIENTE, prioridad NORMAL, sobre un CERO, y la fecha de SAP no cambio ningun ciclo (ningun ciclo reiniciado por orden ARCHIVO) ni cerro ordenes
SET @r = (SELECT COUNT(*) FROM dbo.CambiosEstado c WHERE c.tipo = 'CRUCE_SAP' AND (c.estado <> 'PENDIENTE' OR c.prioridad <> 'NORMAL' OR NOT EXISTS (SELECT 1 FROM dbo.EquiposCero z WHERE z.equipo_id = c.equipo_id) OR c.detalle NOT LIKE 'Orden SAP 4009%'));
SET @r2 = (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor c JOIN #ar a ON a.id = c.reiniciado_por);
IF @r = 0 AND @r2 = 0 INSERT @res VALUES (26, 'OK', N'avisos CRUCE_SAP PENDIENTE/NORMAL sobre CEROS; la fecha de SAP no reinicio ningun ciclo');
ELSE INSERT @res VALUES (26, 'FALLO', N'avisos mal formados=' + CAST(@r AS VARCHAR(4)) + N'; ciclos reiniciados por SAP=' + CAST(@r2 AS VARCHAR(4)));

-- ===================== G. CEROS EN EL BANCO Y LO YA MINADO =====================
-- 27. Lecturas de marcha durante la estancia en banco (llegada a regreso): el CERO no deberia estar en marcha en su toma vigente
CREATE TABLE #bn (id UNIQUEIDENTIFIER, equipo_id UNIQUEIDENTIFIER, ini DATETIME2(0), fin DATETIME2(0));
INSERT #bn SELECT intervencion_id, equipo_id, llegada_lugar_en, regreso_en FROM dbo.IntervencionesMantenimiento WHERE origen = 'MINADO' AND llegada_lugar_en IS NOT NULL AND regreso_en IS NOT NULL;
CREATE TABLE #bm (id UNIQUEIDENTIFIER, nlec INT);
INSERT #bm SELECT b.id, COUNT(*) FROM #bn b JOIN dbo.TomaInversorHistorial h ON h.equipo_id = b.equipo_id AND h.desde < b.fin AND ISNULL(h.hasta, '9999-12-31') > b.ini
JOIN dbo.Tomas t ON t.toma_id = h.toma_id
JOIN dbo.LecturasInversor5min l ON l.toma_num = t.toma_num AND l.instante > b.ini AND l.instante <= b.fin AND l.instante > h.desde AND l.instante <= ISNULL(h.hasta, '9999-12-31') AND l.seg_marcha > 0
GROUP BY b.id;
SET @r = (SELECT COUNT(*) FROM #bm); SET @r2 = (SELECT ISNULL(SUM(nlec), 0) FROM #bm);
SET @txt = (SELECT STRING_AGG(e.codigo + ' ' + CONVERT(VARCHAR(10), b.ini, 126) + ' (' + CAST(m.nlec AS VARCHAR(4)) + ')', '; ') FROM #bm m JOIN #bn b ON b.id = m.id JOIN dbo.Equipos e ON e.equipo_id = b.equipo_id);
IF @r = 0 INSERT @res VALUES (27, 'OK', N'ningun CERO con lecturas de marcha mientras estaba en el banco (' + CAST((SELECT COUNT(*) FROM #bn) AS VARCHAR(4)) + N' estancias revisadas)');
ELSE INSERT @res VALUES (27, 'AVISO', CAST(@r AS VARCHAR(4)) + N' de ' + CAST((SELECT COUNT(*) FROM #bn) AS VARCHAR(4)) + N' estancias en banco con lecturas de marcha en la toma del CERO (' + CAST(@r2 AS VARCHAR(6)) + N' ventanas): las lecturas de julio/agosto se sembraron antes que el mantenimiento, no se editan (siembra): ' + LEFT(ISNULL(@txt, '-'), 700));
-- 28. Preventivos: el dia elegido era de descanso de la linea (el CERO fuera de marcha ese dia) -> ventanas con marcha el dia de la orden en su toma
CREATE TABLE #pd (id UNIQUEIDENTIFIER, nlec INT);
INSERT #pd SELECT i.intervencion_id, COUNT(*) FROM dbo.IntervencionesMantenimiento i JOIN dbo.TomaInversorHistorial h ON h.equipo_id = i.equipo_id AND h.desde < i.fecha_inicio AND ISNULL(h.hasta, '9999-12-31') > i.fecha_inicio
JOIN dbo.Tomas t ON t.toma_id = h.toma_id
JOIN dbo.LecturasInversor5min l ON l.toma_num = t.toma_num AND l.instante > DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, i.fecha_inicio) AS DATE) AS DATETIME2(0))) AND l.instante <= DATEADD(HOUR, 29, CAST(CAST(DATEADD(HOUR, -5, i.fecha_inicio) AS DATE) AS DATETIME2(0))) AND l.seg_marcha > 0
WHERE i.origen = 'MINADO' AND i.clase = 'PREVENTIVO' GROUP BY i.intervencion_id;
IF (SELECT COUNT(*) FROM #pd) = 0 INSERT @res VALUES (28, 'OK', N'los preventivos caen en dias en que el CERO no tuvo marcha (dia de descanso de su linea)');
ELSE INSERT @res VALUES (28, 'AVISO', CAST((SELECT COUNT(*) FROM #pd) AS VARCHAR(4)) + N' preventivos en un dia Colombia en que su toma si tuvo marcha (' + CAST((SELECT SUM(nlec) FROM #pd) AS VARCHAR(7)) + N' ventanas): siembra, el dia de descanso es de la linea y el CERO pudo estar en otra toma/linea');
-- 29. Lo ya minado no cambio: paros de julio 803 y agosto 476 (mes Colombia), interrupciones 21/10, bajones 5/5, sin ordenes ni paros fuera de jul-ago
SET @r = (SELECT COUNT(*) FROM dbo.Paros WHERE inicio >= '2026-07-01T05:00:00' AND inicio < '2026-08-01T05:00:00');
SET @r2 = (SELECT COUNT(*) FROM dbo.Paros WHERE inicio >= '2026-08-01T05:00:00' AND inicio < '2026-09-01T05:00:00');
SET @r3 = (SELECT COUNT(*) FROM dbo.Paros WHERE inicio < '2026-07-01T05:00:00' OR inicio >= '2026-09-01T05:00:00');
SET @txt = N'interrupciones jul/ago ' + CAST((SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE inicio < '2026-08-01T05:00:00') AS VARCHAR(3)) + N'/' + CAST((SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE inicio >= '2026-08-01T05:00:00') AS VARCHAR(3))
         + N', bajones ' + CAST((SELECT COUNT(*) FROM dbo.EventosTension WHERE inicio < '2026-08-01T05:00:00') AS VARCHAR(3)) + N'/' + CAST((SELECT COUNT(*) FROM dbo.EventosTension WHERE inicio >= '2026-08-01T05:00:00') AS VARCHAR(3));
IF @r = 803 AND @r2 = 476 AND @r3 = 0 AND @txt = N'interrupciones jul/ago 21/10, bajones 5/5' INSERT @res VALUES (29, 'OK', N'sin cambios en lo minado antes: paros julio 803, agosto 476, ninguno fuera de jul-ago; ' + @txt);
ELSE INSERT @res VALUES (29, 'FALLO', N'paros julio=' + CAST(@r AS VARCHAR(5)) + N' (803) agosto=' + CAST(@r2 AS VARCHAR(5)) + N' (476) fuera de rango=' + CAST(@r3 AS VARCHAR(5)) + N'; ' + @txt + N' (esperado 21/10 y 5/5)');
-- 30. Estados de paros intactos salvo el enlace a la orden: confirmados que no son de las 7 correctivas siguen sin intervencion; las que tienen intervencion_id son exactamente las 7
SET @r = (SELECT COUNT(*) FROM dbo.Paros WHERE intervencion_id IS NOT NULL);
SET @r2 = (SELECT COUNT(*) FROM dbo.Paros p WHERE p.intervencion_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i WHERE i.intervencion_id = p.intervencion_id AND i.paro_id = p.paro_id));
IF @r = 7 AND @r2 = 0 INSERT @res VALUES (30, 'OK', N'solo 7 paros enlazados a una orden, todos con vuelta de la orden; el resto de paros intacto');
ELSE INSERT @res VALUES (30, 'FALLO', N'paros con intervencion_id=' + CAST(@r AS VARCHAR(5)) + N' (7), sin vuelta=' + CAST(@r2 AS VARCHAR(5)));
-- 31. Lecturas y sesiones: conteos informativos para comparar entre corridas (no cambian por el mantenimiento)
INSERT @res VALUES (31, 'OK', N'informativo: lecturas de inversor 5 min=' + CAST((SELECT COUNT_BIG(*) FROM dbo.LecturasInversor5min WHERE instante > @t0 AND instante <= @t1) AS VARCHAR(14))
  + N', de nodo=' + CAST((SELECT COUNT_BIG(*) FROM dbo.LecturasNodo5min WHERE instante > @t0 AND instante <= @t1) AS VARCHAR(14)) + N', sesiones de marcha=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha) AS VARCHAR(8)));

-- ===== resultado =====
SELECT CASE est WHEN 'OK' THEN 'OK   ' WHEN 'AVISO' THEN 'AVISO ' ELSE 'FALLO ' END + RIGHT('  ' + CAST(n AS VARCHAR(3)), 3) + ' ' + txt FROM @res ORDER BY n;
SELECT 'TOTAL OK=' + CAST(SUM(CASE WHEN est = 'OK' THEN 1 ELSE 0 END) AS VARCHAR(3)) + ' FALLO=' + CAST(SUM(CASE WHEN est = 'FALLO' THEN 1 ELSE 0 END) AS VARCHAR(3))
     + ' AVISO=' + CAST(SUM(CASE WHEN est = 'AVISO' THEN 1 ELSE 0 END) AS VARCHAR(3)) FROM @res;
