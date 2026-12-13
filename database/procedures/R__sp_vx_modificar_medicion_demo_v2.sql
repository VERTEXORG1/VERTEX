SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_modificar_medicion_demo_v2.sql  (F07, esquema v2)  --  RETIRO (no se reescribe)
-- El procedimiento viejo modifica una fila de dbo.Mediciones (provenance SIMULADA, solo VERTEX_DEMO) y guarda el original en
-- dbo.MedicionesModificacion. Ambas tablas estan ELIMINADAS en v2; v2.LecturasInversor5min no tiene identificador de medicion,
-- ni columna de modificacion, ni tabla de originales. El backend NO lo llama (sin referencias en apps/backend), VERTEX_DEMO se borrara
-- y la regla vigente es corregir el dato sembrado directo, sin historial (memoria "errores de minado se corrigen directo").
-- DECISION: retirar. Este archivo solo asegura que no exista la version _v2 (idempotente). El dbo.sp_vx_modificar_medicion_demo viejo
--   se deja como esta mientras exista dbo; se borra en la fase de limpieza de dbo.
-- Alternativa descartada: reescribirlo sobre v2.LecturasInversor5min (UPDATE directo de una columna por (instante, inversor_num) y
--   auditoria en v2.Auditoria). Exigiria permiso DEMO_MODIFICAR_MEDICION, columna a elegir y un lugar para el valor original que v2 no tiene.
-- ============================================================
IF OBJECT_ID(N'dbo.sp_vx_modificar_medicion_demo_v2', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_vx_modificar_medicion_demo_v2;
GO
