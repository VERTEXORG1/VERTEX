SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.guardar_personal_intervencion.sql  (F07, esquema v2; version de R__sp_vx_intervencion_personal_guardar.sql)
-- ESCRITA, SIN APLICAR. Fija las horas-hombre de una orden: reemplaza mantenimiento.PersonalIntervencion de la orden. Misma logica y errores (50400/50403/50404/50409).
--   @personal JSON [{"codigo":"TEC-01","horas":3.5},{"usuario_id":"<guid>","horas":1}] (cada tecnico una vez; horas > 0 y <= 200).
-- CAMBIOS DE FIRMA / FORMA: @intervencion_id UNIQUEIDENTIFIER -> @intervencion_num INT. En el JSON, "personal_id" (int) -> "usuario_id" (guid): el tecnico es un seguridad.Usuarios con
--   personal_codigo (V071). Se acepta por "codigo" (= personal_codigo) o por "usuario_id"; debe estar activo. Devuelve usuario_id en vez de personal_id.
-- Audita INTERVENCION_PERSONAL_GUARDAR. Devuelve: usuario_id, codigo, horas y total_horas.
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE mantenimiento.guardar_personal_intervencion;
-- ============================================================
CREATE OR ALTER PROCEDURE mantenimiento.guardar_personal_intervencion
    @actor_id         UNIQUEIDENTIFIER,
    @intervencion_num INT,
    @personal         NVARCHAR(MAX),
    @ip_origen        VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_texto NVARCHAR(100) = CAST(@intervencion_num AS NVARCHAR(100)), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR,ING_MANTENIMIENTO,TECNICO,TECNICO_ELECTRICO,TECNICO_MECANICO,DIRECTOR_PRODUCCION',
                                      'INTERVENCION_PERSONAL_GUARDAR', 'IntervencionPersonal', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @personal IS NULL OR ISJSON(@personal) = 0
        THROW 50400, N'El personal no tiene el formato esperado.', 1;

    DECLARE @p TABLE (usuario_id UNIQUEIDENTIFIER NULL, codigo VARCHAR(20) NULL, horas DECIMAL(6, 2) NULL);
    INSERT INTO @p (usuario_id, codigo, horas)
    SELECT u.usuario_id, u.personal_codigo, TRY_CAST(j.horas AS DECIMAL(6, 2))
    FROM OPENJSON(@personal) WITH (usuario_id UNIQUEIDENTIFIER '$.usuario_id', codigo VARCHAR(20) '$.codigo', horas NVARCHAR(20) '$.horas') j
    LEFT JOIN seguridad.Usuarios u ON u.activo = 1 AND u.personal_codigo IS NOT NULL
                           AND (u.usuario_id = j.usuario_id OR (j.usuario_id IS NULL AND u.personal_codigo = j.codigo));
    IF EXISTS (SELECT 1 FROM @p WHERE usuario_id IS NULL)
        THROW 50400, N'Hay personal inexistente o inactivo.', 1;
    IF EXISTS (SELECT 1 FROM @p WHERE horas IS NULL OR horas <= 0 OR horas > 200)
        THROW 50400, N'Las horas de cada tecnico van de mas de 0 a 200.', 1;
    IF EXISTS (SELECT usuario_id FROM @p GROUP BY usuario_id HAVING COUNT(*) > 1)
        THROW 50400, N'Un tecnico aparece mas de una vez.', 1;

    BEGIN TRANSACTION;
    DECLARE @estado VARCHAR(16) = (SELECT estado FROM mantenimiento.Intervenciones WITH (UPDLOCK, HOLDLOCK) WHERE intervencion_num = @intervencion_num);
    IF @estado IS NULL THROW 50404, N'La orden no existe.', 1;
    IF @estado = 'ANULADA' THROW 50409, N'La orden esta anulada.', 1;

    DECLARE @antes NVARCHAR(MAX) = (SELECT u.personal_codigo AS codigo, ip.horas FROM mantenimiento.PersonalIntervencion ip JOIN seguridad.Usuarios u ON u.usuario_id = ip.usuario_id
                                    WHERE ip.intervencion_num = @intervencion_num FOR JSON PATH);
    DELETE FROM mantenimiento.PersonalIntervencion WHERE intervencion_num = @intervencion_num;
    INSERT INTO mantenimiento.PersonalIntervencion (intervencion_num, usuario_id, horas) SELECT @intervencion_num, usuario_id, horas FROM @p;
    DECLARE @despues NVARCHAR(MAX) = (SELECT codigo, horas FROM @p FOR JSON PATH);
    DECLARE @motivo NVARCHAR(300) = CONCAT((SELECT COUNT(*) FROM @p), N' tecnicos, ', ISNULL((SELECT SUM(horas) FROM @p), 0), N' horas-hombre');
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'INTERVENCION_PERSONAL_GUARDAR', 'IntervencionPersonal', @id_texto, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT p.usuario_id, p.codigo, p.horas, SUM(p.horas) OVER () AS total_horas FROM @p p ORDER BY p.codigo;
END
GO
