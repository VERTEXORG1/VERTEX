SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- guarda: solo VERTEX_V2
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2 (base actual: %s).', 16, 1, N'otra');
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__fn_vx_minado_filas_v2.sql  (F07, registro del minado en el esquema v2)
-- ESCRITA, SIN APLICAR. Version v2 de dbo.fn_vx_minado_filas (la vieja no se toca).
-- Las filas que inyecta el minado en las tablas operativas v2, con su Clave (PK en texto; compuesta separada por '|', en el orden de la PK v2) y la
-- fecha propia del dato (UTC). La usan sp_vx_minado_indexar_v2 y sp_vx_minado_revisar_v2. Sin filtro de mes: lo pone quien la llama.
-- Tabla y Clave son varchar (igual que v2.MinadoFila): se comparan sin conversion implicita.
-- NO incluye el lote de captura (v2.Paquetes): su fecha sale de las lecturas comprimidas y la calcula el indexado.
-- TRADUCCION DE NOMBRES (viejo -> nuevo): InterrupcionesEnergiaRed y EventosTension -> EventosRed (tipo ENERGIA / TENSION; evento_red_id);
--   EventosInversor -> Eventos (solo FALLA, ALARMA, SOBRECARGA, REARME; ARRANQUE, CAMBIO_FRECUENCIA y POSTURA son derivados y siguen fuera);
--   CambiosEstado + AvisosLecturasSinIdentificar -> CambiosEstado (cambio_num; los avisos son tipo LECT_SIN_IDENT con fecha = desde;
--   CONTROL_RESUMEN es del control nocturno y queda fuera); LecturasMedidorEnergia (medidor_codigo|desde|hasta).
-- WIFI (EventosRed) no se minaba: queda fuera.
-- TABLAS DEL DIA 3: una funcion en linea se enlaza a sus tablas al crearse, asi que ProduccionLotes, CorridasLote (ProduccionTramos), HistorialPlanes
--   (ProduccionLoteFechas), ProduccionLoteCierre, ProduccionLoteEquipo, ProgramasMensuales, CalendarioSistemas, Intervenciones y CargasOrdenesMant NO estan
--   aqui. Se agregan con CREATE OR ALTER cuando existan (el dia 3), con el mismo patron:
--     SELECT 'ProduccionLotes', CONVERT(varchar(100), lote_id), CAST(COALESCE(inicio_real, inicio_vigente, inicio_prog) AS datetime2(3)) FROM v2.ProduccionLotes
--     ProduccionLoteCierre (lote_id|version, cerrado_en) · ProduccionLoteEquipo (lote_id|mes|equipo_num, mes + 5 h) · ProgramasMensuales (programa_id, mes + 5 h)
--     CalendarioSistemas (cal_id, desde) · Intervenciones (intervencion_num, fecha_inicio) · CargasOrdenesMant (carga_id, cargado_en)
--     CorridasLote (tramo_id, COALESCE(inicio_real, inicio_clic)) · HistorialPlanes (fecha_id, cambiado_en)
--   ProduccionLoteMes pasa a consulta (sin tabla): sus filas del registro se deciden el dia 3.
-- [DIA 3 HECHO] Ya incluye ProduccionLotes, CorridasLote, HistorialPlanes (solo tipo LOTE: las fechas del lote; PROGRAMA y ORDEN_MANT no se minan), ProduccionLoteCierre, ProduccionLoteEquipo,
--   ProgramasMensuales, CalendarioSistemas, Intervenciones y CargasOrdenesMant, con las llaves de V058/V057 (HistorialPlanes: hist_id = fecha_id viejo; ProduccionLoteEquipo: lote|mes|equipo_num).
--   ProduccionLoteMes no entra (pasa a vista v2.vw_ProduccionLoteMes).
-- REVERSA: DROP FUNCTION dbo.fn_vx_minado_filas_v2;
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_minado_filas_v2 ()
RETURNS TABLE
AS
RETURN
    SELECT CAST('SesionesMarcha' AS varchar(40)) AS Tabla, CONVERT(varchar(100), sesion_id) AS Clave, CAST(inicio AS datetime2(3)) AS FechaDato
    FROM v2.SesionesMarcha
    UNION ALL
    SELECT 'Paros', CONVERT(varchar(100), paro_id), CAST(inicio AS datetime2(3)) FROM v2.Paros
    UNION ALL
    SELECT 'EventosRed', CONVERT(varchar(100), evento_red_id), CAST(inicio AS datetime2(3)) FROM v2.EventosRed WHERE tipo IN ('ENERGIA', 'TENSION')
    UNION ALL
    SELECT 'CambiosEstado', CONVERT(varchar(100), cambio_num),
           CAST(CASE WHEN tipo = 'LECT_SIN_IDENT' THEN desde ELSE detectado_en END AS datetime2(3))
    FROM v2.CambiosEstado WHERE tipo <> 'CONTROL_RESUMEN'
    UNION ALL
    SELECT 'Eventos', CONVERT(varchar(100), evento_id), CAST(instante AS datetime2(3))
    FROM v2.Eventos WHERE tipo IN ('FALLA', 'ALARMA', 'SOBRECARGA', 'REARME')
    UNION ALL
    SELECT 'LecturasMedidorEnergia', CONVERT(varchar(100), CONCAT_WS('|', medidor_codigo, desde, hasta)),
           DATEADD(HOUR, 5, CAST(desde AS datetime2(3)))
    FROM v2.LecturasMedidorEnergia
    UNION ALL
    SELECT 'ProduccionLotes', CONVERT(varchar(100), lote_id), CAST(COALESCE(inicio_real, inicio_vigente, inicio_prog) AS datetime2(3)) FROM v2.ProduccionLotes
    UNION ALL
    SELECT 'CorridasLote', CONVERT(varchar(100), tramo_id), CAST(COALESCE(inicio_real, inicio_clic) AS datetime2(3)) FROM v2.CorridasLote
    UNION ALL
    SELECT 'HistorialPlanes', CONVERT(varchar(100), hist_id), CAST(cambiado_en AS datetime2(3)) FROM v2.HistorialPlanes WHERE tipo = 'LOTE'
    UNION ALL
    SELECT 'ProduccionLoteCierre', CONVERT(varchar(100), CONCAT_WS('|', lote_id, [version])), CAST(cerrado_en AS datetime2(3)) FROM v2.ProduccionLoteCierre
    UNION ALL
    SELECT 'ProduccionLoteEquipo', CONVERT(varchar(100), CONCAT_WS('|', lote_id, mes, equipo_num)), DATEADD(HOUR, 5, CAST(mes AS datetime2(3))) FROM v2.ProduccionLoteEquipo
    UNION ALL
    SELECT 'ProgramasMensuales', CONVERT(varchar(100), programa_id), DATEADD(HOUR, 5, CAST(mes AS datetime2(3))) FROM v2.ProgramasMensuales
    UNION ALL
    SELECT 'CalendarioSistemas', CONVERT(varchar(100), cal_id), CAST(desde AS datetime2(3)) FROM v2.CalendarioSistemas
    UNION ALL
    SELECT 'Intervenciones', CONVERT(varchar(100), intervencion_num), CAST(fecha_inicio AS datetime2(3)) FROM v2.Intervenciones
    UNION ALL
    SELECT 'CargasOrdenesMant', CONVERT(varchar(100), carga_id), CAST(cargado_en AS datetime2(3)) FROM v2.CargasOrdenesMant;
GO
SET NOEXEC OFF;
GO
