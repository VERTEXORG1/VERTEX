SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_interrupcion_resolver.sql  (F07 · S2 · V022)
-- Anota la causa de una interrupcion de energia / red o de un bajon de tension (queda "resuelto"). Solo ADMINISTRADOR (50403).
--   @tipo 'INTERRUPCION' (InterrupcionesEnergiaRed) o 'TENSION' (EventosTension); @causa_id de CausasParo (50404).
--   @causa (solo INTERRUPCION): RED_EXTERNA, INTERNA, GUARDAMOTOR_RIEL, GUARDAMOTOR_CAJA, WIFI_PLANTA, PROGRAMADA, DESCONOCIDA.
-- Audita INTERRUPCION_RESOLVER. Devuelve: id, tipo, causa_id, resuelto_en.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_interrupcion_resolver
    @tipo       VARCHAR(12),
    @id         BIGINT,
    @causa_id   SMALLINT,
    @usuario_id UNIQUEIDENTIFIER,
    @causa      VARCHAR(16)   = NULL,
    @nota       NVARCHAR(500) = NULL,
    @ip_origen  VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @tipo = UPPER(LTRIM(RTRIM(ISNULL(@tipo, ''))));
    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CONCAT(@tipo, N'|', @id);
    EXEC dbo.sp_vx_actor_admin_verificar @usuario_id, 'INTERRUPCION_RESOLVER', 'InterrupcionesEnergiaRed', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @tipo NOT IN ('INTERRUPCION', 'TENSION') THROW 50400, N'Tipo invalido: INTERRUPCION o TENSION.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.CausasParo WHERE causa_id = @causa_id) THROW 50404, N'La causa no existe.', 1;
    IF @causa IS NOT NULL AND @causa NOT IN ('RED_EXTERNA', 'INTERNA', 'GUARDAMOTOR_RIEL', 'GUARDAMOTOR_CAJA', 'WIFI_PLANTA', 'PROGRAMADA', 'DESCONOCIDA')
        THROW 50400, N'Causa invalida.', 1;
    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME(), @n INT;
    BEGIN TRANSACTION;
    IF @tipo = 'INTERRUPCION'
        UPDATE dbo.InterrupcionesEnergiaRed
        SET causa_id = @causa_id, resuelto_por = @usuario_id, resuelto_en = @ahora, causa = ISNULL(@causa, causa),
            clasificado_por = @usuario_id, clasificado_en = @ahora, nota = ISNULL(@nota, nota)
        WHERE interrupcion_id = @id;
    ELSE
        UPDATE dbo.EventosTension SET causa_id = @causa_id, resuelto_por = @usuario_id, resuelto_en = @ahora WHERE evento_id = @id;
    SET @n = @@ROWCOUNT;
    IF @n = 0 THROW 50404, N'El registro no existe.', 1;
    DECLARE @d NVARCHAR(MAX) = (SELECT @tipo AS tipo, @causa_id AS causa_id, @causa AS causa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @usuario_id, @username, @contexto, 'INTERRUPCION_RESOLVER', 'InterrupcionesEnergiaRed', @id_texto, NULL, @d, @nota, @ip_origen;
    COMMIT TRANSACTION;
    SELECT @id AS id, @tipo AS tipo, @causa_id AS causa_id, CAST(@ahora AS DATETIME2(0)) AS resuelto_en;
END
GO
