SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.listar_calculos.sql  (V111)
-- Calculo de la estacion de GLP en [@desde, @hasta) (UTC): 1) filas de gas.CalculosTanque por instante y equipo; 2) gas.AjustesCalculo
-- (sin punto_partida) por instante. Area INSUMOS_GAS VER o EDITAR (50403). 50400 rango no valido. Sin escrituras.
-- REVERSA: DROP PROCEDURE gas.listar_calculos;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.listar_calculos
    @actor_id UNIQUEIDENTIFIER,
    @desde    DATETIME2(0),
    @hasta    DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    IF seguridad.nivel_area(@actor_id, 'INSUMOS_GAS') NOT IN ('VER', 'EDITAR') THROW 50403, N'No tienes permiso para esta accion.', 1;
    IF @desde IS NULL OR @hasta IS NULL OR @hasta <= @desde THROW 50400, N'El rango no es valido: el fin debe ser posterior al inicio.', 1;

    SELECT e.codigo AS equipo_codigo, c.*
    FROM gas.CalculosTanque c
    JOIN planta.Equipos e ON e.equipo_num = c.equipo_num
    WHERE c.instante >= @desde AND c.instante < @hasta
    ORDER BY c.instante, e.codigo;

    SELECT ajuste_id, instante, desde, factor_consumo, factor_calor, var_consumo, var_cruzada, var_calor, dif_nivel, dif_psi,
           estado, motivo, motor_version, calculado_en
    FROM gas.AjustesCalculo
    WHERE instante >= @desde AND instante < @hasta
    ORDER BY instante;
END
GO
