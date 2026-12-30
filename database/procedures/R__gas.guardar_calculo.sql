SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.guardar_calculo.sql  (V111)
-- Reemplaza en una transaccion los resultados del calculo desde @desde (inclusive): borra ajustes y calculos con instante >= @desde e inserta los nuevos.
-- Lo llama solo el servidor. Nunca toca lo anotado.
-- @ajustes: [{"ref":1,"instante":"...","desde":"...","factor_consumo":1, ... ,"motor_version":"..."}]  (ref: numero local para enlazar)
-- punto_partida (obligatorio en cada ajuste): objeto JSON, no texto, con el estado exacto del motor justo despues de esa lectura.
-- @calculos: [{"equipo":"GLP-T2","instante":"...","nivel":0, ... ,"ajuste_ref":1}]  (o "ajuste_id" de un ajuste anterior a @desde que se conserva)
-- El ajuste de una fila debe ser el ultimo de instante <= al de la fila: si una fila que se conserva apunta a un ajuste que se borra, la FK
-- rechaza todo. 50400 dato no valido. REVERSA: DROP PROCEDURE gas.guardar_calculo;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.guardar_calculo
    @desde    DATETIME2(0),
    @ajustes  NVARCHAR(MAX) = N'[]',
    @calculos NVARCHAR(MAX) = N'[]'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @desde IS NULL OR ISJSON(@ajustes) <> 1 OR ISJSON(@calculos) <> 1 OR @ajustes IS NULL OR @calculos IS NULL
        THROW 50400, N'Faltan el instante o las listas de resultados.', 1;

    SELECT * INTO #a
    FROM OPENJSON(@ajustes) WITH (ref INT, instante DATETIME2(0), desde DATETIME2(0), factor_consumo FLOAT, factor_calor FLOAT,
        var_consumo FLOAT, var_cruzada FLOAT, var_calor FLOAT, dif_nivel FLOAT, dif_psi FLOAT, estado VARCHAR(20),
        motivo NVARCHAR(400), motor_version VARCHAR(80), punto_partida NVARCHAR(MAX) AS JSON);
    SELECT * INTO #c
    FROM OPENJSON(@calculos) WITH (equipo VARCHAR(30), instante DATETIME2(0), nivel DECIMAL(5, 2), nivel_bajo DECIMAL(5, 2), nivel_alto DECIMAL(5, 2),
        presion_psi DECIMAL(5, 1), presion_baja DECIMAL(5, 1), presion_alta DECIMAL(5, 1), capa_psi DECIMAL(5, 1), temperatura_c DECIMAL(4, 1),
        mezcla_propano DECIMAL(4, 1), caudal_gal_h DECIMAL(7, 1), ajuste_ref INT, ajuste_id BIGINT);

    IF EXISTS (SELECT 1 FROM #a WHERE ref IS NULL OR instante IS NULL OR instante < @desde OR motor_version IS NULL OR punto_partida IS NULL)
       OR EXISTS (SELECT ref FROM #a GROUP BY ref HAVING COUNT(*) > 1)
        THROW 50400, N'Un ajuste no es valido.', 1;
    IF EXISTS (SELECT 1 FROM #c c LEFT JOIN planta.Equipos e ON e.codigo = c.equipo
               WHERE e.equipo_num IS NULL OR c.instante IS NULL OR c.instante < @desde
                  OR (c.ajuste_ref IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #a a WHERE a.ref = c.ajuste_ref)))
        THROW 50400, N'Un calculo no es valido.', 1;

    BEGIN TRANSACTION;
    DECLARE @bloqueo INT;
    EXEC @bloqueo = sys.sp_getapplock @Resource = N'gas.calculo', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 30000;
    IF @bloqueo < 0 THROW 50409, N'Hay otro calculo guardandose.', 1;

    DELETE FROM gas.CalculosTanque WHERE instante >= @desde;
    DELETE FROM gas.AjustesCalculo WHERE instante >= @desde;
    INSERT INTO gas.AjustesCalculo (instante, desde, factor_consumo, factor_calor, var_consumo, var_cruzada, var_calor, dif_nivel, dif_psi, estado, motivo, motor_version, punto_partida)
    SELECT instante, desde, factor_consumo, factor_calor, var_consumo, var_cruzada, var_calor, dif_nivel, dif_psi, estado, motivo, motor_version, punto_partida FROM #a;

    -- instante es unico en los ajustes: sirve para enlazar el numero local con el ajuste_id
    INSERT INTO gas.CalculosTanque (equipo_num, instante, nivel, nivel_bajo, nivel_alto, presion_psi, presion_baja, presion_alta, capa_psi,
                                    temperatura_c, mezcla_propano, caudal_gal_h, ajuste_id)
    SELECT e.equipo_num, c.instante, c.nivel, c.nivel_bajo, c.nivel_alto, c.presion_psi, c.presion_baja, c.presion_alta, c.capa_psi,
           c.temperatura_c, c.mezcla_propano, c.caudal_gal_h, ISNULL(g.ajuste_id, c.ajuste_id)
    FROM #c c
    JOIN planta.Equipos e ON e.codigo = c.equipo
    LEFT JOIN #a a ON a.ref = c.ajuste_ref
    LEFT JOIN gas.AjustesCalculo g ON g.instante = a.instante;
    COMMIT TRANSACTION;
    SELECT (SELECT COUNT(*) FROM #a) AS ajustes, (SELECT COUNT(*) FROM #c) AS calculos;
END
GO
