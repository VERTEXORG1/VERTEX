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
-- R__sp_vx_caja_desactivar_v2.sql  (F07, esquema v2; version de R__sp_vx_caja_desactivar.sql)
-- ESCRITA, SIN APLICAR. Apaga una caja. Solo ADMINISTRADOR (50403). @motivo obligatorio (50400); caja inexistente 50404; codigo repetido 50409. Ya apagada: cambio = 0. El historial no se borra. Audita CAJA_DESACTIVAR (entidad Cajas).
-- CAMBIO DE LOGICA (dudas de diseno): se QUITA el bloqueo 50409 CAJA_CON_NODO. En v2 el ESP32 es parte de la caja (Cajas.mac NOT NULL): toda caja tiene «nodo», asi que el bloqueo impediria apagar cualquiera.
--   No existe «retirar el nodo»; para cambiar de ESP32 se reasigna (sp_vx_nodo_asignar_caja_v2). Firma sin cambios. Salida: caja, activa, cambio (+ caja_num).
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_caja_desactivar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_caja_desactivar_v2
    @actor_id    UNIQUEIDENTIFIER,
    @caja_codigo VARCHAR(8),
    @motivo      NVARCHAR(300),
    @ip_origen   VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @caja_codigo = UPPER(LTRIM(RTRIM(@caja_codigo)));
    SET @motivo      = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'CAJA_DESACTIVAR', 'Cajas', @caja_codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    BEGIN TRANSACTION;
    DECLARE @n INT = (SELECT COUNT(*) FROM v2.Cajas WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @caja_codigo);
    IF @n = 0 THROW 50404, N'La caja no existe.', 1;
    IF @n > 1 THROW 50409, N'El codigo de caja esta repetido en varios sistemas.', 1;
    DECLARE @caja_num SMALLINT, @activa BIT;
    SELECT @caja_num = caja_num, @activa = activa FROM v2.Cajas WHERE codigo = @caja_codigo;

    IF @activa = 0
    BEGIN
        COMMIT TRANSACTION;
        SELECT @caja_codigo AS caja, CAST(0 AS BIT) AS activa, CAST(0 AS BIT) AS cambio, @caja_num AS caja_num;
        RETURN;
    END

    UPDATE v2.Cajas SET activa = 0 WHERE caja_num = @caja_num;
    DECLARE @antes NVARCHAR(MAX) = (SELECT @caja_codigo AS caja, CAST(1 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @caja_codigo AS caja, CAST(0 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'CAJA_DESACTIVAR', 'Cajas', @caja_codigo, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT @caja_codigo AS caja, CAST(0 AS BIT) AS activa, CAST(1 AS BIT) AS cambio, @caja_num AS caja_num;
END
GO

SET NOEXEC OFF;
GO
