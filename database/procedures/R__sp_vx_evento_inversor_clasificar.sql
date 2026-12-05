SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_evento_inversor_clasificar.sql  (F07 · S2 · V021)
-- Anota el motivo del operario (catalogo MOTIVO_OPERARIO: VISCOSIDAD, GRAMAJE, CAMBIO_PRODUCTO, OTRO) de un CAMBIO_FRECUENCIA y,
-- si se sabe, quien lo hizo (TECLADO_INVERSOR, PLC_POSTDATA, DESCONOCIDO). Solo ADMINISTRADOR (50403). Audita EVENTO_INVERSOR_CLASIFICAR.
-- Devuelve: evento_id, tipo, motivo, origen_frecuencia.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_evento_inversor_clasificar
    @evento_id         BIGINT,
    @motivo_codigo     VARCHAR(30),
    @usuario_id        UNIQUEIDENTIFIER,
    @origen_frecuencia VARCHAR(16) = NULL,
    @ip_origen         VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CAST(@evento_id AS NVARCHAR(30));
    EXEC dbo.sp_vx_actor_admin_verificar @usuario_id, 'EVENTO_INVERSOR_CLASIFICAR', 'EventosInversor', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    DECLARE @valor_id SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'MOTIVO_OPERARIO' AND codigo = @motivo_codigo AND activo = 1);
    IF @valor_id IS NULL THROW 50404, N'El motivo no existe.', 1;
    IF @origen_frecuencia IS NOT NULL AND @origen_frecuencia NOT IN ('TECLADO_INVERSOR', 'PLC_POSTDATA', 'DESCONOCIDO') THROW 50400, N'Origen de frecuencia invalido.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.EventosInversor WHERE evento_id = @evento_id AND tipo = 'CAMBIO_FRECUENCIA')
        THROW 50404, N'El evento no existe o no es un cambio de frecuencia.', 1;
    BEGIN TRANSACTION;
    UPDATE dbo.EventosInversor SET motivo_valor_id = @valor_id, origen_frecuencia = ISNULL(@origen_frecuencia, origen_frecuencia) WHERE evento_id = @evento_id;
    DECLARE @d NVARCHAR(MAX) = (SELECT @motivo_codigo AS motivo, @origen_frecuencia AS origen_frecuencia FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @usuario_id, @username, @contexto, 'EVENTO_INVERSOR_CLASIFICAR', 'EventosInversor', @id_texto, NULL, @d, @motivo_codigo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT evento_id, tipo, @motivo_codigo AS motivo, origen_frecuencia FROM dbo.EventosInversor WHERE evento_id = @evento_id;
END
GO
