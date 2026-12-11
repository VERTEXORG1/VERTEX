SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_grafica_borrar.sql  (F07 / S4, pestana Graficas)
-- Borra una vista guardada del usuario. Si no existe o no es suya: THROW 50404 (el backend responde 404).
-- Preferencia personal: no se audita. Re-ejecutable (CREATE OR ALTER).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_grafica_borrar
    @usuario_id UNIQUEIDENTIFIER,
    @grafica_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DELETE FROM dbo.GraficasGuardadas WHERE grafica_id = @grafica_id AND usuario_id = @usuario_id;
    IF @@ROWCOUNT = 0
        THROW 50404, N'La vista no existe.', 1;
END
GO
