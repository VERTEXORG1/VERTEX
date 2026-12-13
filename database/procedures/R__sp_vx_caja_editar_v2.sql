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
-- R__sp_vx_caja_editar_v2.sql  (F07, esquema v2; version de R__sp_vx_caja_editar.sql)
-- ESCRITA, SIN APLICAR. Edita las observaciones de una caja. Solo ADMINISTRADOR (50403). @motivo obligatorio (50400). Caja inexistente 50404; codigo repetido 50409. El valor REEMPLAZA al actual (NULL o vacio lo borra).
-- Sin cambio: cambio = 0 y no audita. Audita CAJA_EDITAR (entidad Cajas).
-- CAMBIO DE FIRMA (duda de diseno): v2.Cajas NO tiene columna ubicacion (la migracion V050 la fundio en observaciones como «Ubicacion: ...») -> se QUITA @ubicacion y la columna ubicacion de la salida.
--   Salida: caja, observaciones, cambio (+ caja_num). Observaciones: NVARCHAR(500).
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_caja_editar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_caja_editar_v2
    @actor_id      UNIQUEIDENTIFIER,
    @caja_codigo   VARCHAR(8),
    @observaciones NVARCHAR(500) = NULL,
    @motivo        NVARCHAR(300),
    @ip_origen     VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @caja_codigo   = UPPER(LTRIM(RTRIM(@caja_codigo)));
    SET @motivo        = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @observaciones = NULLIF(LTRIM(RTRIM(@observaciones)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'CAJA_EDITAR', 'Cajas', @caja_codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    BEGIN TRANSACTION;
    DECLARE @n INT = (SELECT COUNT(*) FROM v2.Cajas WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @caja_codigo);
    IF @n = 0 THROW 50404, N'La caja no existe.', 1;
    IF @n > 1 THROW 50409, N'El codigo de caja esta repetido en varios sistemas.', 1;
    DECLARE @caja_num SMALLINT, @ob_ant NVARCHAR(500);
    SELECT @caja_num = caja_num, @ob_ant = observaciones FROM v2.Cajas WHERE codigo = @caja_codigo;

    IF ISNULL(@ob_ant, N'') = ISNULL(@observaciones, N'')
    BEGIN
        COMMIT TRANSACTION;
        SELECT @caja_codigo AS caja, @observaciones AS observaciones, CAST(0 AS BIT) AS cambio, @caja_num AS caja_num;
        RETURN;
    END

    UPDATE v2.Cajas SET observaciones = @observaciones WHERE caja_num = @caja_num;
    DECLARE @antes NVARCHAR(MAX) = (SELECT @ob_ant AS observaciones FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @observaciones AS observaciones FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'CAJA_EDITAR', 'Cajas', @caja_codigo, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT @caja_codigo AS caja, @observaciones AS observaciones, CAST(1 AS BIT) AS cambio, @caja_num AS caja_num;
END
GO

SET NOEXEC OFF;
GO
