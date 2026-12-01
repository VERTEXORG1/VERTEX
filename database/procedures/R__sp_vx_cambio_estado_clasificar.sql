SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_cambio_estado_clasificar.sql
-- El administrador elige el motivo de un "Cambio de estado" (V013).
-- Solo administrador (50403). Aviso inexistente: 50404. Motivo fuera de la
-- lista o aviso cerrado: 50400. Se puede reclasificar mientras siga abierto.
-- Motivos: RETIRADO, SONDA_DANADA, MANTENIMIENTO, APAGADO, OTRO (nota opcional).
-- Queda clasificado_por = USUARIO; lo cierra el SISTEMA cuando el CERO vuelve a enviar.
-- Audita CAMBIO_ESTADO_CLASIFICAR con antes/despues.
-- Devuelve: cambio_id, cero, estado, motivo, nota, clasificado_por, clasificado_en.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_cambio_estado_clasificar
    @actor_id  UNIQUEIDENTIFIER,
    @cambio_id UNIQUEIDENTIFIER,
    @motivo    VARCHAR(15),
    @nota      NVARCHAR(500) = NULL,
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = UPPER(LTRIM(RTRIM(@motivo)));
    SET @nota   = NULLIF(LTRIM(RTRIM(@nota)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CAST(@cambio_id AS NVARCHAR(100));
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'CAMBIO_ESTADO_CLASIFICAR', 'CambiosEstado', @id_texto, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL OR @motivo NOT IN ('RETIRADO', 'SONDA_DANADA', 'MANTENIMIENTO', 'APAGADO', 'OTRO')
        THROW 50400, N'Elija un motivo: retirado, sonda danada, mantenimiento, apagado u otro.', 1;

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(12), @antes NVARCHAR(MAX), @cero VARCHAR(30);
    SELECT @estado = c.estado, @cero = e.codigo,
           @antes = (SELECT c.estado, c.motivo, c.nota, c.clasificado_por FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES)
    FROM dbo.CambiosEstado c WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.EquiposCero e ON e.equipo_id = c.equipo_id
    WHERE c.cambio_id = @cambio_id;

    IF @estado IS NULL
        THROW 50404, N'El aviso no existe.', 1;
    IF @estado = 'CERRADO'
        THROW 50400, N'El aviso ya esta cerrado.', 1;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    UPDATE dbo.CambiosEstado
    SET estado = 'CLASIFICADO', motivo = @motivo, nota = @nota,
        clasificado_por = 'USUARIO', clasificado_usuario_id = @actor_id, clasificado_en = @ahora
    WHERE cambio_id = @cambio_id;

    DECLARE @despues NVARCHAR(MAX) = (SELECT 'CLASIFICADO' AS estado, @motivo AS motivo, @nota AS nota, 'USUARIO' AS clasificado_por
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @motivo_audit NVARCHAR(300) = LEFT(@cero + N': ' + @motivo + ISNULL(N' - ' + @nota, N''), 300);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'CAMBIO_ESTADO_CLASIFICAR', 'CambiosEstado', @id_texto,
                                  @antes, @despues, @motivo_audit, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @cambio_id AS cambio_id, @cero AS cero, 'CLASIFICADO' AS estado, @motivo AS motivo, @nota AS nota,
           'USUARIO' AS clasificado_por, @ahora AS clasificado_en;
END
GO
