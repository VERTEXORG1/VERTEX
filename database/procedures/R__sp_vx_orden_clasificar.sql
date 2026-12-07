SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_orden_clasificar.sql  (F07 / S3, V030, decision 108)
-- El director de mantenimiento fija la especialidad (ELECTRICA o MECANICA) de una orden que el lector no pudo
-- clasificar (el tipo traia las dos palabras o ninguna). Solo ADMINISTRADOR o ING_MANTENIMIENTO (50403).
--   @orden_id      intervencion_id de la orden; debe pertenecer a una carga en BORRADOR (50409 si ya esta CONFIRMADO
--                  o si la orden no viene de una carga).
--   @especialidad  ELECTRICA | MECANICA (tambien ELECTRICO / MECANICO, sin importar mayusculas ni tildes).
-- Tambien se puede corregir una orden ya clasificada mientras la carga siga en BORRADOR.
-- Guarda especialidad y tipo_mantenimiento (ELECTRICO / MECANICO) y recalcula sin_clasificar de la carga.
-- Errores: 50400 especialidad no valida; 50403 sin permiso; 50404 orden inexistente; 50409 carga ya confirmada.
-- Audita ORDEN_CLASIFICAR con antes y despues.
-- Devuelve: intervencion_id, numero_sap, especialidad, carga_id, sin_clasificar (de la carga).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_orden_clasificar
    @actor_id      UNIQUEIDENTIFIER,
    @orden_id      UNIQUEIDENTIFIER,
    @especialidad  VARCHAR(12),
    @ip_origen     VARCHAR(45) = NULL,
    @instante      DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_texto NVARCHAR(100) = CAST(@orden_id AS NVARCHAR(100)), @username NVARCHAR(50), @contexto VARCHAR(20);
    DECLARE @acc VARCHAR(80) = 'ORDEN_CLASIFICAR';
    EXEC dbo.sp_vx_actor_mantenimiento_verificar @actor_id, @acc, 'IntervencionesMantenimiento', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM dbo.UsuarioRoles ur JOIN dbo.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
                   WHERE ur.usuario_id = @actor_id AND r.codigo IN ('ADMINISTRADOR', 'ING_MANTENIMIENTO'))
    BEGIN
        INSERT INTO dbo.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (@actor_id, @username, @acc, 'IntervencionesMantenimiento', @id_texto, 'DENEGADO', @contexto,
                N'Solo el director de mantenimiento o el administrador clasifican ordenes.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END

    -- ELECTRICO / ELECTRICA -> ELECTRICA; MECANICO / MECANICA -> MECANICA (sin tildes ni mayusculas)
    DECLARE @esp VARCHAR(9) = CASE WHEN UPPER(LTRIM(RTRIM(@especialidad))) COLLATE Latin1_General_100_CI_AI IN ('ELECTRICA', 'ELECTRICO') THEN 'ELECTRICA'
                                   WHEN UPPER(LTRIM(RTRIM(@especialidad))) COLLATE Latin1_General_100_CI_AI IN ('MECANICA', 'MECANICO') THEN 'MECANICA' END;
    IF @esp IS NULL
        THROW 50400, N'La especialidad es ELECTRICA o MECANICA.', 1;

    BEGIN TRANSACTION;

    DECLARE @carga_id INT, @antes_esp VARCHAR(9), @numero VARCHAR(20), @estado_carga VARCHAR(10);
    SELECT @carga_id = i.carga_id, @antes_esp = i.especialidad, @numero = i.numero_sap
    FROM dbo.IntervencionesMantenimiento i WITH (UPDLOCK, HOLDLOCK) WHERE i.intervencion_id = @orden_id;
    IF @@ROWCOUNT = 0
        THROW 50404, N'La orden no existe.', 1;
    IF @carga_id IS NULL
        THROW 50409, N'La orden no viene de una carga de SAP: no se clasifica aqui.', 1;
    SELECT @estado_carga = estado FROM dbo.CargasOrdenesMant WITH (UPDLOCK, HOLDLOCK) WHERE carga_id = @carga_id;
    IF @estado_carga <> 'BORRADOR'
        THROW 50409, N'La carga ya esta confirmada: la especialidad no se cambia.', 1;

    UPDATE dbo.IntervencionesMantenimiento
    SET especialidad = @esp, tipo_mantenimiento = CASE WHEN @esp = 'ELECTRICA' THEN 'ELECTRICO' ELSE 'MECANICO' END
    WHERE intervencion_id = @orden_id;

    DECLARE @sin INT = (SELECT COUNT(*) FROM dbo.IntervencionesMantenimiento WHERE carga_id = @carga_id AND especialidad IS NULL);
    UPDATE dbo.CargasOrdenesMant SET sin_clasificar = @sin WHERE carga_id = @carga_id;

    DECLARE @anterior NVARCHAR(MAX) = (SELECT @numero AS numero_sap, @antes_esp AS especialidad FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @numero AS numero_sap, @esp AS especialidad, @carga_id AS carga_id, @sin AS sin_clasificar FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = CONCAT(N'Orden SAP ', @numero, N' clasificada como ', @esp, N'; faltan ', @sin, N' por clasificar.');
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, @acc, 'IntervencionesMantenimiento', @id_texto, @anterior, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @orden_id AS intervencion_id, @numero AS numero_sap, @esp AS especialidad, @carga_id AS carga_id, @sin AS sin_clasificar;
END
GO
