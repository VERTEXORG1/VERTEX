SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__vw_LecturasInversor_v2.sql  (F07, esquema v2)
-- Lecturas de inversor de 5 min en unidades reales. Misma logica y mismas escalas que dbo.vw_LecturasInversor.
-- CAMBIOS: v2.LecturasInversor5min ya no tiene toma_num ni el inversor_num fisico: la toma vieja pasa a ser inversor_num (v2.Inversores).
--   Salen: toma_id, inversor_id, equipo_id (guid), toma_num. Entran: inversor_num (= toma vieja), sonda_id (sonda de la lectura, dada por la
--   funcion del motor de su inversor), equipo_num se conserva.
-- Re-ejecutable (CREATE OR ALTER VIEW).
-- ============================================================
CREATE OR ALTER VIEW dbo.vw_LecturasInversor_v2 AS
SELECT l.instante,
       l.inversor_num, l.equipo_num, l.sonda_id,
       l.seg_marcha, l.arranques, l.muestras, l.estado_bits, l.falla_bits,
       CAST(l.frec_ref_chz  / 100.0 AS DECIMAL(9, 2)) AS frec_ref_hz,
       CAST(l.frec_prom_chz / 100.0 AS DECIMAL(9, 2)) AS frec_prom_hz,
       CAST(l.frec_min_chz  / 100.0 AS DECIMAL(9, 2)) AS frec_min_hz,
       CAST(l.frec_max_chz  / 100.0 AS DECIMAL(9, 2)) AS frec_max_hz,
       l.frec_cambios,
       CAST(l.corr_prom_ca / 100.0 AS DECIMAL(9, 2)) AS corr_prom_a,
       CAST(l.corr_min_ca  / 100.0 AS DECIMAL(9, 2)) AS corr_min_a,
       CAST(l.corr_max_ca  / 100.0 AS DECIMAL(9, 2)) AS corr_max_a,
       CAST(l.corr_desv_ca / 100.0 AS DECIMAL(9, 2)) AS corr_desv_a,
       CAST(l.corr_pico_arranque_ca / 100.0 AS DECIMAL(9, 2)) AS corr_pico_arranque_a,
       CAST(l.volt_sal_prom_dv / 10.0 AS DECIMAL(9, 1)) AS volt_sal_prom_v,
       l.bus_dc_prom_v, l.bus_dc_min_v,
       CAST(l.pot_prom_w / 1000.0 AS DECIMAL(9, 3)) AS pot_prom_kw,
       CAST(l.pot_max_w  / 1000.0 AS DECIMAL(9, 3)) AS pot_max_kw,
       CAST(l.par_prom_dpct / 10.0 AS DECIMAL(9, 1)) AS par_prom_pct,
       CAST(l.sobrecarga_max_dpct / 10.0 AS DECIMAL(9, 1)) AS sobrecarga_max_pct,
       l.energia_wh,
       CAST(l.kwh_contador_dkwh / 10.0 AS DECIMAL(12, 1)) AS kwh_contador,
       l.horas_oper_contador, l.horas_vent_contador, l.arranques_contador,
       l.t_disipador_max_c, l.falla_codigo, l.alarma_codigo,
       CAST(l.temp_motor_prom_dc / 10.0 AS DECIMAL(9, 1)) AS temp_motor_prom_c,
       CAST(l.temp_motor_max_dc  / 10.0 AS DECIMAL(9, 1)) AS temp_motor_max_c,
       CAST(l.anomalia_idx_m / 1000.0 AS DECIMAL(9, 3)) AS anomalia_idx,
       l.atraso_min, l.calidad, l.origen
FROM v2.LecturasInversor5min l;
GO
