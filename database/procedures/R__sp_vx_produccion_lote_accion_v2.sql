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
-- R__sp_vx_produccion_lote_accion_v2.sql  (F07, esquema v2; version de R__sp_vx_produccion_lote_accion.sql)
-- ESCRITA, SIN APLICAR. Maquina de estados del lote (INICIAR, DETENER, REANUDAR, FINALIZAR, CANCELAR). Mismas reglas, errores (50400/50403/50404/50409), parametros y resultado
-- (lote_id, codigo, estado, tramo_id, tramo_numero, m2_tramo_id). Pestana PRODUCCION con nivel EDITAR (el ADMINISTRADOR siempre; V088). Audita PROD_<accion> con antes/despues y la nota.
-- CAMBIOS: ProduccionLotes/ProduccionTramos -> v2.ProduccionLotes/v2.CorridasLote (linea y linea_id -> sistema_id; la corrida ya no guarda la copia `linea`).
--   Los m2 (antes INSERT en ProduccionTramoM2, solo una vez) pasan a UPDATE de m2_* de la misma corrida: "ya guardados" = m2_guardado_en NOT NULL (50409). Auditoria a v2.Auditoria
--   (entidad ProduccionLotes, id = codigo del lote). Firma igual. REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_lote_accion_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_lote_accion_v2
    @actor_id  UNIQUEIDENTIFIER,
    @lote_id   INT,
    @accion    VARCHAR(10),
    @nota      NVARCHAR(500),
    @ip_origen VARCHAR(45) = NULL,
    @m2_primera DECIMAL(12, 2) = NULL,
    @m2_segunda DECIMAL(12, 2) = NULL,
    @m2_rotura  DECIMAL(12, 2) = NULL,
    @m2_tercera DECIMAL(12, 2) = NULL,
    @instante   DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @accion = UPPER(LTRIM(RTRIM(@accion)));
    SET @nota   = LTRIM(RTRIM(@nota));

    DECLARE @accion_audit VARCHAR(80) = 'PROD_' + ISNULL(@accion, 'ACCION');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CAST(@lote_id AS NVARCHAR(100));
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, NULL, @accion_audit, 'ProduccionLotes', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT, @pestanas = 'PRODUCCION';

    IF @accion IS NULL OR @accion NOT IN ('INICIAR', 'DETENER', 'REANUDAR', 'FINALIZAR', 'CANCELAR')
        THROW 50400, N'Accion no valida: iniciar, detener, reanudar, finalizar o cancelar.', 1;
    IF @nota IS NULL OR LEN(@nota) < 10
        THROW 50400, N'La nota es obligatoria (minimo 10 caracteres).', 1;

    DECLARE @con_m2 BIT = CASE WHEN @m2_primera IS NULL AND @m2_segunda IS NULL AND @m2_rotura IS NULL AND @m2_tercera IS NULL THEN 0 ELSE 1 END;
    IF @con_m2 = 1 AND @accion NOT IN ('DETENER', 'FINALIZAR', 'CANCELAR')
        THROW 50400, N'Los m2 solo se graban al pausar (detener), cerrar (finalizar) o cancelar el lote.', 1;
    IF @m2_tercera > 0
        THROW 50400, N'La calidad tercera no existe: solo primera, segunda y rotura.', 1;
    IF @con_m2 = 1 AND (@m2_primera IS NULL OR @m2_segunda IS NULL OR @m2_rotura IS NULL
                        OR @m2_primera < 0 OR @m2_segunda < 0 OR @m2_rotura < 0 OR @m2_tercera < 0)
        THROW 50400, N'Digita los tres valores de m2 (cero o mas).', 1;

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(12), @sistema_id SMALLINT, @linea_cod VARCHAR(30), @codigo VARCHAR(20),
            @formato_id INT, @inicio_prog DATETIME2(0), @adelantado BIT;
    SELECT @estado = l.estado, @sistema_id = l.sistema_id, @codigo = l.codigo, @formato_id = l.formato_id,
           @inicio_prog = l.inicio_prog, @adelantado = l.adelantado
    FROM v2.ProduccionLotes l WITH (UPDLOCK, HOLDLOCK)
    WHERE l.lote_id = @lote_id;

    IF @estado IS NULL
        THROW 50404, N'El lote no existe.', 1;
    SELECT @linea_cod = codigo FROM v2.Sistemas WHERE sistema_id = @sistema_id;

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
        DECLARE @otro VARCHAR(20) = (SELECT TOP (1) codigo FROM v2.ProduccionLotes WITH (UPDLOCK, HOLDLOCK)
                                     WHERE sistema_id = @sistema_id AND estado = 'EN_PROCESO' AND lote_id <> @lote_id);
        IF @otro IS NOT NULL
        BEGIN
            DECLARE @msg2 NVARCHAR(200) = CONCAT(N'Hay un lote EN PROCESO en la linea ', @linea_cod, N' (', @otro, N'): detenlo o finalizalo antes.');
            THROW 50409, @msg2, 1;
        END
    END

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    DECLARE @tramo_id INT, @tramo_numero SMALLINT;
    DECLARE @antes NVARCHAR(MAX) = (SELECT @estado AS estado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);

    -- Cerrar la corrida abierta (Detener, Finalizar, Cancelar)
    IF @accion IN ('DETENER', 'FINALIZAR', 'CANCELAR')
    BEGIN
        SELECT @tramo_id = tramo_id, @tramo_numero = numero
        FROM v2.CorridasLote WITH (UPDLOCK, HOLDLOCK)
        WHERE lote_id = @lote_id AND cierre_clic IS NULL;

        IF @tramo_id IS NOT NULL
            UPDATE v2.CorridasLote
            SET cierre_tipo = CASE @accion WHEN 'DETENER' THEN 'DETENER' WHEN 'FINALIZAR' THEN 'FINALIZAR' ELSE 'CANCELAR' END,
                cierre_clic = @ahora, cierre_por = @actor_id, cierre_nota = @nota
            WHERE tramo_id = @tramo_id;
    END

    -- m2 de la corrida que se cierra (o de la ultima al finalizar o cancelar un lote detenido)
    DECLARE @m2_tramo INT = NULL;
    IF @con_m2 = 1
    BEGIN
        SET @m2_tramo = ISNULL(@tramo_id, (SELECT TOP (1) tramo_id FROM v2.CorridasLote WHERE lote_id = @lote_id ORDER BY numero DESC));
        IF @m2_tramo IS NULL
            THROW 50409, N'El lote no tiene tramos donde guardar los m2.', 1;
        IF EXISTS (SELECT 1 FROM v2.CorridasLote WITH (UPDLOCK, HOLDLOCK) WHERE tramo_id = @m2_tramo AND m2_guardado_en IS NOT NULL)
            THROW 50409, N'Los m2 de este tramo ya se guardaron: solo el administrador los corrige.', 1;
        UPDATE v2.CorridasLote
        SET m2_primera = @m2_primera, m2_segunda = @m2_segunda, m2_rotura = @m2_rotura, m2_tercera = @m2_tercera,
            m2_nota = @nota, m2_guardado_por = @actor_id, m2_guardado_en = @ahora
        WHERE tramo_id = @m2_tramo;
    END

    -- Abrir una corrida (Iniciar, Reanudar)
    IF @accion IN ('INICIAR', 'REANUDAR')
    BEGIN
        SET @tramo_numero = ISNULL((SELECT MAX(numero) FROM v2.CorridasLote WITH (UPDLOCK, HOLDLOCK) WHERE lote_id = @lote_id), 0) + 1;
        INSERT INTO v2.CorridasLote (lote_id, numero, sistema_id, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota)
        SELECT @lote_id, @tramo_numero, @sistema_id, f.formato_id, f.area_m2, @ahora, @actor_id, @nota
        FROM v2.ProduccionFormatos f WHERE f.formato_id = @formato_id;
        SET @tramo_id = SCOPE_IDENTITY();

        -- Adelantado: otro lote programado antes en el mismo sistema sigue sin iniciar
        IF @accion = 'INICIAR' AND EXISTS (SELECT 1 FROM v2.ProduccionLotes
                                           WHERE sistema_id = @sistema_id AND estado = 'PROGRAMADO' AND lote_id <> @lote_id
                                             AND inicio_prog < @inicio_prog)
            SET @adelantado = 1;
    END

    UPDATE v2.ProduccionLotes
    SET estado = @nuevo,
        adelantado = @adelantado,
        cancelado_por  = CASE WHEN @nuevo = 'CANCELADO' THEN @actor_id ELSE cancelado_por END,
        cancelado_en   = CASE WHEN @nuevo = 'CANCELADO' THEN @ahora    ELSE cancelado_en END,
        cancelado_nota = CASE WHEN @nuevo = 'CANCELADO' THEN @nota     ELSE cancelado_nota END
    WHERE lote_id = @lote_id;

    DECLARE @despues NVARCHAR(MAX) = (SELECT @nuevo AS estado, @tramo_numero AS tramo,
                                              CASE WHEN @con_m2 = 1 THEN @m2_primera END AS m2_primera,
                                              CASE WHEN @con_m2 = 1 THEN @m2_segunda END AS m2_segunda,
                                              CASE WHEN @con_m2 = 1 THEN @m2_rotura END AS m2_rotura,
                                              CASE WHEN @con_m2 = 1 THEN @m2_tercera END AS m2_tercera
                                       FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(@codigo, N': ', @nota), 300);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, @accion_audit, 'ProduccionLotes', @codigo, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @lote_id AS lote_id, @codigo AS codigo, @nuevo AS estado, @tramo_id AS tramo_id, @tramo_numero AS tramo_numero,
           @m2_tramo AS m2_tramo_id;
END
GO

SET NOEXEC OFF;
GO
