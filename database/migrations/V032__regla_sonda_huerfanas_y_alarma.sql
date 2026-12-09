SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V032__regla_sonda_huerfanas_y_alarma.sql   (F07 / S3, regla de sonda, 09/12/2026)
-- La sonda es lo unico que identifica el equipo (CEROS, tramos y todo motor con inversor). Una lectura de inversor sin sonda
-- que identifique el equipo queda huerfana (LecturasInversor5min.equipo_num NULL) aunque TomaInversorHistorial tenga un equipo.
--   1. dbo.AvisosLecturasSinIdentificar  NUEVA: un aviso por caja e inversor mientras haya ventanas huerfanas (ACTIVO) y, cuando
--      la sonda identifica el equipo, RESUELTO con el equipo. Alimenta la baliza/alarma de la caja (inversor, no equipo).
--   2. dbo.vw_Bandeja  + tipo LECTURAS_SIN_IDENTIFICAR (igual que SESION_HUERFANA). El tipo de la vista pasa a VARCHAR(30).
-- Los procedimientos (sp_vx_huerfanas_reatribuir, sp_vx_captura_lote_recibir, sp_vx_sesiones_revisar) son R__.
-- Reversa: scripts/29_revertir_V032.sql. Idempotente.
-- ============================================================
SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.AvisosLecturasSinIdentificar', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.AvisosLecturasSinIdentificar (
        aviso_id     BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_AvisosLSI PRIMARY KEY,
        caja_id      UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_AvisosLSI_caja REFERENCES dbo.CajasInversores (caja_id),
        toma_num     SMALLINT         NOT NULL CONSTRAINT FK_AvisosLSI_toma REFERENCES dbo.Tomas (toma_num),   -- ultima toma donde se vio
        inversor_num SMALLINT         NOT NULL CONSTRAINT FK_AvisosLSI_inv  REFERENCES dbo.Inversores (inversor_num),
        desde        DATETIME2(0)     NOT NULL,                                -- primera ventana huerfana
        hasta        DATETIME2(0)     NOT NULL,                                -- ultima ventana huerfana
        ventanas     INT              NOT NULL CONSTRAINT DF_AvisosLSI_vent DEFAULT 0,   -- huerfanas aun sin equipo en [desde, hasta]
        estado       VARCHAR(10)      NOT NULL CONSTRAINT DF_AvisosLSI_estado DEFAULT 'ACTIVO',
        equipo_num   SMALLINT         NULL CONSTRAINT FK_AvisosLSI_equipo REFERENCES dbo.Equipos (equipo_num),   -- al resolverse
        resuelto_en  DATETIME2(0)     NULL,
        creado_en    DATETIME2(3)     NOT NULL CONSTRAINT DF_AvisosLSI_creado DEFAULT SYSUTCDATETIME(),
        CONSTRAINT CK_AvisosLSI_estado CHECK (estado IN ('ACTIVO', 'RESUELTO')),
        CONSTRAINT CK_AvisosLSI_rango  CHECK (hasta >= desde),
        CONSTRAINT CK_AvisosLSI_resuelto CHECK ((estado = 'ACTIVO' AND resuelto_en IS NULL) OR (estado = 'RESUELTO' AND resuelto_en IS NOT NULL))
    );
    -- Un solo aviso activo por caja e inversor
    CREATE UNIQUE INDEX UX_AvisosLSI_activo ON dbo.AvisosLecturasSinIdentificar (caja_id, inversor_num) WHERE estado = 'ACTIVO';
    CREATE INDEX IX_AvisosLSI_estado ON dbo.AvisosLecturasSinIdentificar (estado, desde DESC);
    PRINT '++ Tabla AvisosLecturasSinIdentificar creada.';
END
GO

-- ---------- Numero programable del inversor en su caja (alarma «inversor 1 o 2») ----------
-- Lo programa el administrador al asignar el inversor a la toma. NULL = automatico: el numero de la entrada fisica del ESP32 (Tomas.numero).
IF COL_LENGTH('dbo.TomaInversorHistorial', 'numero_en_caja') IS NULL
BEGIN
    ALTER TABLE dbo.TomaInversorHistorial ADD numero_en_caja TINYINT NULL;
    EXEC (N'ALTER TABLE dbo.TomaInversorHistorial ADD CONSTRAINT CK_TIH_numero_en_caja CHECK (numero_en_caja IS NULL OR numero_en_caja BETWEEN 1 AND 9)');
    PRINT '++ Columna TomaInversorHistorial.numero_en_caja creada.';
END
GO

-- ---------- vw_AlarmaLecturasSinIdentificar: filas de la baliza por nodo (la usa sp_vx_captura_lote_recibir @con_alarma = 1) ----------
CREATE OR ALTER VIEW dbo.vw_AlarmaLecturasSinIdentificar
AS
SELECT n.nodo_id, c.caja_num, c.codigo AS caja_codigo, a.inversor_num, t.numero AS toma_en_caja, a.desde, a.ventanas,
       COALESCE(ih.numero_en_caja, t.numero) AS inversor_en_caja   -- programado por el admin; si no, la entrada del ESP32
FROM dbo.AvisosLecturasSinIdentificar a
JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id
JOIN dbo.AsignacionNodoCaja n ON n.caja_id = a.caja_id AND n.hasta IS NULL
LEFT JOIN dbo.Tomas t ON t.toma_num = a.toma_num
OUTER APPLY (SELECT TOP (1) h.numero_en_caja FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores iv ON iv.inversor_id = h.inversor_id
             WHERE iv.inversor_num = a.inversor_num AND h.hasta IS NULL) ih
WHERE a.estado = 'ACTIVO';
GO

-- ---------- vw_Bandeja: una fila por caso (V023 + LECTURAS_SIN_IDENTIFICAR) ----------
CREATE OR ALTER VIEW dbo.vw_Bandeja
AS
-- CambiosEstado (advertencias y avisos de V013)
SELECT CAST(CASE WHEN c.advertencia_valor_id IS NOT NULL THEN 'ADVERTENCIA' ELSE 'CAMBIO_ESTADO' END AS VARCHAR(30)) AS tipo,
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
WHERE q.revisar_antes_uso = 1
UNION ALL
-- Lecturas de inversor sin sonda que identifique el equipo (regla de sonda): un caso por caja e inversor
SELECT 'LECTURAS_SIN_IDENTIFICAR', CAST(a.aviso_id AS VARCHAR(40)),
       ln.planta_id, cj.linea_id, cj.caja_id, eq.equipo_id,
       CAST(a.desde AS DATETIME2(3)), CASE WHEN a.estado = 'ACTIVO' THEN CAST(NULL AS DATETIME2(3)) ELSE CAST(a.hasta AS DATETIME2(3)) END,
       CAST(NULL AS SMALLINT), CAST(NULL AS SMALLINT),
       CASE WHEN a.estado = 'ACTIVO' THEN 'PENDIENTE' ELSE 'RESUELTO' END,
       CAST(NULL AS UNIQUEIDENTIFIER), CAST(a.resuelto_en AS DATETIME2(3)),
       CAST(CONCAT(N'Inversor ', a.inversor_num, N' de la caja ', cj.codigo, N': ', a.ventanas, N' ventanas sin sonda') AS NVARCHAR(300))
FROM dbo.AvisosLecturasSinIdentificar a
JOIN dbo.CajasInversores cj ON cj.caja_id = a.caja_id
LEFT JOIN dbo.Lineas ln ON ln.linea_id = cj.linea_id
LEFT JOIN dbo.Equipos eq ON eq.equipo_num = a.equipo_num;
GO
