SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__bandeja.clasificar_paro.sql  (F07, esquema v2; version de R__sp_vx_paro_clasificar.sql)
-- ESCRITA, SIN APLICAR. Misma logica: el usuario confirma o descarta un paro (Bandeja). @accion CONFIRMAR | DESCARTAR; errores 50400/50403/50404/50409.
-- Cambios v2: dbo.Paros -> bandeja.Paros; CambiosEstado enlazado por paro_id o cambio_num (antes cambio_id guid); la causa que descarta la sedimentacion
--   apaga planta.Equipos.revisar_antes_uso/revisar_desde (planta.Equipos ya no tiene revisar_cambio_id: se localiza por equipo_num + advertencia POSIBLE_SEDIMENTACION
--   del catalogo ADVERTENCIA); la interrupcion enlazada (Paros.interrupcion_id) es ahora una fila de red.EventosRed (evento_red_id).
--   Actor y auditoria: seguridad.verificar_actor / seguridad.auditar (seguridad.Usuarios, seguridad.Auditoria). Permiso: pestana BANDEJA con nivel EDITAR
--   (el ADMINISTRADOR siempre; V088, antes lista fija de roles).
-- FIRMA: igual que la vieja (@actor_id sigue siendo guid de usuario; @paro_id bigint). Devuelve las mismas columnas.
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE bandeja.clasificar_paro;
-- ============================================================
CREATE OR ALTER PROCEDURE bandeja.clasificar_paro
    @actor_id          UNIQUEIDENTIFIER,
    @paro_id           BIGINT,
    @accion            VARCHAR(10),
    @causa_id          SMALLINT = NULL,
    @nota              NVARCHAR(500) = NULL,
    @desenlace_defecto CHAR(1) = NULL,
    @ip_origen         VARCHAR(45) = NULL,
    @instante          DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @accion = UPPER(LTRIM(RTRIM(@accion)));
    SET @nota = NULLIF(LTRIM(RTRIM(@nota)), N'');
    DECLARE @id_texto NVARCHAR(100) = CAST(@paro_id AS NVARCHAR(100)), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, NULL,
                                      'PARO_CLASIFICAR', 'Paros', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT, @pestanas = 'BANDEJA';

    IF @accion IS NULL OR @accion NOT IN ('CONFIRMAR', 'DESCARTAR')
        THROW 50400, N'Accion no valida: confirmar o descartar.', 1;
    IF @accion = 'DESCARTAR' AND (@nota IS NULL OR LEN(@nota) < 10)
        THROW 50400, N'Para descartar un paro escribe el motivo (minimo 10 caracteres).', 1;
    IF @accion = 'CONFIRMAR' AND @causa_id IS NULL
        THROW 50400, N'Elige la causa del paro.', 1;
    IF @desenlace_defecto IS NOT NULL AND @desenlace_defecto NOT IN ('A', 'B', 'C')
        THROW 50400, N'El desenlace es A, B o C.', 1;

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(10), @sug SMALLINT, @cambio INT, @interr BIGINT, @causa_prev SMALLINT, @antes NVARCHAR(MAX);
    SELECT @estado = p.estado, @sug = p.causa_sugerida_id, @cambio = p.cambio_num, @interr = p.interrupcion_id, @causa_prev = p.causa_id
    FROM bandeja.Paros p WITH (UPDLOCK, HOLDLOCK) WHERE p.paro_id = @paro_id;
    IF @estado IS NULL
        THROW 50404, N'El paro no existe.', 1;
    IF @estado = 'DESCARTADO'
        THROW 50409, N'El paro ya fue descartado.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    DECLARE @cod_causa VARCHAR(30), @marca_apagada BIT = 0;

    IF @accion = 'DESCARTAR'
    BEGIN
        IF @estado <> 'PROPUESTO'
            THROW 50409, N'Solo se descarta un paro propuesto.', 1;
        UPDATE bandeja.Paros SET estado = 'DESCARTADO', nota_descarte = LEFT(@nota, 300), clasificado_por = @actor_id, clasificado_en = @ahora
        WHERE paro_id = @paro_id;
    END
    ELSE
    BEGIN
        SELECT @cod_causa = codigo FROM bandeja.CausasParo WHERE causa_id = @causa_id AND activo = 1;
        IF @cod_causa IS NULL
            THROW 50400, N'La causa no existe o esta apagada.', 1;
        IF @desenlace_defecto IS NOT NULL AND @cod_causa <> 'SOSPECHA_DEFECTO'
            THROW 50400, N'El desenlace A, B o C solo va con la causa SOSPECHA_DEFECTO.', 1;

        UPDATE bandeja.Paros
        SET estado = 'CONFIRMADO', causa_id = @causa_id, nota = ISNULL(@nota, nota),
            desenlace_defecto = CASE WHEN @cod_causa = 'SOSPECHA_DEFECTO' THEN ISNULL(@desenlace_defecto, desenlace_defecto) END,
            clasificado_por = @actor_id, clasificado_en = @ahora
        WHERE paro_id = @paro_id;

        -- Aviso de la Bandeja (bandeja.AvisosBandeja) enlazado: toma la causa
        UPDATE c
        SET causa_id = @causa_id,
            estado = CASE WHEN c.estado = 'PENDIENTE' THEN 'CLASIFICADO' ELSE c.estado END,
            clasificado_por = CASE WHEN c.estado = 'PENDIENTE' THEN 'USUARIO' ELSE c.clasificado_por END,
            clasificado_usuario_id = CASE WHEN c.estado = 'PENDIENTE' THEN @actor_id ELSE c.clasificado_usuario_id END,
            clasificado_en = CASE WHEN c.estado = 'PENDIENTE' THEN @ahora ELSE c.clasificado_en END
        FROM bandeja.AvisosBandeja c
        WHERE c.paro_id = @paro_id OR c.cambio_num = @cambio;

        -- La causa descarta la sedimentacion: se apaga la marca "revisar antes de usar"
        IF @cod_causa <> 'SEDIMENTACION'
        BEGIN
            DECLARE @a_sed SMALLINT = (SELECT catalogo_id FROM sistema.Catalogos WHERE catalogo = 'ADVERTENCIA' AND codigo = 'POSIBLE_SEDIMENTACION');
            UPDATE e
            SET revisar_antes_uso = 0, revisar_desde = NULL
            FROM planta.Equipos e
            WHERE e.revisar_antes_uso = 1
              AND EXISTS (SELECT 1 FROM bandeja.AvisosBandeja c
                          WHERE c.equipo_num = e.equipo_num AND c.advertencia_valor_id = @a_sed AND (c.paro_id = @paro_id OR c.cambio_num = @cambio));
            SET @marca_apagada = CASE WHEN @@ROWCOUNT > 0 THEN 1 ELSE 0 END;
        END

        -- Interrupcion (red.EventosRed) enlazada sin causa: la recibe
        IF @interr IS NOT NULL
            UPDATE red.EventosRed SET causa_id = @causa_id, resuelto_por = @actor_id, resuelto_en = CAST(@ahora AS DATETIME2(0))
            WHERE evento_red_id = @interr AND causa_id IS NULL;
    END

    DECLARE @despues NVARCHAR(MAX) = (SELECT p.estado, p.causa_id, p.causa_sugerida_id, p.desenlace_defecto, p.nota, p.nota_descarte
                                      FROM bandeja.Paros p WHERE p.paro_id = @paro_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    SET @antes = (SELECT @estado AS estado, @causa_prev AS causa_id, @sug AS causa_sugerida_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(@accion, N' paro ', @paro_id, ISNULL(N' (' + @cod_causa + N')', N''), ISNULL(N': ' + @nota, N'')), 300);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'PARO_CLASIFICAR', 'Paros', @id_texto, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT p.paro_id, p.estado, p.causa_id, k.codigo AS causa, ks.codigo AS causa_sugerida,
           CAST(CASE WHEN p.causa_id IS NOT NULL AND p.causa_id = p.causa_sugerida_id THEN 1 ELSE 0 END AS BIT) AS coincide_sugerida,
           p.desenlace_defecto, p.nota, p.nota_descarte, p.clasificado_en, @marca_apagada AS marca_revisar_apagada
    FROM bandeja.Paros p
    LEFT JOIN bandeja.CausasParo k ON k.causa_id = p.causa_id
    LEFT JOIN bandeja.CausasParo ks ON ks.causa_id = p.causa_sugerida_id
    WHERE p.paro_id = @paro_id;
END
GO
