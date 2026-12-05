SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_lecturas_equipo.sql  (F07 · S2 · grupo B)
-- Lecturas de un CERO en un rango como filas (variable, valor, instante), de las dos fuentes:
--   * dbo.Mediciones                 (piloto: una fila por variable y registro)
--   * dbo.LecturasInversor5min       (tabla ancha de V020, despivotada con las columnas de dbo.Variables)
-- Es el mismo despivote de dbo.vw_MedicionesUnificadas, pero filtrable por equipo y rango, e incluye el
-- inversor_id (para dbo.fn_vx_umbral) y mas variables (bus DC, par, sobrecarga, pico) que pueden tener umbral.
-- [S2] La usan sp_vx_estados_recalcular y sp_vx_resumen_estados; no cambia ningun contrato.
-- Re-ejecutable (CREATE OR ALTER).
-- ============================================================
CREATE OR ALTER FUNCTION dbo.fn_vx_lecturas_equipo
(
    @equipo_id UNIQUEIDENTIFIER,
    @desde     DATETIME2(3),
    @hasta     DATETIME2(3)
)
RETURNS TABLE
AS
RETURN
    SELECT m.variable_id, m.valor, m.event_time, CAST(NULL AS UNIQUEIDENTIFIER) AS inversor_id
    FROM dbo.Mediciones m
    WHERE m.equipo_id = @equipo_id AND m.event_time >= @desde AND m.event_time <= @hasta
    UNION ALL
    SELECT v.variable_id, CAST(u.valor AS DECIMAL(18, 6)), CAST(l.instante AS DATETIME2(3)), i.inversor_id
    FROM dbo.Equipos e
    JOIN dbo.LecturasInversor5min l ON l.equipo_num = e.equipo_num AND l.equipo_num IS NOT NULL
                                   AND l.instante >= @desde AND l.instante <= @hasta
    JOIN dbo.Inversores i ON i.inversor_num = l.inversor_num
    CROSS APPLY (VALUES
        ('CORRIENTE_MOTOR',    l.corr_prom_ca / 100.0),
        ('VOLTAJE_MOTOR',      l.volt_sal_prom_dv / 10.0),
        ('FRECUENCIA_SALIDA',  l.frec_prom_chz / 100.0),
        ('POTENCIA_MOT',       l.pot_prom_w / 1000.0),
        ('TEMPERATURA_MOT',    l.temp_motor_prom_dc / 10.0),
        ('ESTADO_MOTOR',       CASE WHEN l.seg_marcha > 0 THEN 1.0 ELSE 0.0 END),
        ('BUS_DC',             CAST(l.bus_dc_prom_v AS FLOAT)),
        ('PAR_PCT',            l.par_prom_dpct / 10.0),
        ('SOBRECARGA_TERMICA', l.sobrecarga_max_dpct / 10.0),
        ('PICO_CORRIENTE',     l.corr_pico_arranque_ca / 100.0),
        ('T_DISIPADOR',        CAST(l.t_disipador_max_c AS FLOAT))
    ) AS u (codigo, valor)
    JOIN dbo.Variables v ON v.codigo = u.codigo
    WHERE e.equipo_id = @equipo_id AND u.valor IS NOT NULL;
GO
