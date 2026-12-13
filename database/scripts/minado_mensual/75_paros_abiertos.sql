-- 75_paros_abiertos.sql (minado mensual; generaliza la etapa 70 de L3 lote 2): al corte de datos de la linea (@lf) las sesiones cortadas con SIN_SENAL pasan a PARADA y se borran los paros EQUIPO abiertos de la linea que el detector
-- abrio en ese corte (inicio = @lf, causa sugerida SIN_SENAL_WIFI): la linea no perdio senal, solo termina el rango minado. Correccion directa de demo (sin historial; exige modo demo). No llama sp_vx_*. El error se registra y sigue.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
--#INCLUDE errores_ini.inc.sql
DECLARE @lid UNIQUEIDENTIFIER = (SELECT linea_id FROM dbo.Lineas WHERE numero = @lin), @c14 SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SIN_SENAL_WIFI'), @n1 INT = 0, @n2 INT = 0, @ab INT;
BEGIN TRY
    IF dbo.fn_vx_modo_demo() <> 1 THROW 50002, N'Modo demo apagado: no se pueden borrar paros.', 1;
    BEGIN TRAN;
    SELECT p.paro_id INTO #pa_pb FROM dbo.Paros p WHERE p.alcance = 'EQUIPO' AND p.linea_id = @lid AND p.fin IS NULL AND p.inicio = @lf AND p.causa_sugerida_id = @c14
        AND NOT EXISTS (SELECT 1 FROM dbo.IntervencionesMantenimiento i WHERE i.paro_id = p.paro_id) AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.paro_id = p.paro_id);
    UPDATE s SET fin_motivo = 'PARADA' FROM dbo.SesionesMarcha s JOIN dbo.Tomas tm ON tm.toma_num = s.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id WHERE cj.linea = @lin AND s.fin = @lf AND s.fin_motivo = 'SIN_SENAL';
    SET @n1 = @@ROWCOUNT;
    UPDATE dbo.SesionesMarcha SET paro_id = NULL WHERE paro_id IN (SELECT paro_id FROM #pa_pb);
    DELETE FROM dbo.Paros WHERE paro_id IN (SELECT paro_id FROM #pa_pb);
    SET @n2 = (SELECT COUNT(*) FROM #pa_pb);
    COMMIT;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK;
    PRINT '# ERROR paros abiertos: ' + ERROR_MESSAGE();
    INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'Paros', CONCAT(N'L', @lin, N'|abiertos|', CONVERT(VARCHAR(19), @lf, 126)), CONVERT(CHAR(7), DATEADD(HOUR, -5, @lf), 120), CAST(@lf AS DATETIME2(3)), 'GUARDA_MINADO_L2', LEFT(CONCAT(N'Paros abiertos al corte: ', ERROR_MESSAGE()), 400));
END CATCH
SET @ab = (SELECT COUNT(*) FROM dbo.Paros WHERE alcance = 'EQUIPO' AND linea_id = @lid AND fin IS NULL);
--#INCLUDE errores_fin.inc.sql
PRINT '# 75 sesiones SIN_SENAL a PARADA=' + CAST(@n1 AS VARCHAR(5)) + ', paros del corte borrados=' + CAST(@n2 AS VARCHAR(5)) + ', paros EQUIPO aun abiertos de la linea=' + CAST(@ab AS VARCHAR(5));
