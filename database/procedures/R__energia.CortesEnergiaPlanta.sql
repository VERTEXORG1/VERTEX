SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__energia.CortesEnergiaPlanta.sql   (F07, esquema nuevo v2; requiere V053 red.EventosRed)
-- ESCRITA, SIN APLICAR. Version v2 de dbo.CortesEnergia: los cortes de energia de PLANTA, ahora filas de red.EventosRed
-- (tipo ENERGIA, clase ENERGIA_PLANTA). Mismas columnas que la vista vieja, salvo:
--   corte_id  era un GUID armado con el interrupcion_id; ahora es el evento_red_id (BIGINT).
--   ceros_afectados = inversores_en_marcha (antes puntos_en_marcha); ceros = nota; registrado_en = inicio.
-- Solo lectura. Los triggers de insercion/no-borrar de la vista vieja (TR_CortesVista_*) NO se crean aqui (otro encargo).
-- Nombre: energia.CortesEnergiaPlanta (convencion _v2 de los objetos de codigo; la vista vieja dbo.CortesEnergia no se toca).
-- ============================================================
CREATE OR ALTER VIEW energia.CortesEnergiaPlanta
AS
SELECT e.evento_red_id                      AS corte_id,
       e.inicio,
       e.fin,
       e.duracion_min,
       CAST(e.inversores_en_marcha AS INT)  AS ceros_afectados,
       CAST(e.nota AS NVARCHAR(MAX))        AS ceros,
       e.inicio                             AS registrado_en
FROM red.EventosRed e
WHERE e.tipo = 'ENERGIA' AND e.clase = 'ENERGIA_PLANTA';
GO
