SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__produccion.recalcular_fin_tentativo.sql  (F07, decision 121 del 19/12/2026; ESCRITA, SIN APLICAR)
-- Lo llama el backend CADA HORA (y produccion.cambiar_estado_lote tras INICIAR/FINALIZAR/CANCELAR). Sin actor: es un trabajo del sistema (no audita).
-- Parametros (ambos opcionales): @ahora = instante de calculo (por omision SYSUTCDATETIME(); para pruebas), @sistema_id = solo esa linea (por omision todas).
-- Por cada lote EN_PROCESO:
--   1. Inicio real: si Lotes.inicio_real es NULL, se fija = primer paquete con piezas (red.LecturasNodo5Min de las cajas con sensor_piezas de la linea) con instante > inicio_clic de la corrida
--      abierta y <= @ahora; tambien en CorridasLote.inicio_real (fuente 'PAQUETE'). Solo si estaban en NULL: una vez fijado no se modifica.
--   2. piezas a producir = CEILING(m2_esperados / area del formato); hechas = piezas desde el inicio real (instante >= inicio_real) hasta el corte (hora en punto <= @ahora).
--   3. tasa = piezas de la ultima hora (bloque (h-1, h]) con piezas, desde el inicio real; si la ultima hora no tuvo piezas se usa la de la ultima que si (misma tasa) y como el
--      fin se mide desde el corte, el fin se corre esa hora. fin_tentativo = corte + faltan / tasa (minutos hacia abajo). Ejemplo aprobado (10.500 piezas, inicio 14:00):
--      15:00 hechas 1.200 -> 22:45; 16:00 (3.600) -> 18:52; 17:00 sin piezas -> 19:52; 18:00 (5.400) -> 20:50.
--      Sin ninguna hora con piezas (antes de la primera pieza, o sin hora completa): tasa = CapacidadFormato.piezas_min vigente x 60, medida desde @ahora. Sin capacidad: no cambia el fin.
--      Si ya no faltan piezas: fin_tentativo = @ahora.
--   4. Cadena: los lotes PROGRAMADO de la linea, en orden COALESCE(inicio_vigente, inicio_prog), corren: inicio = fin del anterior (el primero, el fin del lote en curso), fin = inicio + su
--      duracion (duracion_estimada_h, o fin_prog - inicio_prog). Se guardan en inicio_vigente / fin_vigente / fin_tentativo (el plan inicio_prog/fin_prog no se toca); pueden pasar de mes.
--      Una linea sin lote EN_PROCESO no encadena nada.
-- 22/12/2026: en modo demo (sistema.modo_demo_activo() = 1, sin sensores) no se hacen los pasos 1-3: fin_tentativo del lote en curso = inicio real (o inicio_vigente, o
--   inicio_clic) + su duracion (duracion_estimada_h, o fin_prog - inicio_prog). El paso 4 no cambia.
-- Resultado: una fila por lote tocado: lote_id, codigo, sistema_id, tipo (EN_CURSO/CADENA), inicio, fin_tentativo, piezas_total, piezas_hechas, piezas_hora.
-- No requiere V093 (solo columnas de V058). Re-ejecutable. REVERSA: DROP PROCEDURE produccion.recalcular_fin_tentativo;
-- ============================================================
CREATE OR ALTER PROCEDURE produccion.recalcular_fin_tentativo
    @ahora      DATETIME2(3) = NULL,
    @sistema_id SMALLINT     = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @ahora = ISNULL(@ahora, SYSUTCDATETIME());
    DECLARE @corte DATETIME2(0) = DATEADD(HOUR, DATEDIFF(HOUR, '19000101', @ahora), CAST('19000101' AS DATETIME2(0)));
    DECLARE @propia BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    DECLARE @demo BIT = sistema.modo_demo_activo();

    CREATE TABLE #res (
        lote_id INT NOT NULL, codigo VARCHAR(20) COLLATE DATABASE_DEFAULT NULL, sistema_id SMALLINT NOT NULL, tipo VARCHAR(8) COLLATE DATABASE_DEFAULT NOT NULL,
        inicio DATETIME2(0) NULL, fin_tentativo DATETIME2(0) NULL, piezas_total DECIMAL(14, 0) NULL, piezas_hechas DECIMAL(14, 0) NULL, piezas_hora DECIMAL(14, 0) NULL);

    BEGIN TRY
        IF @propia = 1 BEGIN TRANSACTION;

        DECLARE @lote INT, @sis SMALLINT, @cod VARCHAR(20), @fmt INT, @esp DECIMAL(12, 2), @ini_real DATETIME2(3), @area DECIMAL(9, 4),
                @total DECIMAL(14, 0), @hechas DECIMAL(14, 0), @tasa DECIMAL(14, 0), @fin DATETIME2(0), @base DATETIME2(0),
                @clic DATETIME2(3), @pm DECIMAL(7, 2), @faltan DECIMAL(14, 0), @min BIGINT;

        DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT l.lote_id, l.sistema_id, l.codigo, l.formato_id, l.m2_esperados, l.inicio_real
            FROM produccion.Lotes l WITH (UPDLOCK)
            WHERE l.estado = 'EN_PROCESO' AND (@sistema_id IS NULL OR l.sistema_id = @sistema_id)
            ORDER BY l.sistema_id, l.lote_id;
        OPEN cur; FETCH NEXT FROM cur INTO @lote, @sis, @cod, @fmt, @esp, @ini_real;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            SELECT @area = NULL, @clic = NULL;
            SELECT @area = f.area_m2 FROM produccion.Formatos f WHERE f.formato_id = @fmt;

            -- Modo demo: sin calculo por piezas; fin = inicio + duracion del lote
            IF @demo = 1
            BEGIN
                SELECT @fin = NULL, @base = NULL;
                SELECT @base = COALESCE(@ini_real, l.inicio_vigente,
                                        (SELECT TOP (1) t.inicio_clic FROM produccion.CorridasLote t WHERE t.lote_id = l.lote_id AND t.cierre_clic IS NULL ORDER BY t.numero DESC),
                                        l.inicio_prog),
                       @min = COALESCE(CAST(ROUND(l.duracion_estimada_h * 60, 0) AS INT), DATEDIFF(MINUTE, l.inicio_prog, l.fin_prog))
                FROM produccion.Lotes l WHERE l.lote_id = @lote;
                SET @fin = DATEADD(MINUTE, CASE WHEN @min < 1 THEN 1 ELSE CAST(@min AS INT) END, @base);
                IF @fin IS NOT NULL
                    UPDATE produccion.Lotes SET fin_tentativo = @fin WHERE lote_id = @lote;
                INSERT INTO #res (lote_id, codigo, sistema_id, tipo, inicio, fin_tentativo)
                VALUES (@lote, @cod, @sis, 'EN_CURSO', @base, @fin);
                FETCH NEXT FROM cur INTO @lote, @sis, @cod, @fmt, @esp, @ini_real;
                CONTINUE;
            END

            -- 1) inicio real (solo si aun no existe)
            IF @ini_real IS NULL
            BEGIN
                SELECT TOP (1) @clic = t.inicio_clic FROM produccion.CorridasLote t
                WHERE t.lote_id = @lote AND t.cierre_clic IS NULL ORDER BY t.numero DESC;
                IF @clic IS NOT NULL
                BEGIN
                    SELECT @ini_real = MIN(pn.instante)
                    FROM red.LecturasNodo5Min pn
                    JOIN red.Cajas c ON c.caja_num = pn.caja_num AND c.sistema_id = @sis AND c.sensor_piezas = 1
                    WHERE pn.instante > @clic AND pn.instante <= @ahora AND pn.piezas > 0;
                    IF @ini_real IS NOT NULL
                    BEGIN
                        UPDATE produccion.Lotes SET inicio_real = @ini_real WHERE lote_id = @lote AND inicio_real IS NULL;
                        UPDATE produccion.CorridasLote SET inicio_real = @ini_real, inicio_fuente = 'PAQUETE'
                        WHERE lote_id = @lote AND cierre_clic IS NULL AND inicio_real IS NULL;
                    END
                END
            END

            -- 2) piezas a producir y hechas
            SET @total = CASE WHEN @area > 0 THEN CAST(CEILING(@esp / @area) AS DECIMAL(14, 0)) END;
            SELECT @hechas = NULL, @tasa = NULL, @fin = NULL, @base = NULL, @pm = NULL;
            IF @ini_real IS NOT NULL
            BEGIN
                -- bloques horarios (h-1, h] desde el inicio real, hasta el corte
                SELECT @hechas = ISNULL(SUM(x.p), 0) FROM (
                    SELECT CAST(SUM(CAST(pn.piezas AS BIGINT)) AS DECIMAL(14, 0)) AS p
                    FROM red.LecturasNodo5Min pn
                    JOIN red.Cajas c ON c.caja_num = pn.caja_num AND c.sistema_id = @sis AND c.sensor_piezas = 1
                    WHERE pn.instante >= @ini_real AND pn.instante <= @corte AND pn.piezas > 0) x;
                SELECT TOP (1) @tasa = b.p
                FROM (SELECT DATEADD(HOUR, DATEDIFF(HOUR, '19000101', DATEADD(SECOND, -1, pn.instante)) + 1, CAST('19000101' AS DATETIME2(0))) AS h_fin,
                             CAST(SUM(CAST(pn.piezas AS BIGINT)) AS DECIMAL(14, 0)) AS p
                      FROM red.LecturasNodo5Min pn
                      JOIN red.Cajas c ON c.caja_num = pn.caja_num AND c.sistema_id = @sis AND c.sensor_piezas = 1
                      WHERE pn.instante >= @ini_real AND pn.instante <= @corte AND pn.piezas > 0
                      GROUP BY DATEADD(HOUR, DATEDIFF(HOUR, '19000101', DATEADD(SECOND, -1, pn.instante)) + 1, CAST('19000101' AS DATETIME2(0)))) b
                WHERE b.p > 0
                ORDER BY b.h_fin DESC;
            END

            IF @total IS NOT NULL
            BEGIN
                IF @tasa IS NOT NULL
                BEGIN
                    SET @faltan = CASE WHEN @total - @hechas > 0 THEN @total - @hechas ELSE 0 END;
                    SET @fin = DATEADD(MINUTE, CAST(FLOOR(@faltan * 60.0 / @tasa) AS INT), @corte);
                END
                ELSE
                BEGIN
                    -- sin hora con piezas: capacidad por formato (piezas/min), medida desde @ahora
                    SELECT TOP (1) @pm = c.piezas_min FROM produccion.CapacidadFormato c
                    WHERE c.sistema_id = @sis AND c.formato_id = @fmt
                      AND c.vigente_desde <= CAST(@ahora AS DATE) AND (c.vigente_hasta IS NULL OR c.vigente_hasta >= CAST(@ahora AS DATE))
                    ORDER BY c.vigente_desde DESC;
                    IF @ini_real IS NOT NULL
                        SELECT @hechas = CAST(ISNULL(SUM(CAST(pn.piezas AS BIGINT)), 0) AS DECIMAL(14, 0))
                        FROM red.LecturasNodo5Min pn
                        JOIN red.Cajas c ON c.caja_num = pn.caja_num AND c.sistema_id = @sis AND c.sensor_piezas = 1
                        WHERE pn.instante >= @ini_real AND pn.instante <= @ahora AND pn.piezas > 0;
                    SET @hechas = ISNULL(@hechas, 0);
                    IF @pm IS NOT NULL AND @pm > 0
                    BEGIN
                        SET @faltan = CASE WHEN @total - @hechas > 0 THEN @total - @hechas ELSE 0 END;
                        SET @fin = DATEADD(MINUTE, CAST(FLOOR(@faltan / @pm) AS INT), CAST(@ahora AS DATETIME2(0)));
                    END
                END
                IF @fin IS NOT NULL
                    UPDATE produccion.Lotes SET fin_tentativo = @fin WHERE lote_id = @lote;
            END
            SELECT @fin = ISNULL(@fin, (SELECT COALESCE(fin_tentativo, fin_vigente, fin_prog) FROM produccion.Lotes WHERE lote_id = @lote));
            INSERT INTO #res (lote_id, codigo, sistema_id, tipo, inicio, fin_tentativo, piezas_total, piezas_hechas, piezas_hora)
            VALUES (@lote, @cod, @sis, 'EN_CURSO', CAST(@ini_real AS DATETIME2(0)), @fin, @total, @hechas, @tasa);

            FETCH NEXT FROM cur INTO @lote, @sis, @cod, @fmt, @esp, @ini_real;
        END
        CLOSE cur; DEALLOCATE cur;

        -- 4) cadena: lotes PROGRAMADO de cada linea con un lote en curso
        DECLARE @sis_c SMALLINT, @id_c INT, @cod_c VARCHAR(20), @dur_min INT, @ini_c DATETIME2(0), @fin_c DATETIME2(0);
        DECLARE cur_s CURSOR LOCAL FAST_FORWARD FOR SELECT DISTINCT sistema_id FROM #res ORDER BY sistema_id;
        OPEN cur_s; FETCH NEXT FROM cur_s INTO @sis_c;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            SELECT @ini_c = MAX(r.fin_tentativo) FROM #res r WHERE r.sistema_id = @sis_c;
            IF @ini_c IS NOT NULL
            BEGIN
                DECLARE cur_l CURSOR LOCAL FAST_FORWARD FOR
                    SELECT l.lote_id, l.codigo,
                           CASE WHEN COALESCE(CAST(ROUND(l.duracion_estimada_h * 60, 0) AS INT), DATEDIFF(MINUTE, l.inicio_prog, l.fin_prog)) < 1 THEN 1
                                ELSE COALESCE(CAST(ROUND(l.duracion_estimada_h * 60, 0) AS INT), DATEDIFF(MINUTE, l.inicio_prog, l.fin_prog)) END
                    FROM produccion.Lotes l WITH (UPDLOCK)
                    WHERE l.sistema_id = @sis_c AND l.estado = 'PROGRAMADO'
                    ORDER BY COALESCE(l.inicio_vigente, l.inicio_prog), l.lote_id;
                OPEN cur_l; FETCH NEXT FROM cur_l INTO @id_c, @cod_c, @dur_min;
                WHILE @@FETCH_STATUS = 0
                BEGIN
                    SET @fin_c = DATEADD(MINUTE, @dur_min, @ini_c);
                    UPDATE produccion.Lotes SET inicio_vigente = @ini_c, fin_vigente = @fin_c, fin_tentativo = @fin_c WHERE lote_id = @id_c;
                    INSERT INTO #res (lote_id, codigo, sistema_id, tipo, inicio, fin_tentativo) VALUES (@id_c, @cod_c, @sis_c, 'CADENA', @ini_c, @fin_c);
                    SET @ini_c = @fin_c;
                    FETCH NEXT FROM cur_l INTO @id_c, @cod_c, @dur_min;
                END
                CLOSE cur_l; DEALLOCATE cur_l;
            END
            FETCH NEXT FROM cur_s INTO @sis_c;
        END
        CLOSE cur_s; DEALLOCATE cur_s;

        IF @propia = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @propia = 1 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    SELECT lote_id, codigo, sistema_id, tipo, inicio, fin_tentativo, piezas_total, piezas_hechas, piezas_hora FROM #res ORDER BY sistema_id, tipo, inicio, lote_id;
END
GO

GO
