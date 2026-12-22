SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__produccion.cambiar_estado_lote.sql  (F07, esquema v2; version de R__sp_vx_produccion_lote_accion.sql)
-- ESCRITA, SIN APLICAR. Maquina de estados del lote (INICIAR, DETENER, REANUDAR, FINALIZAR, CANCELAR). Mismas reglas, errores (50400/50403/50404/50409), parametros y resultado
-- (lote_id, codigo, estado, tramo_id, tramo_numero, m2_tramo_id). Pestana PRODUCCION con nivel EDITAR (el ADMINISTRADOR siempre; V088). Audita PROD_<accion> con antes/despues y la nota.
-- CAMBIOS: ProduccionLotes/ProduccionTramos -> produccion.Lotes/produccion.CorridasLote (linea y linea_id -> sistema_id; la corrida ya no guarda la copia `linea`).
--   Los m2 (antes INSERT en ProduccionTramoM2, solo una vez) pasan a UPDATE de m2_* de la misma corrida: "ya guardados" = m2_guardado_en NOT NULL (50409). Auditoria a seguridad.Auditoria
--   (entidad ProduccionLotes, id = codigo del lote). Firma igual. REVERSA: DROP PROCEDURE produccion.cambiar_estado_lote;
-- 19/12/2026 (DECISION 121, lote en curso): acciones de uso: INICIAR (▶) y FINALIZAR (■). DETENER/REANUDAR se dejan sin uso; CANCELAR igual.
--   * INICIAR: abre la corrida (inicio_clic = ahora). El INICIO REAL (Lotes.inicio_real y CorridasLote.inicio_real) NO se pone aqui: es el primer paquete con piezas de los nodos de la
--     linea (red.LecturasNodo5Min, cajas con sensor_piezas) con instante > inicio_clic; lo fija produccion.recalcular_fin_tentativo (o este procedimiento al finalizar) y no se vuelve a cambiar.
--   * FINALIZAR (■): exige @m2_primera y @m2_segunda (>= 0). Sin tercera. m2 censados = piezas del lote (instante >= inicio_real y <= cierre) x area del formato;
--     rotura = censados - primera - segunda (si da negativo se deja en 0). Cierra el lote (TERMINADO, fin_real = cierre) y, segun @siguiente_modo, arranca el siguiente en la misma transaccion:
--       'PROGRAMADO' = el siguiente programado de la linea; 'OTRO' = @siguiente_lote_id (C) y, si habia otro programado antes (B), @accion_b = 'CANCELAR' (B queda CANCELADO)
--       o 'APLAZAR' (B.aplazado = 1; C toma el inicio de B y B arranca al terminar C: se reordena con inicio_vigente); 'NUEVO' = crea un lote FUERA_PROGRAMA con @nuevo_producto_id y @nuevo_m2
--       (m2 a producir) y formato @nuevo_formato_id (por omision el del lote que cierra). Sin @siguiente_modo, la linea queda sin lote en curso.
--     Desde el cierre las piezas y kWh son del siguiente (su inicio_clic = cierre; su inicio real = primer paquete con piezas despues del cierre).
--     @producto_en_curso (opcional): texto del producto que aun corre si no hubo cambio de formato; va a la auditoria (despues) y al motivo.
--   * La clave: la reautenticacion la hace el backend antes de llamar; aqui solo rige seguridad.verificar_actor (pestana PRODUCCION, nivel EDITAR) + nota >= 10 caracteres + auditoria (sin mecanismo nuevo).
--   Firma: parametros viejos intactos (@m2_rotura se ignora en FINALIZAR); NUEVOS al final y opcionales: @siguiente_modo, @siguiente_lote_id, @accion_b, @nuevo_producto_id, @nuevo_m2,
--   @nuevo_umbral, @nuevo_formato_id, @producto_en_curso. Resultado: mismas columnas + al final siguiente_lote_id, siguiente_codigo, m2_censado, m2_rotura_calculada.
--   Requiere V093 (columna aplazado).
-- 22/12/2026 (inicio y fin digitados, demo y real): con @instante, INICIAR fija inicio_real = @instante en el lote y la corrida; FINALIZAR fija fin_real = @instante y exige
--   6 horas como minimo desde el inicio real (sin inicio real toma el de la primera corrida). Fuente 'CLIC' (CK_v2_CorridasLote_fuentes no admite 'MANUAL'). Sin @instante: igual que antes.
-- REVERSA: restaurar la version anterior de este archivo y aplicar_funciones_vistas_y_procedimientos.ps1.
-- ============================================================
CREATE OR ALTER PROCEDURE produccion.cambiar_estado_lote
    @actor_id  UNIQUEIDENTIFIER,
    @lote_id   INT,
    @accion    VARCHAR(10),
    @nota      NVARCHAR(500),
    @ip_origen VARCHAR(45) = NULL,
    @m2_primera DECIMAL(12, 2) = NULL,
    @m2_segunda DECIMAL(12, 2) = NULL,
    @m2_rotura  DECIMAL(12, 2) = NULL,
    @m2_tercera DECIMAL(12, 2) = NULL,
    @instante   DATETIME2(3) = NULL,
    @siguiente_modo    VARCHAR(12)   = NULL,
    @siguiente_lote_id INT           = NULL,
    @accion_b          VARCHAR(10)   = NULL,
    @nuevo_producto_id INT           = NULL,
    @nuevo_m2          DECIMAL(12, 2) = NULL,
    @nuevo_umbral      DECIMAL(5, 2) = NULL,
    @nuevo_formato_id  INT           = NULL,
    @producto_en_curso NVARCHAR(200) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @accion = UPPER(LTRIM(RTRIM(@accion)));
    SET @nota   = LTRIM(RTRIM(@nota));
    SET @siguiente_modo = UPPER(LTRIM(RTRIM(@siguiente_modo)));
    SET @accion_b = UPPER(LTRIM(RTRIM(@accion_b)));
    SET @producto_en_curso = NULLIF(LTRIM(RTRIM(@producto_en_curso)), N'');

    DECLARE @accion_audit VARCHAR(80) = 'PROD_' + ISNULL(@accion, 'ACCION');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CAST(@lote_id AS NVARCHAR(100));
    EXEC seguridad.verificar_actor @actor_id, NULL, @accion_audit, 'ProduccionLotes', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT, @pestanas = 'PRODUCCION';

    IF @accion IS NULL OR @accion NOT IN ('INICIAR', 'DETENER', 'REANUDAR', 'FINALIZAR', 'CANCELAR')
        THROW 50400, N'Accion no valida: iniciar, detener, reanudar, finalizar o cancelar.', 1;
    IF @nota IS NULL OR LEN(@nota) < 10
        THROW 50400, N'La nota es obligatoria (minimo 10 caracteres).', 1;
    IF @siguiente_modo IS NOT NULL AND (@accion <> 'FINALIZAR' OR @siguiente_modo NOT IN ('PROGRAMADO', 'OTRO', 'NUEVO'))
        THROW 50400, N'El siguiente lote solo se elige al finalizar: PROGRAMADO, OTRO o NUEVO.', 1;
    IF @siguiente_modo = 'OTRO' AND @siguiente_lote_id IS NULL
        THROW 50400, N'Falta el lote que sigue (otro lote de la linea).', 1;
    IF @accion_b IS NOT NULL AND @accion_b NOT IN ('CANCELAR', 'APLAZAR')
        THROW 50400, N'El lote que se salta se cancela o se aplaza.', 1;
    IF @siguiente_modo = 'NUEVO' AND (@nuevo_producto_id IS NULL OR @nuevo_m2 IS NULL OR @nuevo_m2 <= 0)
        THROW 50400, N'Un lote nuevo necesita producto y m2 a producir (mayor que cero).', 1;
    IF @nuevo_umbral IS NOT NULL AND (@nuevo_umbral < 0 OR @nuevo_umbral > 100)
        THROW 50400, N'El umbral va de 0 a 100 %.', 1;
    IF @m2_tercera > 0
        THROW 50400, N'La calidad tercera no existe: solo primera, segunda y rotura.', 1;

    -- FINALIZAR: primera y segunda obligatorias; la rotura se calcula. Otras acciones con m2 (detener, cancelar): como antes (los tres valores).
    DECLARE @con_m2 BIT = CASE WHEN @m2_primera IS NULL AND @m2_segunda IS NULL AND (@accion = 'FINALIZAR' OR @m2_rotura IS NULL) THEN 0 ELSE 1 END;
    IF @accion = 'FINALIZAR'
    BEGIN
        IF @m2_primera IS NULL OR @m2_segunda IS NULL OR @m2_primera < 0 OR @m2_segunda < 0
            THROW 50400, N'Digita los m2 de primera y de segunda (cero o mas).', 1;
        SET @con_m2 = 1;
    END
    ELSE
    BEGIN
        IF @con_m2 = 1 AND @accion NOT IN ('DETENER', 'CANCELAR')
            THROW 50400, N'Los m2 solo se graban al pausar (detener), cerrar (finalizar) o cancelar el lote.', 1;
        IF @con_m2 = 1 AND (@m2_primera IS NULL OR @m2_segunda IS NULL OR @m2_rotura IS NULL OR @m2_primera < 0 OR @m2_segunda < 0 OR @m2_rotura < 0)
            THROW 50400, N'Digita los tres valores de m2 (cero o mas).', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(12), @sistema_id SMALLINT, @linea_cod VARCHAR(30), @codigo VARCHAR(20),
            @formato_id INT, @inicio_prog DATETIME2(0), @adelantado BIT, @programa_id INT, @inicio_real DATETIME2(3);
    SELECT @estado = l.estado, @sistema_id = l.sistema_id, @codigo = l.codigo, @formato_id = l.formato_id,
           @inicio_prog = COALESCE(l.inicio_vigente, l.inicio_prog), @adelantado = l.adelantado, @programa_id = l.programa_id, @inicio_real = l.inicio_real
    FROM produccion.Lotes l WITH (UPDLOCK, HOLDLOCK)
    WHERE l.lote_id = @lote_id;

    IF @estado IS NULL
        THROW 50404, N'El lote no existe.', 1;
    SELECT @linea_cod = codigo FROM planta.Sistemas WHERE sistema_id = @sistema_id;

    DECLARE @nuevo VARCHAR(12) =
        CASE
            WHEN @accion = 'INICIAR'   AND @estado = 'PROGRAMADO'                              THEN 'EN_PROCESO'
            WHEN @accion = 'DETENER'   AND @estado = 'EN_PROCESO'                              THEN 'DETENIDO'
            WHEN @accion = 'REANUDAR'  AND @estado = 'DETENIDO'                                THEN 'EN_PROCESO'
            WHEN @accion = 'FINALIZAR' AND @estado IN ('EN_PROCESO', 'DETENIDO')               THEN 'TERMINADO'
            WHEN @accion = 'CANCELAR'  AND @estado IN ('PROGRAMADO', 'EN_PROCESO', 'DETENIDO') THEN 'CANCELADO'
        END;
    IF @nuevo IS NULL
    BEGIN
        DECLARE @msg NVARCHAR(200) = CONCAT(N'No se puede ', LOWER(@accion), N' un lote en estado ', REPLACE(@estado, '_', ' '), N'.');
        THROW 50409, @msg, 1;
    END

    -- Un solo lote EN PROCESO por sistema
    IF @nuevo = 'EN_PROCESO'
    BEGIN
        DECLARE @otro VARCHAR(20) = (SELECT TOP (1) codigo FROM produccion.Lotes WITH (UPDLOCK, HOLDLOCK)
                                     WHERE sistema_id = @sistema_id AND estado = 'EN_PROCESO' AND lote_id <> @lote_id);
        IF @otro IS NOT NULL
        BEGIN
            DECLARE @msg2 NVARCHAR(200) = CONCAT(N'Hay un lote EN PROCESO en la linea ', @linea_cod, N' (', @otro, N'): finalizalo antes.');
            THROW 50409, @msg2, 1;
        END
    END

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    DECLARE @tramo_id INT, @tramo_numero SMALLINT;
    DECLARE @antes NVARCHAR(MAX) = (SELECT @estado AS estado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);

    -- Validar el siguiente lote ANTES de tocar nada (FINALIZAR)
    DECLARE @arranca_id INT = NULL, @b_id INT = NULL, @sig_codigo VARCHAR(20) = NULL;
    IF @accion = 'FINALIZAR' AND @siguiente_modo IS NOT NULL
    BEGIN
        -- B = el siguiente programado de la linea (distinto del que se cierra)
        SELECT TOP (1) @b_id = l.lote_id
        FROM produccion.Lotes l WITH (UPDLOCK, HOLDLOCK)
        WHERE l.sistema_id = @sistema_id AND l.estado = 'PROGRAMADO' AND l.lote_id <> @lote_id
        ORDER BY COALESCE(l.inicio_vigente, l.inicio_prog), l.lote_id;

        IF @siguiente_modo = 'PROGRAMADO'
        BEGIN
            IF @b_id IS NULL
                THROW 50409, N'La linea no tiene un lote programado siguiente.', 1;
            SET @arranca_id = @b_id;
        END
        ELSE IF @siguiente_modo = 'OTRO'
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM produccion.Lotes WHERE lote_id = @siguiente_lote_id AND sistema_id = @sistema_id AND estado = 'PROGRAMADO' AND lote_id <> @lote_id)
                THROW 50409, N'El lote elegido no esta programado en esta linea.', 1;
            -- 19/12 (usuario): el lote que se salta se aplaza solo; no hay cancelacion aparte
            IF @b_id IS NOT NULL AND @b_id <> @siguiente_lote_id AND @accion_b IS NULL
                SET @accion_b = 'APLAZAR';
            SET @arranca_id = @siguiente_lote_id;
        END
        ELSE -- NUEVO
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM produccion.Productos WHERE producto_id = @nuevo_producto_id)
                THROW 50404, N'El producto del lote nuevo no existe.', 1;
            IF @nuevo_formato_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM produccion.Formatos WHERE formato_id = @nuevo_formato_id)
                THROW 50404, N'El formato del lote nuevo no existe.', 1;
        END
    END

    -- Cierre de la corrida abierta (Detener, Finalizar, Cancelar)
    DECLARE @censado DECIMAL(12, 2) = NULL, @rotura_calc DECIMAL(12, 2) = NULL, @fin_lote DATETIME2(3) = NULL;
    IF @accion IN ('DETENER', 'FINALIZAR', 'CANCELAR')
    BEGIN
        SELECT @tramo_id = tramo_id, @tramo_numero = numero
        FROM produccion.CorridasLote WITH (UPDLOCK, HOLDLOCK)
        WHERE lote_id = @lote_id AND cierre_clic IS NULL;
    END

    IF @accion = 'FINALIZAR'
    BEGIN
        -- Fin digitado: sin inicio real vale el de la primera corrida; minimo 6 horas entre inicio y fin
        IF @instante IS NOT NULL
        BEGIN
            IF @inicio_real IS NULL
                SELECT TOP (1) @inicio_real = ISNULL(t.inicio_real, t.inicio_clic) FROM produccion.CorridasLote t WHERE t.lote_id = @lote_id ORDER BY t.numero;
            IF @inicio_real IS NULL OR @instante < DATEADD(HOUR, 6, @inicio_real)
                THROW 50400, N'El fin real debe ser al menos 6 horas después del inicio real.', 1;
            UPDATE produccion.Lotes SET inicio_real = @inicio_real WHERE lote_id = @lote_id AND inicio_real IS NULL;
            UPDATE produccion.CorridasLote SET inicio_real = @inicio_real, inicio_fuente = 'CLIC'
            WHERE lote_id = @lote_id AND inicio_real IS NULL;
        END
        -- Inicio real: primer paquete con piezas despues del inicio_clic de la corrida (si aun no se fijo; una vez fijado no cambia)
        IF @inicio_real IS NULL
        BEGIN
            DECLARE @clic DATETIME2(3) = (SELECT MIN(t.inicio_clic) FROM produccion.CorridasLote t WHERE t.lote_id = @lote_id);
            SELECT @inicio_real = MIN(pn.instante)
            FROM red.LecturasNodo5Min pn
            JOIN red.Cajas c ON c.caja_num = pn.caja_num AND c.sistema_id = @sistema_id AND c.sensor_piezas = 1
            WHERE pn.instante > @clic AND pn.instante <= @ahora AND pn.piezas > 0;
            -- 19/12 (usuario): ■ cierra siempre, aunque el lote no registre piezas (inicio_real queda NULL, censado 0)
            IF @inicio_real IS NOT NULL
            BEGIN
                UPDATE produccion.Lotes SET inicio_real = @inicio_real WHERE lote_id = @lote_id AND inicio_real IS NULL;
                UPDATE produccion.CorridasLote SET inicio_real = @inicio_real, inicio_fuente = 'PAQUETE'
                WHERE lote_id = @lote_id AND inicio_real IS NULL;
            END
        END
        SET @censado = CAST(ISNULL((SELECT SUM(CAST(pn.piezas AS BIGINT))
                                    FROM red.LecturasNodo5Min pn
                                    JOIN red.Cajas c ON c.caja_num = pn.caja_num AND c.sistema_id = @sistema_id AND c.sensor_piezas = 1
                                    WHERE pn.instante >= @inicio_real AND pn.instante <= @ahora AND pn.piezas > 0), 0)
                            * ISNULL((SELECT f.area_m2 FROM produccion.Formatos f WHERE f.formato_id = @formato_id), 0) AS DECIMAL(12, 2));
        SET @rotura_calc = CASE WHEN @censado - @m2_primera - @m2_segunda > 0 THEN @censado - @m2_primera - @m2_segunda ELSE 0 END;
        SET @m2_rotura = @rotura_calc;
        SET @m2_tercera = 0;
        SET @fin_lote = CASE WHEN @inicio_real IS NULL OR @ahora > @inicio_real THEN @ahora ELSE DATEADD(SECOND, 1, @inicio_real) END;
    END

    IF @tramo_id IS NOT NULL AND @accion IN ('DETENER', 'FINALIZAR', 'CANCELAR')
        UPDATE produccion.CorridasLote
        SET cierre_tipo = CASE @accion WHEN 'DETENER' THEN 'DETENER' WHEN 'FINALIZAR' THEN 'FINALIZAR' ELSE 'CANCELAR' END,
            cierre_clic = @ahora, cierre_por = @actor_id, cierre_nota = @nota,
            fin_real = CASE WHEN @accion = 'FINALIZAR' AND inicio_real IS NOT NULL THEN @fin_lote ELSE fin_real END,  -- sin paquete con piezas la corrida no tiene inicio real (CK_v2_CorridasLote_fin)
            fin_fuente = CASE WHEN @accion = 'FINALIZAR' THEN 'CLIC' ELSE fin_fuente END
        WHERE tramo_id = @tramo_id;

    -- m2 de la corrida que se cierra (o de la ultima al finalizar o cancelar un lote detenido)
    DECLARE @m2_tramo INT = NULL;
    IF @con_m2 = 1
    BEGIN
        SET @m2_tramo = ISNULL(@tramo_id, (SELECT TOP (1) tramo_id FROM produccion.CorridasLote WHERE lote_id = @lote_id ORDER BY numero DESC));
        IF @m2_tramo IS NULL
            THROW 50409, N'El lote no tiene tramos donde guardar los m2.', 1;
        IF EXISTS (SELECT 1 FROM produccion.CorridasLote WITH (UPDLOCK, HOLDLOCK) WHERE tramo_id = @m2_tramo AND m2_guardado_en IS NOT NULL)
            THROW 50409, N'Los m2 de este tramo ya se guardaron: solo el administrador los corrige.', 1;
        UPDATE produccion.CorridasLote
        SET m2_primera = @m2_primera, m2_segunda = @m2_segunda, m2_rotura = @m2_rotura, m2_tercera = @m2_tercera,
            m2_nota = @nota, m2_guardado_por = @actor_id, m2_guardado_en = @ahora
        WHERE tramo_id = @m2_tramo;
    END

    -- Abrir una corrida (Iniciar, Reanudar) del propio lote
    IF @accion IN ('INICIAR', 'REANUDAR')
    BEGIN
        SET @arranca_id = @lote_id;
        -- Adelantado: otro lote programado antes en el mismo sistema sigue sin iniciar
        IF @accion = 'INICIAR' AND EXISTS (SELECT 1 FROM produccion.Lotes
                                           WHERE sistema_id = @sistema_id AND estado = 'PROGRAMADO' AND lote_id <> @lote_id
                                             AND COALESCE(inicio_vigente, inicio_prog) < @inicio_prog)
            SET @adelantado = 1;
    END

    UPDATE produccion.Lotes
    SET estado = @nuevo,
        adelantado = @adelantado,
        aplazado = CASE WHEN @nuevo = 'EN_PROCESO' THEN 0 ELSE aplazado END,
        inicio_real = CASE WHEN @accion = 'INICIAR' AND @instante IS NOT NULL THEN @instante ELSE inicio_real END,  -- inicio digitado
        fin_real = CASE WHEN @accion = 'FINALIZAR' AND @inicio_real IS NOT NULL THEN @fin_lote ELSE fin_real END,  -- sin piezas no hay inicio ni fin real (CK_v2_ProduccionLotes_real); el siguiente arranca igual en @fin_lote
        cancelado_por  = CASE WHEN @nuevo = 'CANCELADO' THEN @actor_id ELSE cancelado_por END,
        cancelado_en   = CASE WHEN @nuevo = 'CANCELADO' THEN @ahora    ELSE cancelado_en END,
        cancelado_nota = CASE WHEN @nuevo = 'CANCELADO' THEN @nota     ELSE cancelado_nota END
    WHERE lote_id = @lote_id;

    -- Siguiente lote al finalizar
    IF @accion = 'FINALIZAR' AND @siguiente_modo IS NOT NULL
    BEGIN
        IF @siguiente_modo = 'OTRO' AND @b_id IS NOT NULL AND @b_id <> @siguiente_lote_id
        BEGIN
            IF @accion_b = 'CANCELAR'
                UPDATE produccion.Lotes
                SET estado = 'CANCELADO', cancelado_por = @actor_id, cancelado_en = @ahora,
                    cancelado_nota = LEFT(CONCAT(N'Cerrado sin ejecutar al cerrar ', @codigo, N': ', @nota), 1000)
                WHERE lote_id = @b_id;
            ELSE IF @accion_b = 'APLAZAR'
            BEGIN
                -- C toma el inicio de B y B queda justo despues de C (orden por inicio_vigente; la cadena horaria recalcula los tiempos reales)
                DECLARE @ini_b DATETIME2(0) = (SELECT COALESCE(inicio_vigente, inicio_prog) FROM produccion.Lotes WHERE lote_id = @b_id);
                UPDATE produccion.Lotes SET aplazado = 1, fin_vigente = NULL, inicio_vigente = DATEADD(SECOND, 1, @ini_b) WHERE lote_id = @b_id;
                UPDATE produccion.Lotes SET fin_vigente = NULL, inicio_vigente = @ini_b WHERE lote_id = @siguiente_lote_id;
            END
        END

        IF @siguiente_modo = 'NUEVO'
        BEGIN
            DECLARE @fmt_n INT = ISNULL(@nuevo_formato_id, @formato_id);
            DECLARE @umbral_n DECIMAL(5, 2) = @nuevo_umbral;
            IF @umbral_n IS NULL
                SELECT @umbral_n = TRY_CAST(REPLACE(REPLACE(dc.definition, N'(', N''), N')', N'') AS DECIMAL(5, 2))
                FROM sys.default_constraints dc WHERE dc.name = 'DF_v2_ProduccionLotes_umbral';
            SET @umbral_n = ISNULL(@umbral_n, 10);
            DECLARE @num_n INT = NEXT VALUE FOR produccion.ConsecutivoLote;
            DECLARE @ini_n DATETIME2(0) = CAST(@ahora AS DATETIME2(0));
            DECLARE @mes_col DATETIME2(0) = DATEADD(HOUR, -5, @ini_n);
            DECLARE @pref VARCHAR(20) = 'L' + CAST((SELECT numero FROM planta.Sistemas WHERE sistema_id = @sistema_id) AS VARCHAR(3)) + '-'
                                        + RIGHT(CAST(YEAR(@mes_col) AS VARCHAR(4)), 2) + RIGHT('0' + CAST(MONTH(@mes_col) AS VARCHAR(2)), 2) + '-';
            DECLARE @seq_n INT = ISNULL((SELECT MAX(TRY_CAST(SUBSTRING(l.codigo, LEN(@pref) + 1, 10) AS INT)) FROM produccion.Lotes l
                                         WHERE l.sistema_id = @sistema_id AND l.codigo LIKE @pref + '%'), 0) + 1;
            DECLARE @cod_n VARCHAR(20) = @pref + CASE WHEN @seq_n < 10 THEN '0' ELSE '' END + CAST(@seq_n AS VARCHAR(6));
            DECLARE @esp_n DECIMAL(14, 2) = CAST(@nuevo_m2 * (1 + @umbral_n / 100.0) AS DECIMAL(14, 2));
            DECLARE @dur_n DECIMAL(8, 2) = produccion.duracion_estimada_horas(@sistema_id, @fmt_n, @esp_n, @ini_n, NULL, NULL);
            INSERT INTO produccion.Lotes (numero, codigo, producto_id, formato_id, sistema_id, programa_id, origen_lote, inicio_prog, fin_prog, m2_programados,
                                          m2_necesidad, m2_stock, umbral_pct, duracion_estimada_h, estado, creado_por, creado_en)
            VALUES (@num_n, @cod_n, @nuevo_producto_id, @fmt_n, @sistema_id, @programa_id, 'FUERA_PROGRAMA', @ini_n,
                    DATEADD(MINUTE, CASE WHEN ISNULL(@dur_n, 1) * 60 < 1 THEN 1 ELSE CAST(ISNULL(@dur_n, 1) * 60 AS INT) END, @ini_n),
                    @nuevo_m2, @nuevo_m2, 0, @umbral_n, @dur_n, 'PROGRAMADO', @actor_id, @ahora);
            SET @arranca_id = SCOPE_IDENTITY();
        END

        -- Arranque del siguiente: corrida abierta en el instante del cierre (su inicio real sera el primer paquete con piezas despues de este instante)
        DECLARE @n_t SMALLINT = ISNULL((SELECT MAX(numero) FROM produccion.CorridasLote WITH (UPDLOCK, HOLDLOCK) WHERE lote_id = @arranca_id), 0) + 1;
        -- 22/12: con fin digitado (@instante) el siguiente toma como inicio real ese mismo fin (lote y corrida, fuente CLIC)
        DECLARE @ini_sig DATETIME2(3) = CASE WHEN @instante IS NOT NULL THEN ISNULL(@fin_lote, @ahora) END;
        INSERT INTO produccion.CorridasLote (lote_id, numero, sistema_id, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente)
        SELECT l.lote_id, @n_t, l.sistema_id, l.formato_id, f.area_m2, @ahora, @actor_id, @nota, @ini_sig, CASE WHEN @ini_sig IS NOT NULL THEN 'CLIC' END
        FROM produccion.Lotes l JOIN produccion.Formatos f ON f.formato_id = l.formato_id WHERE l.lote_id = @arranca_id;
        IF @ini_sig IS NOT NULL UPDATE produccion.Lotes SET inicio_real = @ini_sig WHERE lote_id = @arranca_id;
        -- 19/12: el siguiente arranca donde termino el cerrado (sin hueco): inicio_vigente = fin real del cierre
        UPDATE produccion.Lotes SET estado = 'EN_PROCESO', aplazado = 0, inicio_vigente = CAST(ISNULL(@fin_lote, @ahora) AS DATETIME2(0)), fin_vigente = NULL WHERE lote_id = @arranca_id;
        SELECT @sig_codigo = codigo FROM produccion.Lotes WHERE lote_id = @arranca_id;
    END
    ELSE IF @accion IN ('INICIAR', 'REANUDAR')
    BEGIN
        SET @tramo_numero = ISNULL((SELECT MAX(numero) FROM produccion.CorridasLote WITH (UPDLOCK, HOLDLOCK) WHERE lote_id = @lote_id), 0) + 1;
        INSERT INTO produccion.CorridasLote (lote_id, numero, sistema_id, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota, inicio_real, inicio_fuente)
        SELECT @lote_id, @tramo_numero, @sistema_id, f.formato_id, f.area_m2, @ahora, @actor_id, @nota,
               CASE WHEN @accion = 'INICIAR' THEN @instante END, CASE WHEN @accion = 'INICIAR' AND @instante IS NOT NULL THEN 'CLIC' END
        FROM produccion.Formatos f WHERE f.formato_id = @formato_id;
        SET @tramo_id = SCOPE_IDENTITY();
    END

    DECLARE @despues NVARCHAR(MAX) = (SELECT @nuevo AS estado, @tramo_numero AS tramo,
                                              CASE WHEN @accion = 'INICIAR' THEN @instante WHEN @accion = 'FINALIZAR' THEN @inicio_real END AS inicio_real,
                                              @fin_lote AS fin_real,
                                              CASE WHEN @con_m2 = 1 THEN @m2_primera END AS m2_primera,
                                              CASE WHEN @con_m2 = 1 THEN @m2_segunda END AS m2_segunda,
                                              CASE WHEN @con_m2 = 1 THEN @m2_rotura END AS m2_rotura,
                                              CASE WHEN @con_m2 = 1 THEN @m2_tercera END AS m2_tercera,
                                              @censado AS m2_censado, @siguiente_modo AS siguiente_modo, @sig_codigo AS siguiente_lote,
                                              @accion_b AS accion_b, @producto_en_curso AS producto_en_curso
                                       FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(@codigo, N': ', @nota,
                                               CASE WHEN @producto_en_curso IS NOT NULL THEN CONCAT(N' | sigue produciendo: ', @producto_en_curso) END), 300);
    EXEC seguridad.auditar @actor_id, @username, @contexto, @accion_audit, 'ProduccionLotes', @codigo, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    -- Fin tentativo y cadena de la linea con el nuevo estado (el backend ademas lo llama cada hora)
    IF @accion IN ('INICIAR', 'FINALIZAR', 'CANCELAR')
    BEGIN TRY
        EXEC produccion.recalcular_fin_tentativo @sistema_id = @sistema_id, @ahora = @ahora;
    END TRY
    BEGIN CATCH
        -- el cambio de estado ya esta confirmado; la cadena se recalcula en la proxima corrida horaria
    END CATCH;

    SELECT @lote_id AS lote_id, @codigo AS codigo, @nuevo AS estado, @tramo_id AS tramo_id, @tramo_numero AS tramo_numero,
           @m2_tramo AS m2_tramo_id, CASE WHEN @accion = 'FINALIZAR' THEN @arranca_id END AS siguiente_lote_id, @sig_codigo AS siguiente_codigo,
           @censado AS m2_censado, @rotura_calc AS m2_rotura_calculada;
END
GO

GO
