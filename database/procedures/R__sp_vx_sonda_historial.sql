SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_sonda_historial.sql
-- Historial de asignaciones de una sonda, de la mas reciente a la mas antigua
-- (V011). Solo lectura. Sonda inexistente: 50404.
-- Devuelve: rom, cero, desde, hasta (NULL = abierta), motivo, usuario.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_sonda_historial
    @rom VARCHAR(16)
AS
BEGIN
    SET NOCOUNT ON;

    SET @rom = UPPER(LTRIM(RTRIM(@rom)));
    DECLARE @sonda_id UNIQUEIDENTIFIER = (SELECT sonda_id FROM dbo.Sondas WHERE rom = @rom);
    IF @sonda_id IS NULL
        THROW 50404, N'La sonda no esta registrada.', 1;

    SELECT @rom AS rom, e.codigo AS cero, a.desde, a.hasta, a.motivo, u.username AS usuario, fm.codigo AS funcion
    FROM dbo.AsignacionSondaCero a
    JOIN dbo.Equipos e ON e.equipo_id = a.equipo_id
    LEFT JOIN dbo.Usuarios u ON u.usuario_id = a.usuario_id
    LEFT JOIN dbo.FuncionesMotor fm ON fm.funcion_motor_id = a.funcion_motor_id
    WHERE a.sonda_id = @sonda_id
    ORDER BY a.desde DESC, a.hasta DESC;
END
GO
