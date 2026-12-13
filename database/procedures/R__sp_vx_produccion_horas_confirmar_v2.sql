SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_produccion_horas_confirmar_v2.sql  (F07, esquema v2; version de R__sp_vx_produccion_horas_confirmar.sql)
-- ESCRITA, SIN APLICAR. Confirma las horas reales pendientes de las corridas y sella las cerradas. Misma logica, parametro (@instante) y resultado (confirmadas, sellados, ocupado).
-- Hora real: primera lectura de 5 min EN MARCHA de un CERO (por sonda, equipo_num) de los inversores de las cajas del sistema, llegada (instante + atraso_min) >= clic; respaldo: hora del clic
-- (CLIC) tras PROD_ESPERA_PAQUETE_MIN o si ningun CERO envio datos en CAMBIO_ESTADO_SIN_DATOS_MIN antes. Una sola ejecucion (sp_getapplock). Audita PROD_HORA_CONFIRMAR (AUTOMATICO).
-- CAMBIOS: ProduccionTramos -> v2.CorridasLote; linea_id -> sistema_id; CajasInversores/Tomas/LecturasInversor5min(toma_num) -> v2.Cajas/v2.Inversores/v2.LecturasInversor5min(inversor_num);
--   fn_vx_parametro / ConfiguracionSistema -> v2.Parametros (fila GLOBAL vigente en @ahora); fn_vx_modo_demo -> dbo.fn_vx_modo_demo_v2(); auditoria a v2.Auditoria.
--   SELLO: ya no existe ProduccionTramoCajas (sin tabla): se sellan los totales y el hash en la misma fila de CorridasLote. El hash cubre los datos de la corrida y el desglose por caja de
--   dbo.fn_vx_corrida_cajas_v2 (granularidad diaria): el texto hasheado NO es igual al de la vieja. Al final llama dbo.sp_vx_lotes_vencer_v2 (Produccion, otro agente).
-- Requiere dbo.fn_vx_produccion_tramo_resumen_v2, dbo.fn_vx_corrida_cajas_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_horas_confirmar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_horas_confirmar_v2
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
        DECLARE @espera INT = ISNULL(TRY_CAST((SELECT TOP (1) p.valor FROM v2.Parametros p WHERE p.clave = 'PROD_ESPERA_PAQUETE_MIN' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL
                                               AND p.vigente_desde <= @ahora AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @ahora) ORDER BY p.vigente_desde DESC) AS INT), 15);
        DECLARE @silencio INT = ISNULL(TRY_CAST((SELECT TOP (1) p.valor FROM v2.Parametros p WHERE p.clave = 'CAMBIO_ESTADO_SIN_DATOS_MIN' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL
                                                 AND p.vigente_desde <= @ahora AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @ahora) ORDER BY p.vigente_desde DESC) AS INT), 30);
        DECLARE @cero_max DECIMAL(18, 6) = ISNULL(TRY_CAST((SELECT TOP (1) p.valor FROM v2.Parametros p WHERE p.clave = 'CORRIENTE_CERO_MAX' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL
                                                            AND p.vigente_desde <= @ahora AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @ahora) ORDER BY p.vigente_desde DESC) AS DECIMAL(18, 6)), 0.1);
        DECLARE @contexto VARCHAR(20) = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
        DECLARE @sin_sello BIT = dbo.fn_vx_modo_demo_v2();

        DECLARE @tramo_id INT, @sistema_id SMALLINT, @lote VARCHAR(20), @numero SMALLINT,
                @inicio_clic DATETIME2(3), @inicio_real DATETIME2(3), @cierre_clic DATETIME2(3), @fin_real DATETIME2(3);

        DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT t.tramo_id FROM v2.CorridasLote t WHERE t.sellado_en IS NULL ORDER BY t.tramo_id;
        OPEN cur;
        FETCH NEXT FROM cur INTO @tramo_id;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            BEGIN TRANSACTION;

            SELECT @sistema_id = l.sistema_id, @numero = t.numero, @lote = l.codigo,
                   @inicio_clic = t.inicio_clic, @inicio_real = t.inicio_real,
                   @cierre_clic = t.cierre_clic, @fin_real = t.fin_real
            FROM v2.CorridasLote t WITH (UPDLOCK, HOLDLOCK)
            JOIN v2.ProduccionLotes l ON l.lote_id = t.lote_id
            WHERE t.tramo_id = @tramo_id;

            DECLARE @paso INT = 1, @clic DATETIME2(3), @hora DATETIME2(3), @fuente VARCHAR(7);
            WHILE @paso <= 2
            BEGIN
                SET @clic = CASE WHEN @paso = 1 AND @inicio_real IS NULL THEN @inicio_clic
                                 WHEN @paso = 2 AND @inicio_real IS NOT NULL AND @cierre_clic IS NOT NULL AND @fin_real IS NULL THEN @cierre_clic END;
                SET @hora = NULL; SET @fuente = NULL;

                IF @clic IS NOT NULL
                BEGIN
                    -- CEROS del sistema al hacer clic, POR SONDA: equipos con lecturas atribuidas a un inversor de las cajas del sistema en la ventana del clic (5 min antes y despues)
                    DECLARE @ceros TABLE (equipo_num SMALLINT NOT NULL PRIMARY KEY);
                    DELETE FROM @ceros;
                    INSERT INTO @ceros (equipo_num)
                    SELECT DISTINCT eq.equipo_num
                    FROM v2.Cajas c
                    JOIN v2.Inversores iv              ON iv.caja_num = c.caja_num
                    JOIN v2.LecturasInversor5min li    ON li.inversor_num = iv.inversor_num AND li.equipo_num IS NOT NULL
                                                      AND li.instante >= DATEADD(MINUTE, -5, @clic) AND li.instante <= DATEADD(MINUTE, 5, @clic)
                    JOIN v2.Equipos eq                 ON eq.equipo_num = li.equipo_num
                    JOIN v2.TiposEquipo te             ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo LIKE 'CERO%'
                    WHERE c.sistema_id = @sistema_id;

                    -- primera lectura EN MARCHA de un CERO del sistema, llegada (instante + atraso_min) >= clic
                    SELECT TOP (1) @hora = CAST(li.instante AS DATETIME2(3))
                    FROM v2.Cajas c
                    JOIN v2.Inversores iv              ON iv.caja_num = c.caja_num
                    JOIN v2.LecturasInversor5min li    ON li.inversor_num = iv.inversor_num AND li.equipo_num IS NOT NULL
                                                      AND li.instante >= DATEADD(HOUR, -1, @clic)
                                                      AND DATEADD(MINUTE, li.atraso_min, li.instante) >= @clic
                                                      AND (li.seg_marcha > 0 OR li.corr_prom_ca / 100.0 > @cero_max)
                    JOIN v2.Equipos eq                 ON eq.equipo_num = li.equipo_num
                    JOIN v2.TiposEquipo te             ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo LIKE 'CERO%'
                    WHERE c.sistema_id = @sistema_id
                    ORDER BY DATEADD(MINUTE, li.atraso_min, li.instante), li.instante;

                    IF @hora IS NOT NULL
                        SET @fuente = 'PAQUETE';
                    ELSE IF @ahora >= DATEADD(MINUTE, @espera, @clic)
                         OR NOT EXISTS (SELECT 1
                                        FROM @ceros x
                                        JOIN v2.LecturasInversor5min li ON li.equipo_num = x.equipo_num
                                                             AND li.instante >= DATEADD(MINUTE, -@silencio - 60, @clic)
                                                             AND DATEADD(MINUTE, li.atraso_min, li.instante) >= DATEADD(MINUTE, -@silencio, @clic)
                                                             AND DATEADD(MINUTE, li.atraso_min, li.instante) < @clic)
                        SELECT @hora = @clic, @fuente = 'CLIC';

                    IF @hora IS NOT NULL
                    BEGIN
                        IF @paso = 1
                        BEGIN
                            UPDATE v2.CorridasLote SET inicio_real = @hora, inicio_fuente = @fuente WHERE tramo_id = @tramo_id;
                            SET @inicio_real = @hora;
                        END
                        ELSE
                        BEGIN
                            IF @hora < @inicio_real SET @hora = @inicio_real;
                            UPDATE v2.CorridasLote SET fin_real = @hora, fin_fuente = @fuente WHERE tramo_id = @tramo_id;
                            SET @fin_real = @hora;
                        END
                        SET @confirmadas += 1;

                        DECLARE @det NVARCHAR(300) = CONCAT(@lote, N' tramo ', @numero, N': ',
                            CASE @paso WHEN 1 THEN N'inicio real ' ELSE N'fin real ' END,
                            CONVERT(VARCHAR(19), @hora, 126), N' UTC (',
                            CASE @fuente WHEN 'PAQUETE' THEN N'primer paquete del sistema' ELSE N'hora del clic, sin paquete del sistema' END, N')');
                        INSERT INTO v2.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_nuevo, detalle)
                        VALUES (NULL, NULL, 'PROD_HORA_CONFIRMAR', 'CorridasLote', CAST(@tramo_id AS NVARCHAR(100)), 'EXITO', @contexto,
                                (SELECT CASE @paso WHEN 1 THEN 'inicio_real' ELSE 'fin_real' END AS campo, @hora AS hora, @fuente AS fuente
                                 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
                                @det);
                    END
                END
                SET @paso += 1;
            END

            -- Sello (modo demo: no se sella)
            IF @fin_real IS NOT NULL AND @sin_sello = 0
            BEGIN
                DECLARE @pz DECIMAL(14, 2), @m2 DECIMAL(14, 4), @perd DECIMAL(14, 2), @obs DECIMAL(12, 4),
                        @horas DECIMAL(12, 4), @ah DECIMAL(14, 4), @kwh DECIMAL(12, 3);
                SELECT @pz = NULL, @m2 = NULL, @perd = NULL, @obs = NULL, @horas = NULL, @ah = NULL, @kwh = NULL;
                SELECT @pz = r.piezas_prom, @m2 = r.m2_prom, @perd = r.perdida, @obs = r.obstruido_s, @horas = r.horas, @ah = r.ah, @kwh = r.kwh
                FROM dbo.fn_vx_produccion_tramo_resumen_v2(@tramo_id) r;

                DECLARE @sellado DATETIME2(3) = @ahora;
                DECLARE @texto NVARCHAR(MAX) = (
                    SELECT t.tramo_id, l.codigo AS lote, t.numero, t.sistema_id, t.formato_id, t.area_m2,
                           t.inicio_clic, t.inicio_por, t.inicio_nota, t.inicio_real, t.inicio_fuente,
                           t.cierre_tipo, t.cierre_clic, t.cierre_por, t.cierre_nota, t.fin_real, t.fin_fuente,
                           @pz AS piezas_prom, @m2 AS m2_prom, @perd AS perdida, @obs AS obstruido_s,
                           @horas AS horas, @ah AS ah, @kwh AS kwh, @sellado AS sellado_en,
                           (SELECT ca.codigo AS caja_codigo, c.piezas, c.m2, c.perdida, c.obstruido_s, c.horas, c.kwh, c.seg_marcha, c.arranques
                            FROM dbo.fn_vx_corrida_cajas_v2(t.tramo_id) c JOIN v2.Cajas ca ON ca.caja_num = c.caja_num
                            ORDER BY c.posicion
                            FOR JSON PATH, INCLUDE_NULL_VALUES) AS cajas
                    FROM v2.CorridasLote t
                    JOIN v2.ProduccionLotes l ON l.lote_id = t.lote_id
                    WHERE t.tramo_id = @tramo_id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

                UPDATE v2.CorridasLote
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

    -- La vuelta de 5 min tambien sella el vencimiento de los lotes abiertos (idempotente, sin conjuntos de resultados)
    EXEC dbo.sp_vx_lotes_vencer_v2 @instante = @instante;

    SELECT @confirmadas AS confirmadas, @sellados AS sellados, CAST(0 AS BIT) AS ocupado;
END
GO

SET NOEXEC OFF;
GO
