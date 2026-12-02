SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_planta_auditar.sql
-- Auxiliar de los procedimientos de planta (V012): escribe una fila EXITO en
-- Auditoria con el antes, el despues y el motivo. Se llama dentro de la
-- transaccion del procedimiento que hace el cambio. Re-ejecutable.
-- V014: el motivo se guarda ademas en la columna Auditoria.motivo (lo que escribio
-- la persona); detalle conserva el mismo texto para no romper lo existente.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_planta_auditar
    @actor_id   UNIQUEIDENTIFIER,
    @username   NVARCHAR(50),
    @contexto   VARCHAR(20),
    @accion     VARCHAR(80),
    @entidad    VARCHAR(50),
    @entidad_id NVARCHAR(100),
    @anterior   NVARCHAR(MAX),
    @nuevo      NVARCHAR(MAX),
    @motivo     NVARCHAR(300),
    @ip_origen  VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO dbo.Auditoria
        (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, motivo, ip_origen)
    VALUES
        (@actor_id, @username, @accion, @entidad, @entidad_id, 'EXITO', @contexto, @anterior, @nuevo, @motivo, @motivo, @ip_origen);
END
GO
