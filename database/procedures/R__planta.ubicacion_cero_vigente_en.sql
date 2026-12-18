SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__planta.ubicacion_cero_vigente_en.sql   (F07 / V2, version v2 de dbo.fn_vx_ubicacion_cero_en; ESCRITA, SIN EJECUTAR)
-- MISMA LOGICA que la vieja (ver R__fn_vx_ubicacion_cero_en.sql): UBICACION VIGENTE del CERO en @instante, por EVENTOS: gana la senal MAS RECIENTE entre
--   (a) SONDA: la ultima lectura (red.LecturasInversor5Min, instante <= @instante, con equipo_num) -> la caja del inversor donde se leyo;
--   (b) BALIZA: el ultimo movimiento a una ubicacion con fuente BALIZA (planta.MovimientosEquipo.desde = instante de la senal);
--   (c) MANUAL: el ultimo movimiento a una ubicacion con fuente distinta de BALIZA (hecho a mano).
-- Empates: la sonda gana a las demas; el manual gana a la baliza. Sonda mas reciente = CONECTADO en esa caja; baliza = BALIZA; manual = MANUAL; ninguna = SIN_UBICACION.
-- Como la vieja, solo cuenta el instante «desde» (no «hasta»): lo que cuenta es la ultima senal, no la vigencia del tramo. Sin constantes de tiempo.
--
-- CAMBIO DE FIRMA / MAPEO (viejo -> v2)
--   Entrada: igual (@instante DATETIME2(3)). Se llama planta.ubicacion_cero_vigente_en (convencion de los procedimientos v2).
--   equipo_id (guid) -> desaparece (equipo_num smallint, llave unica); equipo_codigo igual.
--   caja_id (guid) -> caja_num (smallint); caja_codigo igual; linea_id (guid) -> sistema_id (smallint);
--   lugar_id (guid) -> ubicacion_id (smallint, conserva el lugar_id viejo); lugar_codigo -> ubicacion_codigo; baliza_id (smallint, ya lo era);
--   confianza_pct -> confianza_pct (viene de planta.MovimientosEquipo.confianza); ultima_lectura, seg_marcha_ultima, ultima_senal_baliza/manual iguales.
--   Tablas: dbo.Equipos/TiposEquipo -> planta.Equipos/TiposEquipo (grupo = 'CERO'); LecturasInversor5min -> red.LecturasInversor5Min (inversor_num -> red.Inversores.caja_num -> red.Cajas);
--   UbicacionesActivo -> planta.MovimientosEquipo (ubicacion_id NOT NULL); Lugares -> planta.Ubicaciones; AsignacionBalizaEquipo -> planta.AsignacionesEquipo (baliza_id NOT NULL).
--   Salvedad: planta.Ubicaciones NO tiene caja_id (Lugares.caja_id estaba NULL en todas las filas): para MANUAL, caja_num/caja_codigo salen NULL (igual que el viejo hoy).
--   La linea en MANUAL/BALIZA sale de planta.Ubicaciones.sistema_id (viejo: Lugares.linea_id).
-- Requiere V050, V051 y V052 (indice por equipo_num, instante en red.LecturasInversor5Min). Re-ejecutable (CREATE OR ALTER). Solo en VERTEX_V2.
-- planta.UbicacionCeroVigente = la misma foto ahora.
-- ============================================================
CREATE OR ALTER FUNCTION planta.ubicacion_cero_vigente_en (@instante DATETIME2(3))
RETURNS TABLE
AS
RETURN
SELECT eq.equipo_num, eq.codigo AS equipo_codigo,
       CAST(CASE WHEN g.gana = 'S' THEN 1 ELSE 0 END AS BIT) AS conectado,
       CAST(CASE g.gana WHEN 'S' THEN 'CONECTADO' WHEN 'M' THEN 'MANUAL' WHEN 'B' THEN 'BALIZA' ELSE 'SIN_UBICACION' END AS VARCHAR(13)) AS ubicado_por,
       CASE WHEN g.gana = 'S' THEN ca.caja_num END                                   AS caja_num,
       CASE WHEN g.gana = 'S' THEN ca.codigo END                                     AS caja_codigo,
       CASE WHEN g.gana = 'S' THEN ca.sistema_id ELSE lg.sistema_id END              AS sistema_id,
       CASE WHEN g.gana IN ('M', 'B') THEN lg.ubicacion_id END                       AS ubicacion_id,
       CASE WHEN g.gana IN ('M', 'B') THEN lg.codigo END                             AS ubicacion_codigo,
       CASE WHEN g.gana IN ('M', 'B') THEN ab.baliza_id END                          AS baliza_id,
       CASE g.gana WHEN 'M' THEN m.confianza WHEN 'B' THEN b.confianza END           AS confianza_pct,
       CAST(a.instante AS DATETIME2(3)) AS ultima_lectura, CAST(a.seg_marcha AS INT) AS seg_marcha_ultima,
       b.desde AS ultima_senal_baliza,
       m.desde AS ultima_senal_manual
FROM planta.Equipos eq
JOIN planta.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.grupo = 'CERO'
OUTER APPLY (SELECT TOP (1) li.instante, li.inversor_num, li.seg_marcha
             FROM red.LecturasInversor5Min li
             WHERE li.equipo_num = eq.equipo_num AND li.instante <= @instante
             ORDER BY li.instante DESC) a
OUTER APPLY (SELECT TOP (1) c.caja_num, c.codigo, c.sistema_id
             FROM red.Inversores iv JOIN red.Cajas c ON c.caja_num = iv.caja_num
             WHERE iv.inversor_num = a.inversor_num) ca
OUTER APPLY (SELECT TOP (1) u.ubicacion_id, u.desde, u.confianza
             FROM planta.MovimientosEquipo u
             WHERE u.equipo_num = eq.equipo_num AND u.ubicacion_id IS NOT NULL AND u.fuente = 'BALIZA' AND u.desde <= @instante
             ORDER BY u.desde DESC) b
OUTER APPLY (SELECT TOP (1) u.ubicacion_id, u.desde, u.confianza
             FROM planta.MovimientosEquipo u
             WHERE u.equipo_num = eq.equipo_num AND u.ubicacion_id IS NOT NULL AND u.fuente <> 'BALIZA' AND u.desde <= @instante
             ORDER BY u.desde DESC) m
CROSS APPLY (SELECT CASE WHEN a.instante IS NOT NULL AND (b.desde IS NULL OR a.instante >= b.desde) AND (m.desde IS NULL OR a.instante >= m.desde) THEN 'S'
                         WHEN m.desde IS NOT NULL AND (b.desde IS NULL OR m.desde >= b.desde) THEN 'M'
                         WHEN b.desde IS NOT NULL THEN 'B' ELSE 'N' END AS gana) g
LEFT JOIN planta.Ubicaciones lg ON lg.ubicacion_id = CASE g.gana WHEN 'M' THEN m.ubicacion_id WHEN 'B' THEN b.ubicacion_id END
OUTER APPLY (SELECT TOP (1) x.baliza_id FROM planta.AsignacionesEquipo x
             WHERE x.equipo_num = eq.equipo_num AND x.baliza_id IS NOT NULL AND x.desde <= @instante AND (x.hasta IS NULL OR x.hasta > @instante)
             ORDER BY x.desde DESC) ab
WHERE eq.activo = 1;
GO

CREATE OR ALTER VIEW planta.UbicacionCeroVigente AS
SELECT u.* FROM planta.ubicacion_cero_vigente_en(CAST(SYSUTCDATETIME() AS DATETIME2(3))) u;
GO
