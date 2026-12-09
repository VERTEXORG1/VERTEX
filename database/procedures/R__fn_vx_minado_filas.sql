SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_minado_filas.sql  (F07 / S3 · V033, registro del minado)
-- Las filas que inyecta el minado en las tablas operativas, con su Clave (PK en texto; compuesta separada por '|') y la
-- fecha propia del dato (UTC). La usan sp_vx_minado_indexar (para registrar) y sp_vx_minado_revisar (para ver que la fila
-- sigue y su fecha actual). Sin filtro de mes: lo pone quien la llama.
-- NO incluye el lote de captura (PaquetesAdquisicion): su fecha sale de las lecturas comprimidas y la calcula el indexado.
-- Fuera del registro (a proposito): catalogos y ubicaciones del bloque 1 sin fecha propia (Equipos, Motores, Inversores, Tomas,
--   Sondas, Lineas, ...), TomaInversorHistorial (su desde es 00:00 UTC del 01/07 a proposito), Auditoria, LecturasInversor5min /
--   LecturasNodo5min (van por lote de captura), EventosInversor de tipo ARRANQUE y CAMBIO_FRECUENCIA (derivados de las lecturas),
--   y las tablas de cierre mensual que aun no corre el bloque 6 solo se indexan cuando existen filas.
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_minado_filas ()
RETURNS TABLE
AS
RETURN
    SELECT CAST(N'ProduccionLotes' AS SYSNAME) AS Tabla, CONVERT(NVARCHAR(100), lote_id) AS Clave,
           CAST(COALESCE(inicio_real, inicio_vigente, inicio_prog) AS DATETIME2(3)) AS FechaDato
    FROM dbo.ProduccionLotes
    UNION ALL
    SELECT N'ProduccionTramos', CONVERT(NVARCHAR(100), tramo_id), CAST(COALESCE(inicio_real, inicio_clic) AS DATETIME2(3))
    FROM dbo.ProduccionTramos
    UNION ALL
    SELECT N'ProduccionLoteFechas', CONVERT(NVARCHAR(100), fecha_id), CAST(cambiado_en AS DATETIME2(3))
    FROM dbo.ProduccionLoteFechas
    UNION ALL
    SELECT N'ProduccionLoteCierre', CONVERT(NVARCHAR(100), CONCAT_WS(N'|', lote_id, [version])), CAST(cerrado_en AS DATETIME2(3))
    FROM dbo.ProduccionLoteCierre
    UNION ALL
    SELECT N'ProduccionLoteMes', CONVERT(NVARCHAR(100), CONCAT_WS(N'|', lote_id, mes)), DATEADD(HOUR, 5, CAST(mes AS DATETIME2(3)))
    FROM dbo.ProduccionLoteMes
    UNION ALL
    SELECT N'ProduccionLoteEquipo', CONVERT(NVARCHAR(100), CONCAT_WS(N'|', lote_id, mes, equipo_id)), DATEADD(HOUR, 5, CAST(mes AS DATETIME2(3)))
    FROM dbo.ProduccionLoteEquipo
    UNION ALL
    SELECT N'ProgramasMensuales', CONVERT(NVARCHAR(100), programa_id), DATEADD(HOUR, 5, CAST(mes AS DATETIME2(3)))
    FROM dbo.ProgramasMensuales
    UNION ALL
    SELECT N'CalendarioLineas', CONVERT(NVARCHAR(100), cal_id), CAST(desde AS DATETIME2(3))
    FROM dbo.CalendarioLineas
    UNION ALL
    SELECT N'SesionesMarcha', CONVERT(NVARCHAR(100), sesion_id), CAST(inicio AS DATETIME2(3)) FROM dbo.SesionesMarcha
    UNION ALL
    SELECT N'Paros', CONVERT(NVARCHAR(100), paro_id), CAST(inicio AS DATETIME2(3)) FROM dbo.Paros
    UNION ALL
    SELECT N'InterrupcionesEnergiaRed', CONVERT(NVARCHAR(100), interrupcion_id), CAST(inicio AS DATETIME2(3))
    FROM dbo.InterrupcionesEnergiaRed
    UNION ALL
    SELECT N'EventosTension', CONVERT(NVARCHAR(100), evento_id), CAST(inicio AS DATETIME2(3)) FROM dbo.EventosTension
    UNION ALL
    SELECT N'CambiosEstado', CONVERT(NVARCHAR(100), cambio_id), CAST(detectado_en AS DATETIME2(3)) FROM dbo.CambiosEstado
    UNION ALL
    SELECT N'EventosInversor', CONVERT(NVARCHAR(100), evento_id), CAST(instante AS DATETIME2(3))
    FROM dbo.EventosInversor WHERE tipo IN ('FALLA', 'ALARMA', 'SOBRECARGA', 'REARME')
    UNION ALL
    SELECT N'IntervencionesMantenimiento', CONVERT(NVARCHAR(100), intervencion_id), CAST(fecha_inicio AS DATETIME2(3))
    FROM dbo.IntervencionesMantenimiento
    UNION ALL
    SELECT N'CargasOrdenesMant', CONVERT(NVARCHAR(100), carga_id), CAST(cargado_en AS DATETIME2(3)) FROM dbo.CargasOrdenesMant
    UNION ALL
    SELECT N'LecturasMedidorEnergia', CONVERT(NVARCHAR(100), CONCAT_WS(N'|', medidor_id, periodo_desde)),
           DATEADD(HOUR, 5, CAST(periodo_desde AS DATETIME2(3)))
    FROM dbo.LecturasMedidorEnergia
    UNION ALL
    SELECT N'AvisosLecturasSinIdentificar', CONVERT(NVARCHAR(100), aviso_id), CAST(desde AS DATETIME2(3))
    FROM dbo.AvisosLecturasSinIdentificar;
GO
