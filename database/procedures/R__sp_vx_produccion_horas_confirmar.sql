SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_produccion_horas_confirmar.sql
-- Confirma las horas reales pendientes de los tramos de produccion (V015) y
-- sella los tramos cerrados. Idempotente: lo llaman el temporizador del backend
-- (cada 5 min), cada accion del lote y la pantalla al abrirse.
--
-- Hora real de un clic (inicio_clic o cierre_clic) en la linea L:
--   el event_time (reloj del ESP32) del primer paquete (menor received_time) de un
--   CERO que estaba en una toma de la linea L al hacer clic, con received_time >= clic.
--   Se usa la hora del clic (fuente CLIC) si:
--     * ningun CERO de la linea envio datos en los CAMBIO_ESTADO_SIN_DATOS_MIN
--       minutos antes del clic, o
--     * pasaron PROD_ESPERA_PAQUETE_MIN minutos desde el clic sin paquete.
--   fin_real nunca queda antes de inicio_real.
-- Sello (al tener fin_real): foto por caja y CERO en ProduccionTramoCajas, totales,
-- sellado_en y hash SHA2_256. Nadie puede editar las horas (trigger de V015).
-- Una sola ejecucion a la vez (sp_getapplock); si otra esta en curso, sale sin hacer nada.
-- Audita PROD_HORA_CONFIRMAR (AUTOMATICO) por cada hora confirmada.
-- Devuelve: confirmadas, sellados, ocupado.
-- [S3] (V030) Al final llama sp_vx_lotes_vencer (sello de fin_abierto_en de los lotes que pasaron su fin vigente, dec. 102); el procedimiento debe existir antes.
-- [S2] (V026) Parametro opcional @instante (default ahora): es el «ahora» de la confirmacion y del sello, para que
--      quien procesa horas pasadas (minado, cierre) use el mismo procedimiento. La linea se une por linea_id del lote
--      (sin «1..6»); PROD_ESPERA_PAQUETE_MIN y CAMBIO_ESTADO_SIN_DATOS_MIN salen de fn_vx_parametro. El sello guarda
--      ademas kwh, seg_marcha, arranques y rol_cero (tabla ancha de 5 minutos) en cada caja y el kwh del tramo.
-- [S3] (V031) Solo los CEROS de la linea dan la hora real (los motores de tramo tambien ocupan puntos de las cajas).
--      kwh del tramo sigue siendo solo CEROS (dec. 48); la energia de los demas equipos va por equipo en ProduccionLoteEquipo
--      (dec. 111), que llenan el cierre del lote y el del mes.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_horas_confirmar
    @instante DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @r INT;
    EXEC @r = sp_getapplock @Resource = 'vx_produccion_horas', @LockMode = 'Exclusive',
                            @LockOwner = 'Session', @LockTimeout = 0;
    IF @r < 0
    BEGIN
        SELECT 0 AS confirmadas, 0 AS sellados, CAST(1 AS BIT) AS ocupado;
        RETURN;
    END

    DECLARE @confirmadas INT = 0, @sellados INT = 0;

    BEGIN TRY
        DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
        DECLARE @espera INT = ISNULL(TRY_CAST(dbo.fn_vx_parametro('PROD_ESPERA_PAQUETE_MIN', 'GLOBAL', NULL, @ahora) AS INT), 15);
        DECLARE @silencio INT = ISNULL(TRY_CAST(dbo.fn_vx_parametro('CAMBIO_ESTADO_SIN_DATOS_MIN', 'GLOBAL', NULL, @ahora) AS INT), 30);
        DECLARE @contexto VARCHAR(20) = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;

        DECLARE @tramo_id INT, @linea_id UNIQUEIDENTIFIER, @lote VARCHAR(20), @numero SMALLINT,
                @inicio_clic DATETIME2(3), @inicio_real DATETIME2(3), @cierre_clic DATETIME2(3), @fin_real DATETIME2(3);

        DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT t.tramo_id FROM dbo.ProduccionTramos t WHERE t.sellado_en IS NULL ORDER BY t.tramo_id;
        OPEN cur;
        FETCH NEXT FROM cur INTO @tramo_id;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            BEGIN TRANSACTION;

            SELECT @linea_id = l.linea_id, @numero = t.numero, @lote = l.codigo,
                   @inicio_clic = t.inicio_clic, @inicio_real = t.inicio_real,
                   @cierre_clic = t.cierre_clic, @fin_real = t.fin_real
            FROM dbo.ProduccionTramos t WITH (UPDLOCK, HOLDLOCK)
            JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id
            WHERE t.tramo_id = @tramo_id;

            DECLARE @paso INT = 1, @clic DATETIME2(3), @hora DATETIME2(3), @fuente VARCHAR(7);
            WHILE @paso <= 2
            BEGIN
                SET @clic = CASE WHEN @paso = 1 AND @inicio_real IS NULL THEN @inicio_clic
                                 WHEN @paso = 2 AND @inicio_real IS NOT NULL AND @cierre_clic IS NOT NULL AND @fin_real IS NULL THEN @cierre_clic END;
                SET @hora = NULL; SET @fuente = NULL;

                IF @clic IS NOT NULL
                BEGIN
                    -- CEROS de la linea al hacer clic
                    DECLARE @ceros TABLE (equipo_id UNIQUEIDENTIFIER PRIMARY KEY);
                    DELETE FROM @ceros;
                    INSERT INTO @ceros (equipo_id)
                    SELECT DISTINCT h.equipo_id
                    FROM dbo.TomaInversorHistorial h
                    JOIN dbo.Tomas tm           ON tm.toma_id = h.toma_id
                    JOIN dbo.CajasInversores c  ON c.caja_id = tm.caja_id AND c.linea_id = @linea_id
                    JOIN dbo.Equipos eq         ON eq.equipo_id = h.equipo_id
                    JOIN dbo.TiposEquipo te     ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo = 'CERO'
                    WHERE h.equipo_id IS NOT NULL AND h.desde <= @clic AND (h.hasta IS NULL OR h.hasta > @clic);

                    SELECT TOP (1) @hora = CAST(m.event_time AS DATETIME2(3))
                    FROM @ceros x
                    JOIN dbo.Mediciones m ON m.equipo_id = x.equipo_id
                                         AND m.event_time >= DATEADD(HOUR, -1, @clic)
                                         AND m.received_time >= @clic
                    ORDER BY m.received_time, m.event_time;

                    IF @hora IS NOT NULL
                        SET @fuente = 'PAQUETE';
                    ELSE IF @ahora >= DATEADD(MINUTE, @espera, @clic)
                         OR NOT EXISTS (SELECT 1
                                        FROM @ceros x
                                        JOIN dbo.Mediciones m ON m.equipo_id = x.equipo_id
                                                             AND m.event_time >= DATEADD(MINUTE, -@silencio - 60, @clic)
                                                             AND m.received_time >= DATEADD(MINUTE, -@silencio, @clic)
                                                             AND m.received_time < @clic)
                        SELECT @hora = @clic, @fuente = 'CLIC';

                    IF @hora IS NOT NULL
                    BEGIN
                        IF @paso = 1
                        BEGIN
                            UPDATE dbo.ProduccionTramos SET inicio_real = @hora, inicio_fuente = @fuente WHERE tramo_id = @tramo_id;
                            SET @inicio_real = @hora;
                        END
                        ELSE
                        BEGIN
                            IF @hora < @inicio_real SET @hora = @inicio_real;
                            UPDATE dbo.ProduccionTramos SET fin_real = @hora, fin_fuente = @fuente WHERE tramo_id = @tramo_id;
                            SET @fin_real = @hora;
                        END
                        SET @confirmadas += 1;

                        DECLARE @det NVARCHAR(300) = CONCAT(@lote, N' tramo ', @numero, N': ',
                            CASE @paso WHEN 1 THEN N'inicio real ' ELSE N'fin real ' END,
                            CONVERT(VARCHAR(19), @hora, 126), N' UTC (',
                            CASE @fuente WHEN 'PAQUETE' THEN N'primer paquete de la linea' ELSE N'hora del clic, sin paquete de la linea' END, N')');
                        INSERT INTO dbo.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_nuevo, detalle)
                        VALUES (NULL, NULL, 'PROD_HORA_CONFIRMAR', 'ProduccionTramos', CAST(@tramo_id AS NVARCHAR(100)), 'EXITO', @contexto,
                                (SELECT CASE @paso WHEN 1 THEN 'inicio_real' ELSE 'fin_real' END AS campo, @hora AS hora, @fuente AS fuente
                                 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
                                @det);
                    END
                END
                SET @paso += 1;
            END

            -- Sello
            IF @fin_real IS NOT NULL
            BEGIN
                INSERT INTO dbo.ProduccionTramoCajas
                    (tramo_id, caja_id, caja_codigo, posicion, equipo_id, cero_codigo, piezas, m2, perdida, obstruido_s, horas, ah,
                     kwh, seg_marcha, arranques, rol_cero)
                SELECT @tramo_id, f.caja_id, f.caja_codigo, f.posicion, f.equipo_id, f.cero_codigo,
                       f.piezas, f.m2, f.perdida, f.obstruido_s, f.horas, f.ah,
                       f.kwh, f.seg_marcha, f.arranques, f.rol_cero
                FROM dbo.fn_vx_produccion_tramo_cajas(@tramo_id) f;

                DECLARE @pz DECIMAL(14, 2), @m2 DECIMAL(14, 4), @perd DECIMAL(14, 2), @obs DECIMAL(12, 4),
                        @horas DECIMAL(12, 4), @ah DECIMAL(14, 4), @kwh DECIMAL(12, 3);
                SELECT @pz = NULL, @m2 = NULL, @perd = NULL, @obs = NULL, @horas = NULL, @ah = NULL, @kwh = NULL;
                SELECT @pz = r.piezas_prom, @m2 = r.m2_prom, @perd = r.perdida, @obs = r.obstruido_s, @horas = r.horas, @ah = r.ah, @kwh = r.kwh
                FROM dbo.fn_vx_produccion_tramo_resumen(@tramo_id) r;

                DECLARE @sellado DATETIME2(3) = @ahora;
                DECLARE @texto NVARCHAR(MAX) = (
                    SELECT t.tramo_id, l.codigo AS lote, t.numero, t.linea, t.formato_id, t.area_m2,
                           t.inicio_clic, t.inicio_por, t.inicio_nota, t.inicio_real, t.inicio_fuente,
                           t.cierre_tipo, t.cierre_clic, t.cierre_por, t.cierre_nota, t.fin_real, t.fin_fuente,
                           @pz AS piezas_prom, @m2 AS m2_prom, @perd AS perdida, @obs AS obstruido_s,
                           @horas AS horas, @ah AS ah, @kwh AS kwh, @sellado AS sellado_en,
                           (SELECT c.caja_codigo, c.cero_codigo, c.piezas, c.m2, c.perdida, c.obstruido_s, c.horas, c.ah, c.kwh
                            FROM dbo.ProduccionTramoCajas c WHERE c.tramo_id = t.tramo_id ORDER BY c.id
                            FOR JSON PATH, INCLUDE_NULL_VALUES) AS cajas
                    FROM dbo.ProduccionTramos t
                    JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id
                    WHERE t.tramo_id = @tramo_id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

                UPDATE dbo.ProduccionTramos
                SET piezas_prom = @pz, m2_prom = @m2, perdida = @perd, obstruido_s = @obs, horas = @horas, ah = @ah, kwh = @kwh,
                    sellado_en = @sellado, hash = HASHBYTES('SHA2_256', @texto)
                WHERE tramo_id = @tramo_id;
                SET @sellados += 1;
            END

            COMMIT TRANSACTION;
            FETCH NEXT FROM cur INTO @tramo_id;
        END
        CLOSE cur;
        DEALLOCATE cur;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sp_releaseapplock @Resource = 'vx_produccion_horas', @LockOwner = 'Session';
        THROW;
    END CATCH

    EXEC sp_releaseapplock @Resource = 'vx_produccion_horas', @LockOwner = 'Session';

    -- [S3] (V030, dec. 102) La vuelta de 5 min tambien sella el vencimiento de los lotes abiertos (idempotente, sin conjuntos de resultados)
    EXEC dbo.sp_vx_lotes_vencer @instante = @instante;

    SELECT @confirmadas AS confirmadas, @sellados AS sellados, CAST(0 AS BIT) AS ocupado;
END
GO
