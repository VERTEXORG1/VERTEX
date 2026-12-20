SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__bandeja.reatribuir_lecturas_huerfanas.sql   (F07, esquema nuevo v2; requiere V052, V053)
-- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_huerfanas_reatribuir. Cuando una sonda identifica el equipo de un inversor (ventana de
-- red.LecturasInversor5Min con equipo_num), las ventanas huerfanas anteriores de ese inversor pasan solas a ese equipo.
-- CAMBIO DE FIRMA: @toma_num -> @inversor_num (toma_num = inversor_num en v2). Resto igual (@instante, @hasta, @silencioso).
--   @inversor_num / @instante / @hasta: ventanas "ancla" = ventanas con equipo_num del inversor (NULL = todos) con instante = @instante (si @hasta NULL)
--   o entre @instante y @hasta. Sin parametros: revisa todo (administrador, desde la Bandeja).
--   Por cada ancla se recorre hacia atras el inversor: pasan al equipo del ancla las ventanas con equipo_num NULL (y se completa su sonda_id por la REGLA
--   DEL USUARIO si no la tenian: motor_id del movimiento vigente del inversor planta.MovimientosEquipo.motor_id, equipo del ancla] -> funcion de ese motor
--   mantenimiento.Motores.funcion_motor_id] -> sonda del MISMO equipo y de ESA funcion en planta.AsignacionesEquipo vigente en el ancla; sin motor en el movimiento
--   queda NULL: no se toma «la del ancla» ni la unica del equipo, por eso en CERO doble bomba y agitador no se mezclan); el recorrido se detiene en una ventana ya identificada (cualquier equipo). Ya NO hay corte por "otro inversor de la toma":
--   v2 no distingue el inversor fisico de la toma (toma e inversor son la misma llave).
--   Despues: bandeja.EventosInversor (tipos de inversor) sin equipo de esas ventanas; bandeja.SesionesMarcha del inversor con equipo NULL y rango sobre ellas
--   (HUERFANA con causa_id NULL, o ABIERTA) toman el equipo (ASIGNADA si estan cerradas; la ABIERTA sigue ABIERTA); los avisos LECT_SIN_IDENT
--   abiertos de bandeja.AvisosBandeja (la Bandeja) cuyo par de inversores incluye el inversor se recuentan (ventanas, de los DOS inversores del par) y pasan a
--   CERRADO con resuelto_en (y el equipo identificado) cuando ya no quedan ventanas huerfanas en su rango [desde, hasta]. Reemplaza a AvisosLecturasSinIdentificar.
--   Regla del CERO doble sin sonda: el aviso de un par solo se resuelve cuando vuelve la sonda de AMBOS inversores (bomba y agitador).
--   No toca sesiones ASOCIADA_A_MANO ni DESCARTADA, ni HUERFANA con causa resuelta. Idempotente.
-- Devuelve una fila: ventanas, sesiones, avisos_resueltos (nada con @silencioso = 1).
-- NOTA: el cierre del aviso escribe equipo_num (CK_v2_CambEst_forma no lo impide para LECT_SIN_IDENT). sonda_id de ventanas y sesiones: solo por la regla del usuario.
-- ============================================================
CREATE OR ALTER PROCEDURE bandeja.reatribuir_lecturas_huerfanas
    @inversor_num SMALLINT     = NULL,
    @instante     DATETIME2(0) = NULL,
    @hasta        DATETIME2(0) = NULL,
    @silencioso   BIT          = 0       -- 1 = sin conjunto de resultados (lo usa la captura, que ya devuelve el suyo)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @ini DATETIME2(0) = ISNULL(@instante, '0001-01-01');
    DECLARE @fin DATETIME2(0) = CASE WHEN @hasta IS NOT NULL THEN @hasta WHEN @instante IS NOT NULL THEN @instante ELSE '9999-12-31' END;
    DECLARE @ventanas INT = 0, @sesiones INT = 0, @resueltos INT = 0;
    DECLARE @propia BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;

    -- Anclas: ventanas identificadas cuya ventana anterior del inversor es huerfana
    CREATE TABLE #anc (inversor_num SMALLINT NOT NULL, instante DATETIME2(0) NOT NULL, equipo_num SMALLINT NOT NULL, sonda_id SMALLINT NULL,
                       limite DATETIME2(0) NOT NULL, PRIMARY KEY (inversor_num, instante));
    IF @instante IS NULL
        -- Revision completa (sin rango): una sola pasada ordenada por inversor, sin buscar fila por fila
        INSERT INTO #anc (inversor_num, instante, equipo_num, sonda_id, limite)
        SELECT z.inversor_num, z.instante, z.equipo_num, z.sonda_id,
               ISNULL((SELECT MAX(x.instante) FROM red.LecturasInversor5Min x
                       WHERE x.inversor_num = z.inversor_num AND x.instante < z.instante AND x.equipo_num IS NOT NULL), '0001-01-01')
        FROM (SELECT l.inversor_num, l.instante, l.equipo_num, l.sonda_id,
                     LAG(l.equipo_num) OVER (PARTITION BY l.inversor_num ORDER BY l.instante) AS prev_eq,
                     LAG(l.instante)   OVER (PARTITION BY l.inversor_num ORDER BY l.instante) AS prev_i
              FROM red.LecturasInversor5Min l
              WHERE @inversor_num IS NULL OR l.inversor_num = @inversor_num) z
        WHERE z.equipo_num IS NOT NULL AND z.prev_i IS NOT NULL AND z.prev_eq IS NULL AND z.instante <= @fin;
    ELSE
    INSERT INTO #anc (inversor_num, instante, equipo_num, sonda_id, limite)
    SELECT a.inversor_num, a.instante, a.equipo_num, a.sonda_id, ISNULL(b.instante, '0001-01-01')
    FROM red.LecturasInversor5Min a
    CROSS APPLY (SELECT TOP (1) p.instante, p.equipo_num FROM red.LecturasInversor5Min p WITH (INDEX (IX_LectInv5_inversor))   -- seek por inversor (sin la pista recorria la PK desde el final de la tabla)
                 WHERE p.inversor_num = a.inversor_num AND p.instante < a.instante ORDER BY p.instante DESC) pv
    OUTER APPLY (SELECT MAX(x.instante) AS instante FROM red.LecturasInversor5Min x WITH (INDEX (IX_LectInv5_inversor))
                 WHERE x.inversor_num = a.inversor_num AND x.instante < a.instante AND x.equipo_num IS NOT NULL) b
    WHERE a.equipo_num IS NOT NULL AND a.instante BETWEEN @ini AND @fin AND (@inversor_num IS NULL OR a.inversor_num = @inversor_num)
      AND pv.equipo_num IS NULL;

    IF NOT EXISTS (SELECT 1 FROM #anc)
    BEGIN
        IF @silencioso = 0 SELECT 0 AS ventanas, 0 AS sesiones, 0 AS avisos_resueltos;
        RETURN;
    END

    CREATE TABLE #re (inversor_num SMALLINT NOT NULL, instante DATETIME2(0) NOT NULL, equipo_num SMALLINT NOT NULL, sonda_id SMALLINT NULL,
                      ancla DATETIME2(0) NOT NULL, PRIMARY KEY (inversor_num, instante));

    IF @propia = 1 BEGIN TRANSACTION;

    -- Sonda de cada ventana: motor_id del movimiento del inversor (equipo del ancla; el que cubre la ventana, si no el vigente en el ancla) -> funcion del motor
    -- -> sonda del mismo equipo y funcion vigente en el ancla.
    UPDATE l SET equipo_num = a.equipo_num, sonda_id = ISNULL(l.sonda_id, rs.sonda_id)
    OUTPUT inserted.inversor_num, inserted.instante, inserted.equipo_num, inserted.sonda_id, a.instante INTO #re
    FROM red.LecturasInversor5Min l
    JOIN #anc a ON a.inversor_num = l.inversor_num AND l.instante < a.instante AND l.instante > a.limite
    OUTER APPLY (SELECT TOP (1) mo.funcion_motor_id
                 FROM planta.MovimientosEquipo m JOIN mantenimiento.Motores mo ON mo.motor_id = m.motor_id
                 WHERE m.inversor_num = l.inversor_num AND m.equipo_num = a.equipo_num AND m.motor_id IS NOT NULL
                   AND m.desde <= a.instante AND (m.hasta IS NULL OR m.hasta > l.instante)
                 ORDER BY CASE WHEN m.desde <= l.instante THEN 0 ELSE 1 END, m.desde DESC) fn
    OUTER APPLY (SELECT TOP (1) q.sonda_id FROM planta.AsignacionesEquipo q
                 WHERE q.objeto = 'sonda' AND q.equipo_num = a.equipo_num AND q.funcion_motor_id = fn.funcion_motor_id
                   AND q.desde <= a.instante AND (q.hasta IS NULL OR q.hasta > a.instante)
                 ORDER BY q.desde DESC) rs
    WHERE l.equipo_num IS NULL;
    SET @ventanas = @@ROWCOUNT;

    IF @ventanas > 0
    BEGIN
        -- Eventos del inversor de esas ventanas (los de postura no llevan inversor)
        UPDATE e SET equipo_num = r.equipo_num
        FROM bandeja.EventosInversor e
        JOIN #re r ON r.inversor_num = e.inversor_num AND e.instante > DATEADD(MINUTE, -5, r.instante) AND e.instante <= r.instante
        WHERE e.equipo_num IS NULL AND e.tipo <> 'POSTURA';

        -- Sesiones: huerfanas sin causa resuelta, o abiertas sin equipo. No se tocan ASOCIADA_A_MANO ni DESCARTADA.
        UPDATE s SET equipo_num = x.equipo_num,
                     sonda_id = ISNULL(s.sonda_id, x.sonda_id),
                     estado = CASE WHEN s.fin IS NOT NULL THEN 'ASIGNADA' ELSE s.estado END
        FROM bandeja.SesionesMarcha s
        CROSS APPLY (SELECT TOP (1) r.equipo_num, r.sonda_id FROM #re r
                     WHERE r.inversor_num = s.inversor_num AND r.instante BETWEEN s.inicio AND s.ultima_lectura
                     ORDER BY r.instante) x
        WHERE s.equipo_num IS NULL AND ((s.estado = 'HUERFANA' AND s.causa_id IS NULL) OR s.estado = 'ABIERTA');
        SET @sesiones = @@ROWCOUNT;

        -- Avisos LECT_SIN_IDENT de la Bandeja: recontar (los dos inversores del par) y resolver los que ya no tienen ventanas huerfanas
        UPDATE a SET ventanas = (SELECT COUNT(*) FROM red.LecturasInversor5Min l
                                 WHERE l.inversor_num IN (a.inversor_num, a.inversor2_num) AND l.equipo_num IS NULL AND l.instante BETWEEN a.desde AND a.hasta)
        FROM bandeja.AvisosBandeja a
        WHERE a.tipo = 'LECT_SIN_IDENT' AND a.estado <> 'CERRADO'
          AND EXISTS (SELECT 1 FROM #re r WHERE r.inversor_num IN (a.inversor_num, a.inversor2_num));

        UPDATE a SET estado = 'CERRADO', cerrado_por = 'SISTEMA', cerrado_en = SYSUTCDATETIME(), resuelto_en = SYSUTCDATETIME(),
                     equipo_num = (SELECT TOP (1) r.equipo_num FROM #re r WHERE r.inversor_num IN (a.inversor_num, a.inversor2_num) ORDER BY r.instante DESC)
        FROM bandeja.AvisosBandeja a
        WHERE a.tipo = 'LECT_SIN_IDENT' AND a.estado <> 'CERRADO' AND a.ventanas = 0
          AND EXISTS (SELECT 1 FROM #re r WHERE r.inversor_num IN (a.inversor_num, a.inversor2_num));
        SET @resueltos = @@ROWCOUNT;
    END

    IF @propia = 1 COMMIT TRANSACTION;

    IF @silencioso = 0 SELECT @ventanas AS ventanas, @sesiones AS sesiones, @resueltos AS avisos_resueltos;
END
GO
