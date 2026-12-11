SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__fn_vx_ubicacion_cero_en.sql   (F07 / S3, V038; V039 suma el movimiento manual; reglas del usuario 10/12/2026; sin tiempos ni ventanas fijas)
-- UBICACION VIGENTE del CERO en @instante, por EVENTOS: gana la senal MAS RECIENTE entre
--   (a) SONDA: la ultima lectura (LecturasInversor5min, instante <= @instante) con su sonda identificada (equipo_num) -> la CAJA y la linea donde se leyo;
--   (b) BALIZA: la ultima ubicacion registrada con fuente BALIZA (UbicacionesActivo.desde = instante de la senal de la baliza) -> zona y linea del lugar;
--   (c) MANUAL [V039]: el ultimo movimiento hecho a mano (sp_vx_equipo_mover; UbicacionesActivo con fuente distinta de BALIZA) -> el lugar que se indico.
-- Empates: la sonda gana a las demas; el movimiento manual gana a la baliza. Si (a) es la mas reciente el CERO esta CONECTADO en esa caja (puede estar
-- ubicado ahi sin trabajar); si lo es (b), desconectado y ubicado por BALIZA; si lo es (c), desconectado y ubicado por MANUAL (hasta que vuelva a leerse
-- la sonda o llegue otra senal). Sin ninguna: SIN_UBICACION. La toma (listado) no cuenta. El estado y las variables (encendido, corriente, kWh) los da el
-- INVERSOR de cada equipo (LecturasInversor5min), no esta funcion; seg_marcha_ultima solo informa la ultima ventana.
-- No hay constantes de tiempo: «ahora» es el @instante que se pase. vw_UbicacionCeroVigente = la misma foto ahora.
-- Senal de baliza: Balizas.ultima_lectura_en es solo por baliza (sin ubicacion) y EventosPostura es postura; el instante de «donde esta» vive en UbicacionesActivo.desde.
-- Re-ejecutable. Requiere V024 e IX_LectInv5_equipo (equipo_num, instante).
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_ubicacion_cero_en (@instante DATETIME2(3))
RETURNS TABLE
AS
RETURN
SELECT eq.equipo_id, eq.equipo_num, eq.codigo AS equipo_codigo,
       CAST(CASE WHEN g.gana = 'S' THEN 1 ELSE 0 END AS BIT) AS conectado,
       CAST(CASE g.gana WHEN 'S' THEN 'CONECTADO' WHEN 'M' THEN 'MANUAL' WHEN 'B' THEN 'BALIZA' ELSE 'SIN_UBICACION' END AS VARCHAR(13)) AS ubicado_por,
       CASE WHEN g.gana = 'S' THEN ca.caja_id WHEN g.gana = 'M' THEN lg.caja_id END AS caja_id,
       CASE WHEN g.gana = 'S' THEN ca.codigo WHEN g.gana = 'M' THEN cm.codigo END   AS caja_codigo,
       CASE WHEN g.gana = 'S' THEN ca.linea_id ELSE lg.linea_id END                 AS linea_id,
       CASE WHEN g.gana IN ('M', 'B') THEN lg.lugar_id END                          AS lugar_id,
       CASE WHEN g.gana IN ('M', 'B') THEN lg.codigo END                            AS lugar_codigo,
       CASE WHEN g.gana IN ('M', 'B') THEN ab.baliza_id END                         AS baliza_id,
       CASE g.gana WHEN 'M' THEN m.confianza_pct WHEN 'B' THEN b.confianza_pct END  AS confianza_pct,
       CAST(a.instante AS DATETIME2(3)) AS ultima_lectura, CAST(a.seg_marcha AS INT) AS seg_marcha_ultima,
       b.desde AS ultima_senal_baliza,
       m.desde AS ultima_senal_manual
FROM dbo.Equipos eq
JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo = 'CERO'
OUTER APPLY (SELECT TOP (1) li.instante, li.toma_num, li.seg_marcha
             FROM dbo.LecturasInversor5min li
             WHERE li.equipo_num = eq.equipo_num AND li.instante <= @instante
             ORDER BY li.instante DESC) a
OUTER APPLY (SELECT TOP (1) c.caja_id, c.codigo, c.linea_id
             FROM dbo.Tomas tm JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id
             WHERE tm.toma_num = a.toma_num) ca
OUTER APPLY (SELECT TOP (1) u.lugar_id, u.desde, u.confianza_pct
             FROM dbo.UbicacionesActivo u
             WHERE u.tipo_activo = 'EQUIPO' AND u.fuente = 'BALIZA' AND u.activo_id = CAST(eq.equipo_id AS VARCHAR(40)) AND u.desde <= @instante
             ORDER BY u.desde DESC) b
OUTER APPLY (SELECT TOP (1) u.lugar_id, u.desde, u.confianza_pct
             FROM dbo.UbicacionesActivo u
             WHERE u.tipo_activo = 'EQUIPO' AND u.fuente <> 'BALIZA' AND u.activo_id = CAST(eq.equipo_id AS VARCHAR(40)) AND u.desde <= @instante
             ORDER BY u.desde DESC) m
CROSS APPLY (SELECT CASE WHEN a.instante IS NOT NULL AND (b.desde IS NULL OR a.instante >= b.desde) AND (m.desde IS NULL OR a.instante >= m.desde) THEN 'S'
                         WHEN m.desde IS NOT NULL AND (b.desde IS NULL OR m.desde >= b.desde) THEN 'M'
                         WHEN b.desde IS NOT NULL THEN 'B' ELSE 'N' END AS gana) g
LEFT JOIN dbo.Lugares lg ON lg.lugar_id = CASE g.gana WHEN 'M' THEN m.lugar_id WHEN 'B' THEN b.lugar_id END
LEFT JOIN dbo.CajasInversores cm ON cm.caja_id = lg.caja_id
OUTER APPLY (SELECT TOP (1) x.baliza_id FROM dbo.AsignacionBalizaEquipo x
             WHERE x.equipo_id = eq.equipo_id AND x.desde <= @instante AND (x.hasta IS NULL OR x.hasta > @instante)
             ORDER BY x.desde DESC) ab
WHERE eq.activo = 1;
GO

CREATE OR ALTER VIEW dbo.vw_UbicacionCeroVigente AS
SELECT u.* FROM dbo.fn_vx_ubicacion_cero_en(CAST(SYSUTCDATETIME() AS DATETIME2(3))) u;
GO
