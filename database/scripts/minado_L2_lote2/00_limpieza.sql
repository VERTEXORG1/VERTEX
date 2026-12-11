-- 00_limpieza.sql (minado L2 lote 2): LIMPIEZA de los residuos del minado viejo de agosto (todo dato con fecha >= 2026-07-28 que no es marca de auditoria real de diciembre).
-- UNICA excepcion a «sin parches» aprobada. Conteos CONFIRMADOS con SELECT el 11/12/2026; guardas THROW por conteo exacto (si algo no coincide no se toca nada). Una transaccion. Requiere modo demo = 1 (disparadores de no borrar).
--  1) TomaInversorHistorial (4 filas con fecha de agosto): se BORRAN las 2 filas vacias abiertas (toma 39 desde 18/08, toma 29 desde 22/08) y se REABREN las 2 cerradas: CERO-039 (toma 29, hasta 22/08 -> NULL: queda con sus 2 tomas vigentes)
--     y la de CERO-021 (toma 39, hasta 18/08): 021 es RESERVA de L2 sin toma (dato del usuario), asi que esa fila queda como una toma VACIA vigente desde 01/07 (equipo y motor NULL, igual que su vecina, toma 40); 021 entra en la etapa 05.
--  2) AvisosLecturasSinIdentificar: 4 filas (ids 60-63, 10/08-01/09) se borran.  3) CambiosEstado: 1 fila SIN_DATOS de CERO-040 (ultima lectura 24/08, detectado 01/09) se borra.
--  4) Equipos.revisar_desde: CERO-054 (12/08) y CERO-012 (26/08): revisar_antes_uso = 0, revisar_cambio_id = NULL, revisar_desde = NULL. (CERO-068, 25/07, es de julio: no se toca; los cambios DCA0.../A1A0... a los que apuntaban no existen.)
--  5) LecturasMedidorEnergia: 3 filas con periodo_hasta 29/07 (medidores 4, 6, 7 = MED-L3, MED-L5, MED-L6, semana 22-29/07) NO son residuo: las escribio el minado de L3/L5/L6 de julio (periodo_desde 22/07, ultima semana del mes recortada a 29/07). SE DEJAN.
--  6) PROPUESTA (se aplica solo con BORRA_SD=1): 5 CambiosEstado SIN_DATOS CERRADOS de CERO-010/033/053/056/060 (detectado 27/07 13:00, ultima lectura = cierre = 21/07 13:00): los creo la revision con el corte de linea en 21/07; al continuar L2 son falsos.
--     La revision NO los reabre ni los corrige (solo cierra los abiertos que vuelven a leer); si no se borran quedan como aviso historico falso. Si 033 y 056 siguen apagados, la revision creara luego sus avisos SIN_DATOS verdaderos.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
IF dbo.fn_vx_modo_demo() <> 1 THROW 50001, N'Modo demo apagado: los disparadores de no borrar protegen TomaInversorHistorial y CambiosEstado.', 1;
DECLARE @lim DATETIME2(0) = '2026-07-28T00:00:00', @borra_sd BIT = CASE WHEN '$(BORRA_SD)' = '1' THEN 1 ELSE 0 END;
DECLARE @e021 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE codigo = 'CERO-021'), @e039 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE codigo = 'CERO-039'), @e040 UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE codigo = 'CERO-040');
IF @e021 IS NULL OR @e039 IS NULL OR @e040 IS NULL THROW 50404, N'Falta CERO-021, CERO-039 o CERO-040.', 1;
DECLARE @tih INT = (SELECT COUNT(*) FROM dbo.TomaInversorHistorial WHERE desde >= @lim OR hasta >= @lim),
        @tih_vacias INT = (SELECT COUNT(*) FROM dbo.TomaInversorHistorial WHERE desde >= @lim AND equipo_id IS NULL AND motivo LIKE N'CERO reasignado: MINADO L2 jul-ago%'),
        @tih_039 INT = (SELECT COUNT(*) FROM dbo.TomaInversorHistorial WHERE equipo_id = @e039 AND desde < @lim AND hasta >= @lim),
        @tih_021 INT = (SELECT COUNT(*) FROM dbo.TomaInversorHistorial WHERE equipo_id = @e021 AND desde < @lim AND hasta >= @lim),
        @av INT = (SELECT COUNT(*) FROM dbo.AvisosLecturasSinIdentificar WHERE desde >= @lim OR hasta >= @lim), @av_ok INT = (SELECT COUNT(*) FROM dbo.AvisosLecturasSinIdentificar WHERE aviso_id BETWEEN 60 AND 63 AND desde >= @lim),
        @ce INT = (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE detectado_en >= @lim OR ultima_lectura >= @lim),
        @ce_ok INT = (SELECT COUNT(*) FROM dbo.CambiosEstado WHERE equipo_id = @e040 AND tipo = 'SIN_DATOS' AND estado = 'CERRADO' AND detectado_en >= @lim),
        @eq INT = (SELECT COUNT(*) FROM dbo.Equipos WHERE revisar_desde >= @lim), @eq_ok INT = (SELECT COUNT(*) FROM dbo.Equipos WHERE revisar_desde >= @lim AND codigo IN ('CERO-012', 'CERO-054')),
        @lm INT = (SELECT COUNT(*) FROM dbo.LecturasMedidorEnergia WHERE periodo_hasta >= @lim);
PRINT '# 00 conteo previo: TomaInversorHistorial=' + CAST(@tih AS VARCHAR(4)) + ' (vacias abiertas=' + CAST(@tih_vacias AS VARCHAR(4)) + ', 039 cerrada=' + CAST(@tih_039 AS VARCHAR(4)) + ', 021 cerrada=' + CAST(@tih_021 AS VARCHAR(4)) + ') avisos=' + CAST(@av AS VARCHAR(4))
    + ' cambios_estado=' + CAST(@ce AS VARCHAR(4)) + ' equipos_revisar=' + CAST(@eq AS VARCHAR(4)) + ' lecturas_medidor(se dejan)=' + CAST(@lm AS VARCHAR(4));
IF @tih + @av + @ce + @eq = 0 PRINT '# 00 ya esta limpio: nada que hacer';
ELSE
BEGIN
    IF @tih <> 4 OR @tih_vacias <> 2 OR @tih_039 <> 1 OR @tih_021 <> 1 OR @av <> 4 OR @av_ok <> 4 OR @ce <> 1 OR @ce_ok <> 1 OR @eq <> 2 OR @eq_ok <> 2 OR @lm <> 3
        THROW 50006, N'El conteo previo no coincide con lo esperado (TIH 4 = 2 vacias + 039 + 021; avisos 4; cambios 1; equipos 2; lecturas de medidor 3). No se toca nada.', 1;
    BEGIN TRAN;
    DELETE dbo.TomaInversorHistorial WHERE desde >= @lim AND equipo_id IS NULL AND motivo LIKE N'CERO reasignado: MINADO L2 jul-ago%';
    IF @@ROWCOUNT <> 2 THROW 50006, N'No se borraron las 2 filas vacias de agosto.', 1;
    UPDATE dbo.TomaInversorHistorial SET hasta = NULL WHERE equipo_id = @e039 AND desde < @lim AND hasta >= @lim;
    IF @@ROWCOUNT <> 1 THROW 50006, N'No se reabrio la toma de CERO-039.', 1;
    UPDATE dbo.TomaInversorHistorial SET equipo_id = NULL, motor_id = NULL, hasta = NULL WHERE equipo_id = @e021 AND desde < @lim AND hasta >= @lim;
    IF @@ROWCOUNT <> 1 THROW 50006, N'No quedo vacia la toma de CERO-021.', 1;
    DELETE dbo.AvisosLecturasSinIdentificar WHERE aviso_id BETWEEN 60 AND 63 AND desde >= @lim;
    IF @@ROWCOUNT <> 4 THROW 50006, N'No se borraron los 4 avisos.', 1;
    UPDATE dbo.MinadoFila SET Estado = 'ELIMINADA' WHERE Tabla = N'CambiosEstado' AND Clave IN (SELECT CONVERT(NVARCHAR(100), cambio_id) FROM dbo.CambiosEstado WHERE equipo_id = @e040 AND tipo = 'SIN_DATOS' AND detectado_en >= @lim) AND Estado <> 'ELIMINADA';
    DELETE dbo.CambiosEstado WHERE equipo_id = @e040 AND tipo = 'SIN_DATOS' AND estado = 'CERRADO' AND detectado_en >= @lim;
    IF @@ROWCOUNT <> 1 THROW 50006, N'No se borro el cambio de estado de CERO-040.', 1;
    UPDATE dbo.Equipos SET revisar_antes_uso = 0, revisar_cambio_id = NULL, revisar_desde = NULL WHERE revisar_desde >= @lim AND codigo IN ('CERO-012', 'CERO-054');
    IF @@ROWCOUNT <> 2 THROW 50006, N'No se limpiaron las 2 marcas de revision.', 1;
    IF EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial WHERE desde >= @lim OR hasta >= @lim) OR EXISTS (SELECT 1 FROM dbo.AvisosLecturasSinIdentificar WHERE desde >= @lim) OR EXISTS (SELECT 1 FROM dbo.CambiosEstado WHERE detectado_en >= @lim OR ultima_lectura >= @lim)
        OR EXISTS (SELECT 1 FROM dbo.Equipos WHERE revisar_desde >= @lim) THROW 50006, N'Quedan residuos de agosto.', 1;
    IF (SELECT COUNT(*) FROM dbo.TomaInversorHistorial WHERE equipo_id = @e039 AND hasta IS NULL) <> 2 THROW 50006, N'CERO-039 debe quedar con 2 tomas vigentes.', 1;
    IF EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial WHERE equipo_id = @e021) THROW 50006, N'CERO-021 debe quedar sin historial de toma.', 1;
    COMMIT;
    PRINT '# 00 hecho: 2 filas vacias borradas, 039 reabierta (2 tomas), toma de 021 vacia, 4 avisos y 1 cambio de estado borrados, 2 marcas de revision limpiadas';
END
-- 6) SIN_DATOS falsos de los CEROS de L2 que seguiran leyendo (propuesta; solo con BORRA_SD=1)
DECLARE @sd INT = (SELECT COUNT(*) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'SIN_DATOS' AND ce.estado = 'CERRADO' AND ce.detectado_en = '2026-07-27T13:00:00' AND ce.ultima_lectura = '2026-07-21T13:00:00'
                                  AND ce.cerrado_en = '2026-07-21T13:00:00' AND e.codigo IN ('CERO-010', 'CERO-053', 'CERO-060'));
IF @sd = 0 PRINT '# 00 los 3 SIN_DATOS falsos de L2 ya no estan';
ELSE IF @borra_sd = 0 PRINT '# 00 PROPUESTA (BORRA_SD=0, no se borra): ' + CAST(@sd AS VARCHAR(3)) + ' avisos SIN_DATOS CERRADOS falsos de 010/053/060 (033 y 056 si se apagan: su aviso es verdadero) (detectado 27/07, ultima lectura = cierre 21/07). Corre con BORRA_SD=1 para borrarlos.';
ELSE
BEGIN
    IF @sd <> 3 THROW 50006, N'Se esperaban 3 SIN_DATOS falsos de L2.', 1;
    BEGIN TRAN;
    UPDATE dbo.MinadoFila SET Estado = 'ELIMINADA' WHERE Tabla = N'CambiosEstado' AND Estado <> 'ELIMINADA' AND Clave IN (SELECT CONVERT(NVARCHAR(100), ce.cambio_id) FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id
        WHERE ce.tipo = 'SIN_DATOS' AND ce.estado = 'CERRADO' AND ce.detectado_en = '2026-07-27T13:00:00' AND ce.cerrado_en = '2026-07-21T13:00:00' AND e.codigo IN ('CERO-010', 'CERO-053', 'CERO-060'));
    DELETE ce FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id WHERE ce.tipo = 'SIN_DATOS' AND ce.estado = 'CERRADO' AND ce.detectado_en = '2026-07-27T13:00:00' AND ce.cerrado_en = '2026-07-21T13:00:00' AND e.codigo IN ('CERO-010', 'CERO-053', 'CERO-060');
    IF @@ROWCOUNT <> 3 THROW 50006, N'No se borraron los 3 SIN_DATOS falsos.', 1;
    COMMIT;
    PRINT '# 00 borrados los 3 SIN_DATOS falsos de 010/053/060 (033 y 056 si se apagan: su aviso es verdadero)';
END
