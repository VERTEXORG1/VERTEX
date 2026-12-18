SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.lecturas_equipo.sql  (F07, esquema v2; version de R__fn_vx_lecturas_equipo.sql)  ESCRITA, SIN APLICAR.
-- Lecturas de un equipo en un rango como filas (variable, valor, instante), despivotando la tabla ancha red.LecturasInversor5Min con las variables de red.Variables.
-- CAMBIOS: @equipo_id guid -> @equipo_num SMALLINT; dbo.Mediciones esta ELIMINADA: solo queda la tabla ancha; variable_id -> variable_num SMALLINT;
--   inversor_id guid -> inversor_num SMALLINT (antes NULL en las filas de Mediciones; ahora siempre trae valor). Columnas: variable_num, valor, event_time, inversor_num.
-- La usan sp_vx_estados_recalcular y sp_vx_resumen_estados. Re-ejecutable. REVERSA: DROP FUNCTION red.lecturas_equipo;
-- ============================================================
CREATE OR ALTER FUNCTION red.lecturas_equipo
(
    @equipo_num SMALLINT,
    @desde      DATETIME2(3),
    @hasta      DATETIME2(3)
)
RETURNS TABLE
AS
RETURN
    SELECT v.variable_num, CAST(u.valor AS DECIMAL(18, 6)) AS valor, CAST(l.instante AS DATETIME2(3)) AS event_time, l.inversor_num
    FROM red.LecturasInversor5Min l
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
    JOIN red.Variables v ON v.codigo = u.codigo
    WHERE l.equipo_num = @equipo_num AND l.instante >= @desde AND l.instante <= @hasta AND u.valor IS NOT NULL;
GO
