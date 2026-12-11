-- 50_intervalos_resultados.sql (minado 1b2, lote A): ResultadosIndividuales (HORAS_CICLO por motor y HORAS_EQUIPO_AGREGADO por CERO) con el procedimiento normal
-- sp_vx_resultados_individuales_recalcular, derivado de LecturasInversor5min y ContadoresCicloMotor, hasta el cierre del lote. Va DESPUES de 20 (ciclos) y 30 (estados). Re-ejecutable (sin lecturas nuevas no escribe).
-- IntervalosFuncionamiento NO se siembra: tabla congelada desde V021 (la marcha sale de SesionesMarcha por vw_IntervalosFuncionamiento); su disparador solo deja insertar en modo demo y la regla es no insertar directo.
-- Parametros: @lote y @mes; la lista de CEROS es la de L2 del lote A (cambiarla para otros lotes/lineas; vacia = todos los CEROS con lecturas).
SET NOCOUNT ON; SET XACT_ABORT OFF;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE errores_ini.inc.sql
DECLARE @lote VARCHAR(30) = 'L2-2607-01', @mes CHAR(7) = '2026-07', @A1 DATETIME2(0), @em NVARCHAR(400), @eq UNIQUEIDENTIFIER, @c VARCHAR(30), @n INT = 0;
DECLARE @ceros TABLE (codigo VARCHAR(30) PRIMARY KEY);
INSERT @ceros (codigo) VALUES ('CERO-060'), ('CERO-010'), ('CERO-053'), ('CERO-033'), ('CERO-056'), ('CERO-058'), ('CERO-039'), ('CERO-029'), ('CERO-069'), ('CERO-021');
SELECT @A1 = CAST(fin_real AS DATETIME2(0)) FROM dbo.ProduccionLotes WHERE codigo = @lote AND estado = 'TERMINADO';
IF @A1 IS NULL THROW 50404, N'No esta el lote (TERMINADO) indicado en @lote.', 1;
DECLARE @hasta DATETIME2(0) = DATEADD(MINUTE, 5, @A1);
DECLARE ce CURSOR LOCAL FAST_FORWARD FOR
    SELECT e.codigo, e.equipo_id FROM dbo.Equipos e JOIN @ceros z ON z.codigo = e.codigo ORDER BY e.codigo;
OPEN ce; FETCH ce INTO @c, @eq;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @eq, @hasta = @hasta, @silencioso = 1;
        SET @n += 1;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @em = LEFT(CONCAT(N'sp_vx_resultados_individuales_recalcular: ', ERROR_MESSAGE()), 400);
        INSERT #err_minado (tabla, clave, mes, fecha, codigo, detalle) VALUES (N'ResultadosIndividuales', @c, @mes, @A1, 'SIEMBRA_1B2_LOTE_A', @em);
    END CATCH
    FETCH ce INTO @c, @eq;
END
CLOSE ce; DEALLOCATE ce;
PRINT '# CEROS con resultados individuales recalculados=' + CAST(@n AS VARCHAR(9));
PRINT '# IntervalosFuncionamiento: congelada (V021), no se siembra; la marcha sale de SesionesMarcha';
--#INCLUDE errores_fin.inc.sql
