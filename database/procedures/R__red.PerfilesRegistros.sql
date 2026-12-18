SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.PerfilesRegistros.sql  (F07, esquema v2; version de dbo.PerfilesRegistros)  ESCRITA, SIN APLICAR.
-- Un perfil de registros por modelo de inversor (red.ModelosInversor). Vista red.PerfilesRegistros.
-- CAMBIOS: perfil_id (guid fabricado del modelo) -> perfil_id SMALLINT = modelo_inversor_id; PerfilesRegistros_V012 esta eliminada: codigo
--   siempre sale del modelo (UPPER, espacios -> _), descripcion = notas del modelo; creado_en ya no existe. REVERSA: DROP VIEW red.PerfilesRegistros;
-- ============================================================
CREATE OR ALTER VIEW red.PerfilesRegistros
AS
SELECT m.modelo_inversor_id                                             AS perfil_id,
       CAST(UPPER(REPLACE(m.modelo, N' ', N'_')) AS VARCHAR(30))        AS codigo,
       CAST(m.modelo AS NVARCHAR(100))                                  AS modelo_inversor,
       m.notas                                                          AS descripcion
FROM red.ModelosInversor m;
GO
