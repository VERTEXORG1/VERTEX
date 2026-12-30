SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.anular_descargue.sql  (V111)
-- Anula un descargue y sus filas de planta.EstadosEquipo (no borra). Area INSUMOS_GAS EDITAR (50403). 50404 no existe; 50409 ya anulado.
-- Audita GAS_DESCARGUE_ANULAR. REVERSA: DROP PROCEDURE gas.anular_descargue;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.anular_descargue
    @actor_id     UNIQUEIDENTIFIER,
    @descargue_id INT,
    @ip_origen    VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @id_texto NVARCHAR(400) = CONVERT(NVARCHAR(20), @descargue_id);
    DECLARE @contexto VARCHAR(20) = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @username NVARCHAR(200) = (SELECT username FROM seguridad.Usuarios WHERE usuario_id = @actor_id AND activo = 1);
    IF seguridad.nivel_area(@actor_id, 'INSUMOS_GAS') <> 'EDITAR'
    BEGIN
        INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @actor_id END, @username, 'GAS_DESCARGUE_ANULAR', 'Descargues', @id_texto, 'DENEGADO', @contexto,
                N'Tu rol no puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END
    IF @descargue_id IS NULL THROW 50400, N'Indique el descargue que se anula.', 1;

    BEGIN TRANSACTION;
    DECLARE @bloqueo INT;
    EXEC @bloqueo = sys.sp_getapplock @Resource = N'gas.operacion', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
    IF @bloqueo < 0 THROW 50409, N'Otra persona esta guardando; intente de nuevo.', 1;
    IF NOT EXISTS (SELECT 1 FROM gas.Descargues WHERE descargue_id = @descargue_id) THROW 50404, N'El descargue no existe.', 1;
    IF EXISTS (SELECT 1 FROM gas.Descargues WHERE descargue_id = @descargue_id AND anulada_en IS NOT NULL) THROW 50409, N'El descargue ya esta anulado o reemplazado.', 1;

    DECLARE @antes NVARCHAR(MAX) = (SELECT d.*, (SELECT * FROM gas.EstadosDetalle s WHERE s.descargue_id = d.descargue_id AND s.anulada_en IS NULL FOR JSON PATH) AS filas
                                    FROM gas.Descargues d WHERE d.descargue_id = @descargue_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    UPDATE planta.EstadosEquipo SET anulada_en = SYSUTCDATETIME(), anulada_por = @actor_id WHERE descargue_id = @descargue_id AND anulada_en IS NULL;
    UPDATE gas.Descargues SET anulada_en = SYSUTCDATETIME(), anulada_por = @actor_id WHERE descargue_id = @descargue_id;
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT * FROM gas.Descargues WHERE descargue_id = @descargue_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'GAS_DESCARGUE_ANULAR', 'Descargues', @id_texto, @antes, @nuevo, NULL, @ip_origen;
    COMMIT TRANSACTION;
    SELECT * FROM gas.Descargues WHERE descargue_id = @descargue_id;
END
GO
