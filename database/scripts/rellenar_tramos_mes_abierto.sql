-- ============================================================
-- rellenar_tramos_mes_abierto.sql  (F07, punto 34)  ESCRITO, SIN CORRER. Una sola vez por base, despues de aplicar, en este orden,
--   migrations/V102__recalculo_por_evento_y_orden.sql y procedures/R__planta.recalcular_estados_equipo.sql. Con login administrador:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -b -i rellenar_tramos_mes_abierto.sql
-- QUE HACE: rehace desde el inicio del mes abierto los tramos de estado (clase 'T') de cada equipo con lecturas en el; reemplaza los
--   calculados con la regla anterior. No toca meses cerrados. Un equipo por transaccion: si uno falla se informa y sigue. Re-ejecutable.
-- ============================================================
SET NOCOUNT ON;
DECLARE @piso DATETIME2(3) = (SELECT DATEADD(MONTH, 1, MAX(mes)) FROM retencion.ArchivosMensuales WHERE tipo = 'COMPILACION');
IF @piso IS NULL THROW 50901, N'No hay ningun mes compilado: definir desde donde calcular.', 1;
DECLARE @eq SMALLINT = -1, @ok INT = 0, @mal INT = 0, @t DATETIME2(3) = SYSUTCDATETIME();
WHILE 1 = 1
BEGIN
    SET @eq = (SELECT MIN(e.equipo_num) FROM planta.Equipos e WHERE e.equipo_num > @eq
               AND EXISTS (SELECT 1 FROM red.LecturasInversor5min l WHERE l.equipo_num = e.equipo_num AND l.instante >= @piso));
    IF @eq IS NULL BREAK;
    BEGIN TRY
        EXEC planta.recalcular_estados_equipo @equipo_num = @eq, @desde_cambio = @piso;
        SET @ok += 1;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SET @mal += 1;
        PRINT CONCAT('Equipo ', @eq, ': ', ERROR_MESSAGE());
    END CATCH
END
SELECT @piso AS desde, @ok AS equipos, @mal AS con_error, DATEDIFF(MILLISECOND, @t, SYSUTCDATETIME()) AS ms;
