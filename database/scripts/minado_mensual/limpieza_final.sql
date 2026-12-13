-- limpieza_final.sql (orquestador, 12/12/2026; norma demo: correccion directa, sin tocar procedimientos)
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @adm UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin'), @stb SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'STANDBY_PRODUCCION');
BEGIN TRAN;
-- 1) paros de CERO abiertos cuyo equipo volvio a marchar: fin = primera lectura en marcha (incluye los SIN_SENAL de 5 min en el cambio de corrida)
;WITH x AS (SELECT p.paro_id, (SELECT MIN(li.instante) FROM dbo.LecturasInversor5min li WHERE li.equipo_num = e.equipo_num AND li.instante > p.inicio AND li.seg_marcha > 0) AS nxt
            FROM dbo.Paros p JOIN dbo.Equipos e ON e.equipo_id = p.equipo_id LEFT JOIN dbo.CausasParo c ON c.causa_id = p.causa_id
            WHERE p.fin IS NULL AND p.alcance = 'EQUIPO' AND e.codigo LIKE 'CERO-%' AND ISNULL(c.codigo, '') <> 'FALLA_ELECTRICA')
UPDATE p SET fin = x.nxt FROM dbo.Paros p JOIN x ON x.paro_id = p.paro_id WHERE x.nxt IS NOT NULL;
PRINT '# 1 paros cerrados al volver a marchar: ' + CAST(@@ROWCOUNT AS VARCHAR(5));
-- 2) paro por falla: fin = fin del correctivo del CERO
UPDATE p SET fin = im.fecha_fin
FROM dbo.Paros p JOIN dbo.CausasParo c ON c.causa_id = p.causa_id AND c.codigo = 'FALLA_ELECTRICA'
CROSS APPLY (SELECT TOP (1) i.fecha_fin FROM dbo.IntervencionesMantenimiento i WHERE i.equipo_id = p.equipo_id AND i.clase = 'CORRECTIVO' AND i.fecha_inicio >= DATEADD(HOUR, -2, p.inicio) ORDER BY i.fecha_inicio) im
WHERE p.fin IS NULL AND im.fecha_fin IS NOT NULL;
PRINT '# 2 paros por falla cerrados con el fin del correctivo: ' + CAST(@@ROWCOUNT AS VARCHAR(5));
-- 3) propuestos que siguen parados al corte: CERO conectado y apagado (no lo usa el producto) = STANDBY_PRODUCCION confirmado
UPDATE p SET estado = 'CONFIRMADO', causa_id = @stb, clasificado_por = @adm, clasificado_en = DATEADD(MINUTE, 5, p.inicio), nota = ISNULL(p.nota + N' | ', N'') + N'Minado: CERO conectado y apagado (no lo usa el producto en curso).'
FROM dbo.Paros p JOIN dbo.Equipos e ON e.equipo_id = p.equipo_id WHERE p.fin IS NULL AND p.alcance = 'EQUIPO' AND p.estado = 'PROPUESTO' AND e.codigo LIKE 'CERO-%';
PRINT '# 3 propuestos sin regreso confirmados como STANDBY: ' + CAST(@@ROWCOUNT AS VARCHAR(5));
-- 4) clasificaciones anteriores al fin (regla del registro): clasificado_en = fin + 5 min
UPDATE dbo.Paros SET clasificado_en = DATEADD(MINUTE, 5, fin) WHERE fin IS NOT NULL AND clasificado_en IS NOT NULL AND clasificado_en < fin AND inicio >= '2026-07-01';
PRINT '# 4 clasificaciones corridas al fin: ' + CAST(@@ROWCOUNT AS VARCHAR(5));
-- 5) lotes EN_PROCESO al corte: inicio_real = inicio real del primer tramo (como los cerrados)
UPDATE l SET inicio_real = t.inicio_real FROM dbo.ProduccionLotes l CROSS APPLY (SELECT TOP (1) inicio_real FROM dbo.ProduccionTramos x WHERE x.lote_id = l.lote_id ORDER BY x.numero) t
WHERE l.estado = 'EN_PROCESO' AND l.inicio_real IS NULL AND t.inicio_real IS NOT NULL;
PRINT '# 5 lotes en proceso con inicio real: ' + CAST(@@ROWCOUNT AS VARCHAR(5));
-- 6) SIN_DATOS / SONDA falsos: el CERO tuvo lecturas en los 25 min previos y en los 25 min siguientes a la deteccion
DELETE ce FROM dbo.CambiosEstado ce JOIN dbo.Equipos e ON e.equipo_id = ce.equipo_id
WHERE ce.tipo IN ('SIN_DATOS', 'SONDA') AND ce.detectado_en >= '2026-07-01' AND e.codigo LIKE 'CERO-%' AND ce.paro_id IS NULL
  AND EXISTS (SELECT 1 FROM dbo.LecturasInversor5min li WHERE li.equipo_num = e.equipo_num AND li.instante BETWEEN DATEADD(MINUTE, -25, ce.detectado_en) AND ce.detectado_en)
  AND EXISTS (SELECT 1 FROM dbo.LecturasInversor5min li WHERE li.equipo_num = e.equipo_num AND li.instante > ce.detectado_en AND li.instante <= DATEADD(MINUTE, 25, ce.detectado_en));
PRINT '# 6 SIN_DATOS/SONDA falsos borrados: ' + CAST(@@ROWCOUNT AS VARCHAR(5));
COMMIT;
