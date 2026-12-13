-- 35_limpieza_falsos.sql (minado L3 lote 2): el detector (sp_vx_cambios_estado_detectar) revisa TODAS las lineas con fecha de julio y crea avisos falsos en tomas que no son de L3 (en la cuenta salio CERO-015 de L5 SIN_DATOS 18/07).
-- Lista y BORRA DIRECTO todo CambiosEstado creado durante esta corrida (registrado_en >= INI, hora UTC del servidor al arrancar corre.sh) cuyo equipo/toma NO es de L3. Imprime cada uno. Corre antes de 40/50 para que el indexado no los vea.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
--#INCLUDE plan.inc.sql
DECLARE @l0 DATETIME2(0) = @l0run;
DECLARE @is VARCHAR(17) = '$(INI)', @ini DATETIME2(3);   -- INI = yyyymmddhhmmssfff (sqlcmd -v no admite ':')
SET @ini = DATETIMEFROMPARTS(LEFT(@is, 4), SUBSTRING(@is, 5, 2), SUBSTRING(@is, 7, 2), SUBSTRING(@is, 9, 2), SUBSTRING(@is, 11, 2), SUBSTRING(@is, 13, 2), SUBSTRING(@is, 15, 3));
SELECT ce.cambio_id, ce.tipo, ce.estado, ce.detectado_en, e.codigo AS cero, tm.toma_num INTO #fal
FROM dbo.CambiosEstado ce LEFT JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id LEFT JOIN dbo.Tomas tm ON tm.toma_id = ce.toma_id
WHERE ce.registrado_en >= @ini
  AND NOT EXISTS (SELECT 1 FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id WHERE t.toma_id = ce.toma_id AND c.linea IN (SELECT CAST(value AS INT) FROM STRING_SPLIT(REPLACE('$(LINEAS)', '_', ','), ',')))
  AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h3 JOIN dbo.Tomas t3 ON t3.toma_id = h3.toma_id JOIN dbo.CajasInversores c3 ON c3.caja_id = t3.caja_id WHERE h3.equipo_id = ce.equipo_id AND c3.linea IN (SELECT CAST(value AS INT) FROM STRING_SPLIT(REPLACE('$(LINEAS)', '_', ','), ',')));
SELECT '# 35 falso borrado: ' + ISNULL(cero, '(sin equipo)') + ' toma ' + ISNULL(CAST(toma_num AS VARCHAR(5)), '-') + ' ' + tipo + ' ' + estado + ' detectado ' + CONVERT(VARCHAR(19), detectado_en, 120) FROM #fal ORDER BY detectado_en;
IF EXISTS (SELECT 1 FROM #fal) AND dbo.fn_vx_modo_demo() <> 1 PRINT '# 35 AVISO: modo demo apagado, el disparador impide borrar CambiosEstado';
ELSE
BEGIN
    BEGIN TRAN;
    UPDATE dbo.MinadoFila SET Estado = 'ELIMINADA' WHERE Tabla = N'CambiosEstado' AND Estado <> 'ELIMINADA' AND Clave IN (SELECT CONVERT(NVARCHAR(100), cambio_id) FROM #fal);
    DELETE ce FROM dbo.CambiosEstado ce JOIN #fal f ON f.cambio_id = ce.cambio_id;
    PRINT '# 35 CambiosEstado falsos de otras lineas borrados: ' + CAST(@@ROWCOUNT AS VARCHAR(6));
    COMMIT;
END
