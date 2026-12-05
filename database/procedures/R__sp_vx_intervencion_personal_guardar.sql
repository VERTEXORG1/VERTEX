SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_intervencion_personal_guardar.sql  (F07 / S2, V025)
-- Fija las horas-hombre de una orden: reemplaza el conjunto de IntervencionPersonal de la orden.
--   @personal  JSON [{"codigo":"TEC-01","horas":3.5},{"personal_id":2,"horas":1}] (cada tecnico una vez; horas > 0 y <= 200).
--   Un arreglo vacio quita todo. Orden inexistente 50404; ANULADA 50409; personal inexistente o inactivo 50400.
--   Se permite en ordenes CERRADAS (relleno retroactivo). Audita INTERVENCION_PERSONAL_GUARDAR con antes/despues.
-- Devuelve: personal_id, codigo, horas y, al final, total_horas.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_intervencion_personal_guardar
    @actor_id        UNIQUEIDENTIFIER,
    @intervencion_id UNIQUEIDENTIFIER,
    @personal        NVARCHAR(MAX),
    @ip_origen       VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_texto NVARCHAR(100) = CAST(@intervencion_id AS NVARCHAR(100)), @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_mantenimiento_verificar @actor_id, 'INTERVENCION_PERSONAL_GUARDAR', 'IntervencionPersonal', @id_texto, @ip_origen,
                                                 @username OUTPUT, @contexto OUTPUT;
    IF @personal IS NULL OR ISJSON(@personal) = 0
        THROW 50400, N'El personal no tiene el formato esperado.', 1;

    CREATE TABLE #p (personal_id INT, codigo VARCHAR(20) COLLATE DATABASE_DEFAULT, horas DECIMAL(6, 2));
    INSERT INTO #p (personal_id, codigo, horas)
    SELECT pe.personal_id, pe.codigo, TRY_CAST(j.horas AS DECIMAL(6, 2))
    FROM OPENJSON(@personal) WITH (personal_id INT '$.personal_id', codigo VARCHAR(20) '$.codigo', horas NVARCHAR(20) '$.horas') j
    LEFT JOIN dbo.Personal pe ON pe.activo = 1 AND (pe.personal_id = j.personal_id OR (j.personal_id IS NULL AND pe.codigo = j.codigo));
    IF EXISTS (SELECT 1 FROM #p WHERE personal_id IS NULL)
        THROW 50400, N'Hay personal inexistente o inactivo.', 1;
    IF EXISTS (SELECT 1 FROM #p WHERE horas IS NULL OR horas <= 0 OR horas > 200)
        THROW 50400, N'Las horas de cada tecnico van de mas de 0 a 200.', 1;
    IF EXISTS (SELECT personal_id FROM #p GROUP BY personal_id HAVING COUNT(*) > 1)
        THROW 50400, N'Un tecnico aparece mas de una vez.', 1;

    BEGIN TRANSACTION;
    DECLARE @estado VARCHAR(16) = (SELECT estado FROM dbo.IntervencionesMantenimiento WITH (UPDLOCK, HOLDLOCK) WHERE intervencion_id = @intervencion_id);
    IF @estado IS NULL THROW 50404, N'La orden no existe.', 1;
    IF @estado = 'ANULADA' THROW 50409, N'La orden esta anulada.', 1;

    DECLARE @antes NVARCHAR(MAX) = (SELECT pe.codigo, ip.horas FROM dbo.IntervencionPersonal ip JOIN dbo.Personal pe ON pe.personal_id = ip.personal_id
                                    WHERE ip.intervencion_id = @intervencion_id FOR JSON PATH);
    DELETE FROM dbo.IntervencionPersonal WHERE intervencion_id = @intervencion_id;
    INSERT INTO dbo.IntervencionPersonal (intervencion_id, personal_id, horas) SELECT @intervencion_id, personal_id, horas FROM #p;
    DECLARE @despues NVARCHAR(MAX) = (SELECT codigo, horas FROM #p FOR JSON PATH);
    DECLARE @motivo NVARCHAR(300) = CONCAT((SELECT COUNT(*) FROM #p), N' tecnicos, ', ISNULL((SELECT SUM(horas) FROM #p), 0), N' horas-hombre');
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'INTERVENCION_PERSONAL_GUARDAR', 'IntervencionPersonal', @id_texto, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT p.personal_id, p.codigo, p.horas, SUM(p.horas) OVER () AS total_horas FROM #p p ORDER BY p.codigo;
END
GO
