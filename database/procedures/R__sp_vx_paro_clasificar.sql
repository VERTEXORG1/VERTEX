SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_paro_clasificar.sql  (F07 / S2, V023)
-- El usuario confirma o descarta un paro (Bandeja). El retroactivo se permite.
--   @accion = CONFIRMAR  -> exige @causa_id (activa); el paro queda CONFIRMADO con la causa ELEGIDA; la sugerida del sistema
--                           se conserva y el resultado dice si coinciden. @nota opcional («informacion de relleno»).
--                           @desenlace_defecto A/B/C solo con SOSPECHA_DEFECTO (puede completarse despues).
--                           Se puede reclasificar un paro CONFIRMADO (cambio de causa o nota).
--   @accion = DESCARTAR  -> solo un paro PROPUESTO; exige @nota (10+ caracteres) que se guarda en nota_descarte.
-- Un paro DESCARTADO no se vuelve a abrir (50409). Paro inexistente 50404; datos no validos 50400.
-- Al confirmar tambien: el aviso de CambiosEstado enlazado (paro_id o cambio_id) toma la causa y pasa a CLASIFICADO; la
-- interrupcion enlazada sin causa la recibe; si el aviso era POSIBLE_SEDIMENTACION y la causa elegida NO es SEDIMENTACION,
-- se apaga Equipos.revisar_antes_uso (la causa lo descarta).
-- Roles: administrador, ingeniero de mantenimiento, tecnicos o director de produccion (50403).
-- Audita PARO_CLASIFICAR con antes/despues. Devuelve: paro_id, estado, causa_id, causa, causa_sugerida, coincide_sugerida,
-- desenlace_defecto, nota, nota_descarte, clasificado_en, marca_revisar_apagada.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_paro_clasificar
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
    DECLARE @id_texto NVARCHAR(100) = CAST(@paro_id AS NVARCHAR(100)), @username NVARCHAR(50), @contexto VARCHAR(20);
    DECLARE @accion_audit VARCHAR(80) = 'PARO_CLASIFICAR';
    EXEC dbo.sp_vx_actor_mantenimiento_verificar @actor_id, @accion_audit, 'Paros', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @accion IS NULL OR @accion NOT IN ('CONFIRMAR', 'DESCARTAR')
        THROW 50400, N'Accion no valida: confirmar o descartar.', 1;
    IF @accion = 'DESCARTAR' AND (@nota IS NULL OR LEN(@nota) < 10)
        THROW 50400, N'Para descartar un paro escribe el motivo (minimo 10 caracteres).', 1;
    IF @accion = 'CONFIRMAR' AND @causa_id IS NULL
        THROW 50400, N'Elige la causa del paro.', 1;
    IF @desenlace_defecto IS NOT NULL AND @desenlace_defecto NOT IN ('A', 'B', 'C')
        THROW 50400, N'El desenlace es A, B o C.', 1;

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(10), @sug SMALLINT, @cambio UNIQUEIDENTIFIER, @interr BIGINT, @causa_prev SMALLINT, @antes NVARCHAR(MAX);
    SELECT @estado = p.estado, @sug = p.causa_sugerida_id, @cambio = p.cambio_id, @interr = p.interrupcion_id, @causa_prev = p.causa_id
    FROM dbo.Paros p WITH (UPDLOCK, HOLDLOCK) WHERE p.paro_id = @paro_id;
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
        UPDATE dbo.Paros SET estado = 'DESCARTADO', nota_descarte = LEFT(@nota, 300), clasificado_por = @actor_id, clasificado_en = @ahora
        WHERE paro_id = @paro_id;
    END
    ELSE
    BEGIN
        SELECT @cod_causa = codigo FROM dbo.CausasParo WHERE causa_id = @causa_id AND activo = 1;
        IF @cod_causa IS NULL
            THROW 50400, N'La causa no existe o esta apagada.', 1;
        IF @desenlace_defecto IS NOT NULL AND @cod_causa <> 'SOSPECHA_DEFECTO'
            THROW 50400, N'El desenlace A, B o C solo va con la causa SOSPECHA_DEFECTO.', 1;

        UPDATE dbo.Paros
        SET estado = 'CONFIRMADO', causa_id = @causa_id, nota = ISNULL(@nota, nota),
            desenlace_defecto = CASE WHEN @cod_causa = 'SOSPECHA_DEFECTO' THEN ISNULL(@desenlace_defecto, desenlace_defecto) END,
            clasificado_por = @actor_id, clasificado_en = @ahora
        WHERE paro_id = @paro_id;

        -- Aviso de CambiosEstado enlazado: toma la causa
        UPDATE c
        SET causa_id = @causa_id,
            estado = CASE WHEN c.estado = 'PENDIENTE' THEN 'CLASIFICADO' ELSE c.estado END,
            clasificado_por = CASE WHEN c.estado = 'PENDIENTE' THEN 'USUARIO' ELSE c.clasificado_por END,
            clasificado_usuario_id = CASE WHEN c.estado = 'PENDIENTE' THEN @actor_id ELSE c.clasificado_usuario_id END,
            clasificado_en = CASE WHEN c.estado = 'PENDIENTE' THEN @ahora ELSE c.clasificado_en END
        FROM dbo.CambiosEstado c
        WHERE c.paro_id = @paro_id OR c.cambio_id = @cambio;

        -- La causa descarta la sedimentacion: se apaga la marca "revisar antes de usar"
        IF @cod_causa <> 'SEDIMENTACION'
        BEGIN
            UPDATE e
            SET revisar_antes_uso = 0, revisar_cambio_id = NULL, revisar_desde = NULL
            FROM dbo.Equipos e
            WHERE e.revisar_antes_uso = 1
              AND EXISTS (SELECT 1 FROM dbo.CambiosEstado c JOIN dbo.CatalogosValores v ON v.valor_id = c.advertencia_valor_id AND v.codigo = 'POSIBLE_SEDIMENTACION'
                          WHERE c.cambio_id = e.revisar_cambio_id AND (c.paro_id = @paro_id OR c.cambio_id = @cambio));
            SET @marca_apagada = CASE WHEN @@ROWCOUNT > 0 THEN 1 ELSE 0 END;
        END

        -- Interrupcion enlazada sin causa: la recibe
        IF @interr IS NOT NULL
            UPDATE dbo.InterrupcionesEnergiaRed SET causa_id = @causa_id, resuelto_por = @actor_id, resuelto_en = CAST(@ahora AS DATETIME2(0))
            WHERE interrupcion_id = @interr AND causa_id IS NULL;
    END

    DECLARE @despues NVARCHAR(MAX) = (SELECT p.estado, p.causa_id, p.causa_sugerida_id, p.desenlace_defecto, p.nota, p.nota_descarte
                                      FROM dbo.Paros p WHERE p.paro_id = @paro_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    SET @antes = (SELECT @estado AS estado, @causa_prev AS causa_id, @sug AS causa_sugerida_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(@accion, N' paro ', @paro_id, ISNULL(N' (' + @cod_causa + N')', N''), ISNULL(N': ' + @nota, N'')), 300);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, @accion_audit, 'Paros', @id_texto, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT p.paro_id, p.estado, p.causa_id, k.codigo AS causa, ks.codigo AS causa_sugerida,
           CAST(CASE WHEN p.causa_id IS NOT NULL AND p.causa_id = p.causa_sugerida_id THEN 1 ELSE 0 END AS BIT) AS coincide_sugerida,
           p.desenlace_defecto, p.nota, p.nota_descarte, p.clasificado_en, @marca_apagada AS marca_revisar_apagada
    FROM dbo.Paros p
    LEFT JOIN dbo.CausasParo k ON k.causa_id = p.causa_id
    LEFT JOIN dbo.CausasParo ks ON ks.causa_id = p.causa_sugerida_id
    WHERE p.paro_id = @paro_id;
END
GO
