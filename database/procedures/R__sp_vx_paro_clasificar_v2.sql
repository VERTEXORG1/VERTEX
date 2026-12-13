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
-- R__sp_vx_paro_clasificar_v2.sql  (F07, esquema v2; version de R__sp_vx_paro_clasificar.sql)
-- ESCRITA, SIN APLICAR. Misma logica: el usuario confirma o descarta un paro (Bandeja). @accion CONFIRMAR | DESCARTAR; errores 50400/50403/50404/50409.
-- Cambios v2: dbo.Paros -> v2.Paros; CambiosEstado enlazado por paro_id o cambio_num (antes cambio_id guid); la causa que descarta la sedimentacion
--   apaga v2.Equipos.revisar_antes_uso/revisar_desde (v2.Equipos ya no tiene revisar_cambio_id: se localiza por equipo_num + advertencia POSIBLE_SEDIMENTACION
--   del catalogo ADVERTENCIA); la interrupcion enlazada (Paros.interrupcion_id) es ahora una fila de v2.EventosRed (evento_red_id).
--   Actor y auditoria: dbo.sp_vx_actor_verificar_v2 / dbo.sp_vx_auditar_v2 (v2.Usuarios, v2.Auditoria). Roles: ADMINISTRADOR, ING_MANTENIMIENTO, TECNICO,
--   TECNICO_ELECTRICO, TECNICO_MECANICO, DIRECTOR_PRODUCCION.
-- FIRMA: igual que la vieja (@actor_id sigue siendo guid de usuario; @paro_id bigint). Devuelve las mismas columnas.
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_paro_clasificar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_paro_clasificar_v2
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
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR,ING_MANTENIMIENTO,TECNICO,TECNICO_ELECTRICO,TECNICO_MECANICO,DIRECTOR_PRODUCCION',
                                      'PARO_CLASIFICAR', 'Paros', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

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
    FROM v2.Paros p WITH (UPDLOCK, HOLDLOCK) WHERE p.paro_id = @paro_id;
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
        UPDATE v2.Paros SET estado = 'DESCARTADO', nota_descarte = LEFT(@nota, 300), clasificado_por = @actor_id, clasificado_en = @ahora
        WHERE paro_id = @paro_id;
    END
    ELSE
    BEGIN
        SELECT @cod_causa = codigo FROM v2.CausasParo WHERE causa_id = @causa_id AND activo = 1;
        IF @cod_causa IS NULL
            THROW 50400, N'La causa no existe o esta apagada.', 1;
        IF @desenlace_defecto IS NOT NULL AND @cod_causa <> 'SOSPECHA_DEFECTO'
            THROW 50400, N'El desenlace A, B o C solo va con la causa SOSPECHA_DEFECTO.', 1;

        UPDATE v2.Paros
        SET estado = 'CONFIRMADO', causa_id = @causa_id, nota = ISNULL(@nota, nota),
            desenlace_defecto = CASE WHEN @cod_causa = 'SOSPECHA_DEFECTO' THEN ISNULL(@desenlace_defecto, desenlace_defecto) END,
            clasificado_por = @actor_id, clasificado_en = @ahora
        WHERE paro_id = @paro_id;

        -- Aviso de la Bandeja (v2.CambiosEstado) enlazado: toma la causa
        UPDATE c
        SET causa_id = @causa_id,
            estado = CASE WHEN c.estado = 'PENDIENTE' THEN 'CLASIFICADO' ELSE c.estado END,
            clasificado_por = CASE WHEN c.estado = 'PENDIENTE' THEN 'USUARIO' ELSE c.clasificado_por END,
            clasificado_usuario_id = CASE WHEN c.estado = 'PENDIENTE' THEN @actor_id ELSE c.clasificado_usuario_id END,
            clasificado_en = CASE WHEN c.estado = 'PENDIENTE' THEN @ahora ELSE c.clasificado_en END
        FROM v2.CambiosEstado c
        WHERE c.paro_id = @paro_id OR c.cambio_num = @cambio;

        -- La causa descarta la sedimentacion: se apaga la marca "revisar antes de usar"
        IF @cod_causa <> 'SEDIMENTACION'
        BEGIN
            DECLARE @a_sed SMALLINT = (SELECT catalogo_id FROM v2.Catalogos WHERE catalogo = 'ADVERTENCIA' AND codigo = 'POSIBLE_SEDIMENTACION');
            UPDATE e
            SET revisar_antes_uso = 0, revisar_desde = NULL
            FROM v2.Equipos e
            WHERE e.revisar_antes_uso = 1
              AND EXISTS (SELECT 1 FROM v2.CambiosEstado c
                          WHERE c.equipo_num = e.equipo_num AND c.advertencia_valor_id = @a_sed AND (c.paro_id = @paro_id OR c.cambio_num = @cambio));
            SET @marca_apagada = CASE WHEN @@ROWCOUNT > 0 THEN 1 ELSE 0 END;
        END

        -- Interrupcion (v2.EventosRed) enlazada sin causa: la recibe
        IF @interr IS NOT NULL
            UPDATE v2.EventosRed SET causa_id = @causa_id, resuelto_por = @actor_id, resuelto_en = CAST(@ahora AS DATETIME2(0))
            WHERE evento_red_id = @interr AND causa_id IS NULL;
    END

    DECLARE @despues NVARCHAR(MAX) = (SELECT p.estado, p.causa_id, p.causa_sugerida_id, p.desenlace_defecto, p.nota, p.nota_descarte
                                      FROM v2.Paros p WHERE p.paro_id = @paro_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    SET @antes = (SELECT @estado AS estado, @causa_prev AS causa_id, @sug AS causa_sugerida_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(@accion, N' paro ', @paro_id, ISNULL(N' (' + @cod_causa + N')', N''), ISNULL(N': ' + @nota, N'')), 300);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PARO_CLASIFICAR', 'Paros', @id_texto, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT p.paro_id, p.estado, p.causa_id, k.codigo AS causa, ks.codigo AS causa_sugerida,
           CAST(CASE WHEN p.causa_id IS NOT NULL AND p.causa_id = p.causa_sugerida_id THEN 1 ELSE 0 END AS BIT) AS coincide_sugerida,
           p.desenlace_defecto, p.nota, p.nota_descarte, p.clasificado_en, @marca_apagada AS marca_revisar_apagada
    FROM v2.Paros p
    LEFT JOIN v2.CausasParo k ON k.causa_id = p.causa_id
    LEFT JOIN v2.CausasParo ks ON ks.causa_id = p.causa_sugerida_id
    WHERE p.paro_id = @paro_id;
END
GO
