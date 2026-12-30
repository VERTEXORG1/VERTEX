SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.leer_datos_calculo.sql  (V111)
-- Todo lo que el calculo necesita para rehacer desde @desde (UTC). Lo llama solo el servidor. Sin escrituras. @corte = instante del ultimo ajuste
-- anterior a @desde (o @desde si no hay). Resultados:
-- 1) ese ajuste (0 o 1 fila, con su punto_partida); 2) lecturas vigentes desde @corte y la ultima anterior de cada equipo; 3) estados y eventos vigentes que siguen despues
-- de @corte (incluye los que ya estaban en curso y los programados); 4) descargues de esos estados; 5) clima desde @corte - @horas_clima_previas;
-- 6) ultimo calculo de cada tanque hasta @corte. 50400 sin instante. REVERSA: DROP PROCEDURE gas.leer_datos_calculo;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.leer_datos_calculo
    @desde               DATETIME2(0),
    @horas_clima_previas INT = 48
AS
BEGIN
    SET NOCOUNT ON;
    IF @desde IS NULL THROW 50400, N'Indique desde cuando.', 1;
    DECLARE @corte DATETIME2(0) = ISNULL((SELECT MAX(instante) FROM gas.AjustesCalculo WHERE instante < @desde), @desde);

    SELECT * FROM gas.AjustesCalculo WHERE instante = @corte AND instante < @desde;

    SELECT l.lectura_id, e.codigo AS equipo_codigo, l.instante, l.nivel_izq, l.nivel_der, l.magnatel, l.presion_psi, l.temperatura_c,
           l.estimado, l.solo_compara, l.del_operario, l.origen
    FROM gas.LecturasTanque l
    JOIN planta.Equipos e ON e.equipo_num = l.equipo_num
    WHERE l.anulada_en IS NULL
      AND (l.instante >= @corte
           OR l.lectura_id IN (SELECT u.lectura_id
                               FROM (SELECT lectura_id, ROW_NUMBER() OVER (PARTITION BY equipo_num ORDER BY instante DESC, lectura_id DESC) AS n
                                     FROM gas.LecturasTanque WHERE anulada_en IS NULL AND solo_compara = 0 AND instante < @corte) u
                               WHERE u.n = 1))
    ORDER BY l.instante, e.codigo, l.lectura_id;

    SELECT * FROM gas.EstadosDetalle WHERE anulada_en IS NULL AND (fin IS NULL OR fin > @corte) ORDER BY inicio, estado_id;

    SELECT d.descargue_id, s.inicio, s.fin, d.galones, d.propano_pct
    FROM gas.Descargues d
    JOIN planta.EstadosEquipo s ON s.descargue_id = d.descargue_id AND s.anulada_en IS NULL AND s.estado <> 3
    WHERE d.anulada_en IS NULL AND (s.fin IS NULL OR s.fin > @corte)
    ORDER BY s.inicio;

    SELECT instante, aire_c, rocio_c, viento_ms, sol_wm2, lluvia_mm, presion_hpa
    FROM gas.ClimaHoras WHERE instante >= DATEADD(HOUR, -ISNULL(@horas_clima_previas, 48), @corte) ORDER BY instante;

    SELECT e.codigo AS equipo_codigo, c.*
    FROM planta.Equipos e
    CROSS APPLY (SELECT TOP (1) * FROM gas.CalculosTanque q WHERE q.equipo_num = e.equipo_num AND q.instante <= @corte ORDER BY q.instante DESC) c
    ORDER BY e.equipo_num;
END
GO
