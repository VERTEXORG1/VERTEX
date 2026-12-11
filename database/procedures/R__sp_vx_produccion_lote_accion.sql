SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_produccion_lote_accion.sql
-- Maquina de estados del lote de produccion (V015):
--   INICIAR    PROGRAMADO -> EN_PROCESO, abre el tramo 1
--   DETENER    EN_PROCESO -> DETENIDO, cierra el tramo abierto
--   REANUDAR   DETENIDO -> EN_PROCESO, abre un tramo nuevo
--   FINALIZAR  EN_PROCESO | DETENIDO -> TERMINADO (cierra el tramo si esta abierto)
--   CANCELAR   PROGRAMADO | EN_PROCESO | DETENIDO -> CANCELADO (cierra el tramo si esta abierto)
-- Un solo lote EN_PROCESO por linea (50409). Orden libre: un lote programado se
-- puede iniciar antes que otro programado antes; queda marcado "adelantado".
-- Nota obligatoria de 10 a 500 caracteres. La clave la pide el backend (reauthenticate).
-- El tramo nace con la hora del clic; la hora real la pone sp_vx_produccion_horas_confirmar.
-- Solo ADMINISTRADOR o DIRECTOR_PRODUCCION (50403). Lote inexistente: 50404.
-- m2 opcionales (02/12/2026): con DETENER, FINALIZAR o CANCELAR se pueden enviar los m2 de
-- primera, segunda y rotura; se graban en el tramo que se cierra (o, al finalizar o cancelar
-- un lote DETENIDO, en su ultimo tramo si aun no los tiene) en la misma transaccion: todo o nada.
-- Un lote PROGRAMADO no tiene tramos: cancelarlo con m2 da 50409.
-- Los tres o ninguno, cada uno >= 0 (50400); si el tramo ya los tiene, 50409.
-- Audita PROD_<accion> con antes/despues (incluye los m2) y la nota.
-- Devuelve: lote_id, codigo, estado, tramo_id, tramo_numero, m2_tramo_id.
-- [S2] (V026) Parametros opcionales al final (no cambian el contrato anterior): @m2_tercera (calidad TERCERA del tramo,
--      puede ir NULL aunque lleguen los otros tres) y @instante (default ahora: hora del clic, para que el minado use el
--      mismo procedimiento con horas pasadas). «Un solo lote EN_PROCESO por linea» y «adelantado» se comparan por
--      linea_id (sin «1..6»); el tramo conserva la copia TINYINT `linea` del lote.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_lote_accion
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
    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CAST(@lote_id AS NVARCHAR(100));
    EXEC dbo.sp_vx_actor_produccion_verificar @actor_id, @accion_audit, 'ProduccionLotes', @id_texto, @ip_origen,
                                              @username OUTPUT, @contexto OUTPUT;

    IF @accion IS NULL OR @accion NOT IN ('INICIAR', 'DETENER', 'REANUDAR', 'FINALIZAR', 'CANCELAR')
        THROW 50400, N'Accion no valida: iniciar, detener, reanudar, finalizar o cancelar.', 1;
    IF @nota IS NULL OR LEN(@nota) < 10
        THROW 50400, N'La nota es obligatoria (minimo 10 caracteres).', 1;

    DECLARE @con_m2 BIT = CASE WHEN @m2_primera IS NULL AND @m2_segunda IS NULL AND @m2_rotura IS NULL AND @m2_tercera IS NULL THEN 0 ELSE 1 END;
    IF @con_m2 = 1 AND @accion NOT IN ('DETENER', 'FINALIZAR', 'CANCELAR')
        THROW 50400, N'Los m2 solo se graban al pausar (detener), cerrar (finalizar) o cancelar el lote.', 1;
    IF @m2_tercera > 0
        THROW 50400, N'La calidad tercera no existe: solo primera, segunda y rotura.', 1;   -- [V044]
    IF @con_m2 = 1 AND (@m2_primera IS NULL OR @m2_segunda IS NULL OR @m2_rotura IS NULL
                        OR @m2_primera < 0 OR @m2_segunda < 0 OR @m2_rotura < 0 OR @m2_tercera < 0)
        THROW 50400, N'Digita los tres valores de m2 (cero o mas).', 1;

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(12), @linea TINYINT, @linea_id UNIQUEIDENTIFIER, @linea_cod VARCHAR(30), @codigo VARCHAR(20),
            @formato_id INT, @inicio_prog DATETIME2(0), @adelantado BIT;
    SELECT @estado = l.estado, @linea = l.linea, @linea_id = l.linea_id, @codigo = l.codigo, @formato_id = l.formato_id,
           @inicio_prog = l.inicio_prog, @adelantado = l.adelantado
    FROM dbo.ProduccionLotes l WITH (UPDLOCK, HOLDLOCK)
    WHERE l.lote_id = @lote_id;

    IF @estado IS NULL
        THROW 50404, N'El lote no existe.', 1;
    SELECT @linea_cod = codigo FROM dbo.Lineas WHERE linea_id = @linea_id;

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

    -- Un solo lote EN PROCESO por linea
    IF @nuevo = 'EN_PROCESO'
    BEGIN
        DECLARE @otro VARCHAR(13) = (SELECT TOP (1) codigo FROM dbo.ProduccionLotes WITH (UPDLOCK, HOLDLOCK)
                                     WHERE linea_id = @linea_id AND estado = 'EN_PROCESO' AND lote_id <> @lote_id);
        IF @otro IS NOT NULL
        BEGIN
            DECLARE @msg2 NVARCHAR(200) = CONCAT(N'Hay un lote EN PROCESO en la linea ', @linea_cod, N' (', @otro, N'): detenlo o finalizalo antes.');
            THROW 50409, @msg2, 1;
        END
    END

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    DECLARE @tramo_id INT, @tramo_numero SMALLINT;
    DECLARE @antes NVARCHAR(MAX) = (SELECT @estado AS estado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);

    -- Cerrar el tramo abierto (Detener, Finalizar, Cancelar)
    IF @accion IN ('DETENER', 'FINALIZAR', 'CANCELAR')
    BEGIN
        SELECT @tramo_id = tramo_id, @tramo_numero = numero
        FROM dbo.ProduccionTramos WITH (UPDLOCK, HOLDLOCK)
        WHERE lote_id = @lote_id AND cierre_clic IS NULL;

        IF @tramo_id IS NOT NULL
            UPDATE dbo.ProduccionTramos
            SET cierre_tipo = CASE @accion WHEN 'DETENER' THEN 'DETENER' WHEN 'FINALIZAR' THEN 'FINALIZAR' ELSE 'CANCELAR' END,
                cierre_clic = @ahora, cierre_por = @actor_id, cierre_nota = @nota
            WHERE tramo_id = @tramo_id;
    END

    -- m2 del tramo que se cierra (o del ultimo tramo al finalizar o cancelar un lote detenido)
    DECLARE @m2_tramo INT = NULL;
    IF @con_m2 = 1
    BEGIN
        SET @m2_tramo = ISNULL(@tramo_id, (SELECT TOP (1) tramo_id FROM dbo.ProduccionTramos WHERE lote_id = @lote_id ORDER BY numero DESC));
        IF @m2_tramo IS NULL
            THROW 50409, N'El lote no tiene tramos donde guardar los m2.', 1;
        IF EXISTS (SELECT 1 FROM dbo.ProduccionTramoM2 WITH (UPDLOCK, HOLDLOCK) WHERE tramo_id = @m2_tramo)
            THROW 50409, N'Los m2 de este tramo ya se guardaron: solo el administrador los corrige.', 1;
        INSERT INTO dbo.ProduccionTramoM2 (tramo_id, m2_primera, m2_segunda, m2_rotura, m2_tercera, nota, guardado_por, guardado_en)
        VALUES (@m2_tramo, @m2_primera, @m2_segunda, @m2_rotura, @m2_tercera, @nota, @actor_id, @ahora);
    END

    -- Abrir un tramo (Iniciar, Reanudar)
    IF @accion IN ('INICIAR', 'REANUDAR')
    BEGIN
        SET @tramo_numero = ISNULL((SELECT MAX(numero) FROM dbo.ProduccionTramos WITH (UPDLOCK, HOLDLOCK) WHERE lote_id = @lote_id), 0) + 1;
        INSERT INTO dbo.ProduccionTramos (lote_id, numero, linea, formato_id, area_m2, inicio_clic, inicio_por, inicio_nota)
        SELECT @lote_id, @tramo_numero, @linea, f.formato_id, f.area_m2, @ahora, @actor_id, @nota
        FROM dbo.ProduccionFormatos f WHERE f.formato_id = @formato_id;
        SET @tramo_id = SCOPE_IDENTITY();

        -- Adelantado: otro lote programado antes en la misma linea sigue sin iniciar
        IF @accion = 'INICIAR' AND EXISTS (SELECT 1 FROM dbo.ProduccionLotes
                                           WHERE linea_id = @linea_id AND estado = 'PROGRAMADO' AND lote_id <> @lote_id
                                             AND inicio_prog < @inicio_prog)
            SET @adelantado = 1;
    END

    UPDATE dbo.ProduccionLotes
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
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, @accion_audit, 'ProduccionLotes', @codigo,
                                  @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @lote_id AS lote_id, @codigo AS codigo, @nuevo AS estado, @tramo_id AS tramo_id, @tramo_numero AS tramo_numero,
           @m2_tramo AS m2_tramo_id;
END
GO
