SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_sondas_listar.sql
-- Lista las sondas con su asignacion abierta (V011). Solo lectura.
-- @incluir_baja = 0 oculta las dadas de baja.
-- Devuelve: rom, alias, estado, cero (NULL si no esta asignada), desde (de la asignacion abierta); al final: funcion (V018).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_sondas_listar
    @incluir_baja BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    SELECT s.rom, s.alias, s.estado, e.codigo AS cero, a.desde, fm.codigo AS funcion
    FROM dbo.Sondas s
    LEFT JOIN dbo.AsignacionSondaCero a ON a.sonda_id = s.sonda_id AND a.hasta IS NULL
    LEFT JOIN dbo.Equipos e         ON e.equipo_id = a.equipo_id
    LEFT JOIN dbo.FuncionesMotor fm     ON fm.funcion_motor_id = a.funcion_motor_id
    WHERE @incluir_baja = 1 OR s.estado = 'activa'
    ORDER BY s.rom;
END
GO
