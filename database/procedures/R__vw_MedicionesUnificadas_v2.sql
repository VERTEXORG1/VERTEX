SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__vw_MedicionesUnificadas_v2.sql  (F07, esquema v2)
-- Mediciones por variable despivotadas de la tabla ancha. Misma logica que la segunda mitad de dbo.vw_MedicionesUnificadas.
-- CAMBIOS: la tabla Mediciones esta ELIMINADA en v2, asi que la vista queda SOLO con v2.LecturasInversor5min (se pierde el UNION ALL).
--   Columnas: medicion_id (siempre NULL) y variable_id/equipo_id guid -> variable_num (v2.Variables) y equipo_num; motor_id era siempre
--   NULL en esta mitad y se quita. Mismas 6 variables (CORRIENTE_MOTOR, VOLTAJE_MOTOR, FRECUENCIA_SALIDA, POTENCIA_MOT, TEMPERATURA_MOT,
--   ESTADO_MOTOR) con las mismas escalas. calidad / provenance / modificada igual (modificada = 0: no hay edicion de lecturas).
-- Re-ejecutable (CREATE OR ALTER VIEW).
-- ============================================================
CREATE OR ALTER VIEW dbo.vw_MedicionesUnificadas_v2 AS
SELECT v.variable_num, l.equipo_num, l.sonda_id, l.inversor_num,
       CAST(u.valor AS DECIMAL(18, 6)) AS valor, v.unidad,
       CAST(l.instante AS DATETIME2(3)) AS event_time,
       CAST(l.instante AS DATETIME2(3)) AS received_time,
       CAST(CASE l.origen WHEN 1 THEN 'REAL' ELSE 'SIMULADA' END AS VARCHAR(20)) AS provenance,
       CAST(CASE WHEN l.calidad = 0 THEN 'BUENA' ELSE 'DUDOSA' END AS VARCHAR(20)) AS calidad,
       CAST(0 AS BIT) AS modificada
FROM v2.LecturasInversor5min l
CROSS APPLY (VALUES
    ('CORRIENTE_MOTOR',   l.corr_prom_ca / 100.0),
    ('VOLTAJE_MOTOR',     l.volt_sal_prom_dv / 10.0),
    ('FRECUENCIA_SALIDA', l.frec_prom_chz / 100.0),
    ('POTENCIA_MOT',      l.pot_prom_w / 1000.0),
    ('TEMPERATURA_MOT',   l.temp_motor_prom_dc / 10.0),
    ('ESTADO_MOTOR',      CASE WHEN l.seg_marcha > 0 THEN 1.0 ELSE 0.0 END)
) AS u (codigo, valor)
JOIN v2.Variables v ON v.codigo = u.codigo
WHERE u.valor IS NOT NULL;
GO
