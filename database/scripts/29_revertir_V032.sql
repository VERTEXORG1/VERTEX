SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 29_revertir_V032.sql
-- Quita V032: devuelve vw_Bandeja a la definicion de V023 y borra dbo.AvisosLecturasSinIdentificar (pierde sus filas).
-- Los procedimientos R__ (sp_vx_huerfanas_reatribuir, sp_vx_captura_lote_recibir, sp_vx_sesiones_revisar) se revierten ANTES
-- con su version anterior de git (sp_vx_huerfanas_reatribuir se borra). Ejecutar con un login con escritura.
-- La reversion se hace una sola vez, al final del proyecto.
-- ============================================================
SET NOCOUNT ON;
GO
IF OBJECT_ID('dbo.sp_vx_huerfanas_reatribuir', 'P') IS NOT NULL DROP PROCEDURE dbo.sp_vx_huerfanas_reatribuir;
GO
CREATE OR ALTER VIEW dbo.vw_Bandeja
AS
-- CambiosEstado (advertencias y avisos de V013)
SELECT CAST(CASE WHEN c.advertencia_valor_id IS NOT NULL THEN 'ADVERTENCIA' ELSE 'CAMBIO_ESTADO' END AS VARCHAR(20)) AS tipo,
       CAST(c.cambio_id AS VARCHAR(40))           AS caso_id,
       e.planta_id, cj.linea_id, cj.caja_id, c.equipo_id,
       CAST(c.detectado_en AS DATETIME2(3))       AS instante,
       CAST(NULL AS DATETIME2(3))                 AS fin,
       c.causa_id,
       CAST(NULL AS SMALLINT)                     AS causa_sugerida_id,
       CAST(CASE WHEN c.estado = 'PENDIENTE' THEN 'PENDIENTE' ELSE 'RESUELTO' END AS VARCHAR(10)) AS estado,
       c.clasificado_usuario_id                   AS resuelto_por,
       CAST(c.clasificado_en AS DATETIME2(3))     AS resuelto_en,
       CAST(ISNULL(c.detalle, c.tipo) AS NVARCHAR(300)) AS detalle
FROM dbo.CambiosEstado c
JOIN dbo.Equipos e ON e.equipo_id = c.equipo_id
LEFT JOIN dbo.Tomas tm ON tm.toma_id = c.toma_id
LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
WHERE c.tipo <> 'REEMPLAZADO'
UNION ALL
-- Paros
SELECT 'PARO', CAST(p.paro_id AS VARCHAR(40)),
       p.planta_id, p.linea_id, p.caja_id, p.equipo_id,
       CAST(p.inicio AS DATETIME2(3)), CAST(p.fin AS DATETIME2(3)),
       p.causa_id, p.causa_sugerida_id,
       CASE WHEN p.estado = 'PROPUESTO' THEN 'PENDIENTE' ELSE 'RESUELTO' END,
       p.clasificado_por, CAST(p.clasificado_en AS DATETIME2(3)),
       CAST(ISNULL(p.nota, p.alcance) AS NVARCHAR(300))
FROM dbo.Paros p
UNION ALL
-- Interrupciones de energia y red
SELECT CASE WHEN i.clase IN ('RED_LOCAL', 'FALLA_NODO', 'SIN_DATOS') THEN 'NODO_SIN_SENAL' ELSE 'CORTE_ENERGIA' END,
       CAST(i.interrupcion_id AS VARCHAR(40)),
       i.planta_id, i.linea_id, i.caja_id, CAST(NULL AS UNIQUEIDENTIFIER),
       i.inicio, i.fin,
       i.causa_id, CAST(NULL AS SMALLINT),
       CASE WHEN i.causa_id IS NULL THEN 'PENDIENTE' ELSE 'RESUELTO' END,
       i.resuelto_por, CAST(i.resuelto_en AS DATETIME2(3)),
       CAST(i.clase + ' / ' + i.alcance AS NVARCHAR(300))
FROM dbo.InterrupcionesEnergiaRed i
UNION ALL
-- Bajones de tension
SELECT 'BAJON_TENSION', CAST(t.evento_id AS VARCHAR(40)),
       t.planta_id, t.linea_id, t.caja_id, CAST(NULL AS UNIQUEIDENTIFIER),
       CAST(t.inicio AS DATETIME2(3)), CAST(t.fin AS DATETIME2(3)),
       t.causa_id, CAST(NULL AS SMALLINT),
       CASE WHEN t.causa_id IS NULL THEN 'PENDIENTE' ELSE 'RESUELTO' END,
       t.resuelto_por, CAST(t.resuelto_en AS DATETIME2(3)),
       CAST(t.origen_deteccion + ' / ' + t.alcance AS NVARCHAR(300))
FROM dbo.EventosTension t
UNION ALL
-- Sesiones de marcha sin dueno (y las ya resueltas a mano)
SELECT 'SESION_HUERFANA', CAST(s.sesion_id AS VARCHAR(40)),
       COALESCE(eq.planta_id, ln.planta_id), cj.linea_id, cj.caja_id, eq.equipo_id,
       CAST(s.inicio AS DATETIME2(3)), CAST(s.fin AS DATETIME2(3)),
       s.causa_id, CAST(NULL AS SMALLINT),
       CASE WHEN s.estado = 'HUERFANA' AND s.causa_id IS NULL THEN 'PENDIENTE' ELSE 'RESUELTO' END,
       ISNULL(s.resuelto_por, s.asociada_por), CAST(s.resuelto_en AS DATETIME2(3)),
       CAST(ISNULL(s.asociada_nota, s.estado) AS NVARCHAR(300))
FROM dbo.SesionesMarcha s
LEFT JOIN dbo.Equipos eq ON eq.equipo_num = s.equipo_num
LEFT JOIN dbo.Tomas tm ON tm.toma_num = s.toma_num
LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
LEFT JOIN dbo.Lineas ln ON ln.linea_id = cj.linea_id
WHERE s.estado IN ('HUERFANA', 'ASOCIADA_A_MANO', 'DESCARTADA')
UNION ALL
-- CEROS marcados "revisar antes de usar"
SELECT 'REVISAR_ANTES_USO', CAST(q.equipo_id AS VARCHAR(40)),
       q.planta_id, q.linea_id, CAST(NULL AS UNIQUEIDENTIFIER), q.equipo_id,
       CAST(q.revisar_desde AS DATETIME2(3)), CAST(NULL AS DATETIME2(3)),
       CAST(NULL AS SMALLINT), CAST(NULL AS SMALLINT),
       'PENDIENTE', CAST(NULL AS UNIQUEIDENTIFIER), CAST(NULL AS DATETIME2(3)),
       CAST(N'Revisar antes de usar' AS NVARCHAR(300))
FROM dbo.Equipos q
WHERE q.revisar_antes_uso = 1;
GO
IF OBJECT_ID('dbo.vw_AlarmaLecturasSinIdentificar', 'V') IS NOT NULL DROP VIEW dbo.vw_AlarmaLecturasSinIdentificar;
GO
IF OBJECT_ID('dbo.AvisosLecturasSinIdentificar', 'U') IS NOT NULL DROP TABLE dbo.AvisosLecturasSinIdentificar;
GO
IF COL_LENGTH('dbo.TomaInversorHistorial', 'numero_en_caja') IS NOT NULL
BEGIN
    IF OBJECT_ID('dbo.CK_TIH_numero_en_caja', 'C') IS NOT NULL ALTER TABLE dbo.TomaInversorHistorial DROP CONSTRAINT CK_TIH_numero_en_caja;
    ALTER TABLE dbo.TomaInversorHistorial DROP COLUMN numero_en_caja;
END
GO
