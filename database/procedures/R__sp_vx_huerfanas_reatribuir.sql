SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_huerfanas_reatribuir.sql  (F07 / S3 · V032, regla de sonda)
-- Cuando una sonda identifica el equipo de una toma, las lecturas huerfanas anteriores de ese inversor pasan solas a ese equipo.
--   @toma_num / @instante / @hasta: ventanas "ancla" = ventanas de LecturasInversor5min con equipo_num (identificado por la sonda)
--     de la toma (NULL = todas las tomas) con instante = @instante (si @hasta NULL) o entre @instante y @hasta (NULL = sin limite).
--     Sin parametros: revisa todo (administrador, desde la Bandeja).
--   Por cada ancla se recorre hacia atras la toma: pasan al equipo del ancla las ventanas con equipo_num NULL y el mismo inversor_num,
--   y el recorrido se detiene en una ventana ya identificada (cualquier equipo) o de otro inversor (cambio de inversor de la toma).
--   Despues: EventosInversor sin equipo de esas ventanas; las SesionesMarcha de la toma con equipo NULL y rango sobre ellas
--   (HUERFANA con causa_id NULL, o ABIERTA) toman el equipo (ASIGNADA si estan cerradas; la ABIERTA sigue ABIERTA); los avisos
--   ACTIVOS de dbo.AvisosLecturasSinIdentificar de esa caja e inversor se actualizan y pasan a RESUELTO (con el equipo) si ya no
--   quedan ventanas huerfanas en su rango.
--   No toca sesiones ASOCIADA_A_MANO ni DESCARTADA, ni HUERFANA con causa resuelta. Idempotente: sin huerfanas por atribuir no cambia nada.
-- Devuelve una fila: ventanas, sesiones, avisos_resueltos (nada con @silencioso = 1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_huerfanas_reatribuir
    @toma_num SMALLINT     = NULL,
    @instante DATETIME2(0) = NULL,
    @hasta    DATETIME2(0) = NULL,
    @silencioso BIT        = 0       -- 1 = sin conjunto de resultados (lo usa la captura, que ya devuelve el suyo)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @ini DATETIME2(0) = ISNULL(@instante, '0001-01-01');
    DECLARE @fin DATETIME2(0) = CASE WHEN @hasta IS NOT NULL THEN @hasta WHEN @instante IS NOT NULL THEN @instante ELSE '9999-12-31' END;
    DECLARE @ventanas INT = 0, @sesiones INT = 0, @resueltos INT = 0;
    DECLARE @propia BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;

    -- Anclas: ventanas identificadas cuya ventana anterior de la toma es huerfana del mismo inversor
    CREATE TABLE #anc (toma_num SMALLINT NOT NULL, instante DATETIME2(0) NOT NULL, inversor_num SMALLINT NOT NULL, equipo_num SMALLINT NOT NULL,
                       limite DATETIME2(0) NOT NULL, PRIMARY KEY (toma_num, instante));
    IF @instante IS NULL
        -- Revision completa (sin rango): una sola pasada ordenada por toma, sin buscar fila por fila
        INSERT INTO #anc (toma_num, instante, inversor_num, equipo_num, limite)
        SELECT z.toma_num, z.instante, z.inversor_num, z.equipo_num,
               ISNULL((SELECT MAX(x.instante) FROM dbo.LecturasInversor5min x
                       WHERE x.toma_num = z.toma_num AND x.instante < z.instante AND (x.equipo_num IS NOT NULL OR x.inversor_num <> z.inversor_num)), '0001-01-01')
        FROM (SELECT l.toma_num, l.instante, l.inversor_num, l.equipo_num,
                     LAG(l.equipo_num)   OVER (PARTITION BY l.toma_num ORDER BY l.instante) AS prev_eq,
                     LAG(l.inversor_num) OVER (PARTITION BY l.toma_num ORDER BY l.instante) AS prev_inv,
                     LAG(l.instante)     OVER (PARTITION BY l.toma_num ORDER BY l.instante) AS prev_i
              FROM dbo.LecturasInversor5min l
              WHERE @toma_num IS NULL OR l.toma_num = @toma_num) z
        WHERE z.equipo_num IS NOT NULL AND z.prev_i IS NOT NULL AND z.prev_eq IS NULL AND z.prev_inv = z.inversor_num AND z.instante <= @fin;
    ELSE
    INSERT INTO #anc (toma_num, instante, inversor_num, equipo_num, limite)
    SELECT a.toma_num, a.instante, a.inversor_num, a.equipo_num, ISNULL(b.instante, '0001-01-01')
    FROM dbo.LecturasInversor5min a
    CROSS APPLY (SELECT TOP (1) p.instante, p.equipo_num, p.inversor_num FROM dbo.LecturasInversor5min p WITH (INDEX (IX_LectInv5_toma))   -- seek por toma (sin la pista recorria PK_LectInv5 hacia atras desde el final de la tabla)
                 WHERE p.toma_num = a.toma_num AND p.instante < a.instante ORDER BY p.instante DESC) pv
    OUTER APPLY (SELECT MAX(x.instante) AS instante FROM dbo.LecturasInversor5min x WITH (INDEX (IX_LectInv5_toma))
                 WHERE x.toma_num = a.toma_num AND x.instante < a.instante AND (x.equipo_num IS NOT NULL OR x.inversor_num <> a.inversor_num)) b
    WHERE a.equipo_num IS NOT NULL AND a.instante BETWEEN @ini AND @fin AND (@toma_num IS NULL OR a.toma_num = @toma_num)
      AND pv.equipo_num IS NULL AND pv.inversor_num = a.inversor_num;

    IF NOT EXISTS (SELECT 1 FROM #anc)
    BEGIN
        IF @silencioso = 0 SELECT 0 AS ventanas, 0 AS sesiones, 0 AS avisos_resueltos;
        RETURN;
    END

    CREATE TABLE #re (toma_num SMALLINT NOT NULL, instante DATETIME2(0) NOT NULL, inversor_num SMALLINT NOT NULL, equipo_num SMALLINT NOT NULL,
                      ancla DATETIME2(0) NOT NULL, PRIMARY KEY (toma_num, instante));

    IF @propia = 1 BEGIN TRANSACTION;

    UPDATE l SET equipo_num = a.equipo_num
    OUTPUT inserted.toma_num, inserted.instante, inserted.inversor_num, inserted.equipo_num, a.instante INTO #re
    FROM dbo.LecturasInversor5min l
    JOIN #anc a ON a.toma_num = l.toma_num AND l.inversor_num = a.inversor_num AND l.instante < a.instante AND l.instante > a.limite
    WHERE l.equipo_num IS NULL;
    SET @ventanas = @@ROWCOUNT;

    IF @ventanas > 0
    BEGIN
        -- Eventos del inversor de esas ventanas
        UPDATE e SET equipo_num = r.equipo_num
        FROM dbo.EventosInversor e
        JOIN #re r ON r.toma_num = e.toma_num AND e.instante > DATEADD(MINUTE, -5, r.instante) AND e.instante <= r.instante
        WHERE e.equipo_num IS NULL;

        -- Sesiones: huerfanas sin causa resuelta, o abiertas sin equipo. No se tocan ASOCIADA_A_MANO ni DESCARTADA.
        UPDATE s SET equipo_num = x.equipo_num,
                     sonda_id = ISNULL(s.sonda_id, sd.sonda_id),
                     estado = CASE WHEN s.fin IS NOT NULL THEN 'ASIGNADA' ELSE s.estado END
        FROM dbo.SesionesMarcha s
        CROSS APPLY (SELECT TOP (1) r.equipo_num, r.ancla FROM #re r
                     WHERE r.toma_num = s.toma_num AND r.inversor_num = s.inversor_num AND r.instante BETWEEN s.inicio AND s.ultima_lectura
                     ORDER BY r.instante) x
        OUTER APPLY (SELECT TOP (1) q.sonda_id FROM dbo.AsignacionSondaCero q
                     JOIN dbo.Equipos e ON e.equipo_id = q.equipo_id
                     WHERE e.equipo_num = x.equipo_num AND q.desde <= x.ancla AND (q.hasta IS NULL OR q.hasta > x.ancla)
                     ORDER BY q.desde DESC) sd
        WHERE s.equipo_num IS NULL AND ((s.estado = 'HUERFANA' AND s.causa_id IS NULL) OR s.estado = 'ABIERTA');
        SET @sesiones = @@ROWCOUNT;

        -- Avisos: recontar y resolver los que ya no tienen ventanas huerfanas
        UPDATE a SET ventanas = (SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num
                                 WHERE t.caja_id = a.caja_id AND l.inversor_num = a.inversor_num AND l.equipo_num IS NULL AND l.instante BETWEEN a.desde AND a.hasta)
        FROM dbo.AvisosLecturasSinIdentificar a
        WHERE a.estado = 'ACTIVO'
          AND EXISTS (SELECT 1 FROM #re r JOIN dbo.Tomas t ON t.toma_num = r.toma_num WHERE t.caja_id = a.caja_id AND r.inversor_num = a.inversor_num);

        UPDATE a SET estado = 'RESUELTO', resuelto_en = CAST(SYSUTCDATETIME() AS DATETIME2(0)),
                     equipo_num = (SELECT TOP (1) r.equipo_num FROM #re r JOIN dbo.Tomas t ON t.toma_num = r.toma_num
                                   WHERE t.caja_id = a.caja_id AND r.inversor_num = a.inversor_num ORDER BY r.instante DESC)
        FROM dbo.AvisosLecturasSinIdentificar a
        WHERE a.estado = 'ACTIVO' AND a.ventanas = 0
          AND EXISTS (SELECT 1 FROM #re r JOIN dbo.Tomas t ON t.toma_num = r.toma_num WHERE t.caja_id = a.caja_id AND r.inversor_num = a.inversor_num);
        SET @resueltos = @@ROWCOUNT;
    END

    IF @propia = 1 COMMIT TRANSACTION;

    IF @silencioso = 0 SELECT @ventanas AS ventanas, @sesiones AS sesiones, @resueltos AS avisos_resueltos;
END
GO
