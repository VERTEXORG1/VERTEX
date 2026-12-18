SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.PerfilRegistroVariables.sql  (F07, esquema v2; version de dbo.PerfilRegistroVariables)  ESCRITA, SIN APLICAR.
-- Variables que lee cada perfil (modelo de inversor): registros vigentes de red.MapaRegistrosInversor. Vista red.PerfilRegistroVariables.
-- CAMBIOS: perfil_id guid -> SMALLINT (= modelo_inversor_id, igual que red.PerfilesRegistros); variable_id guid -> variable_num SMALLINT.
-- REVERSA: DROP VIEW red.PerfilRegistroVariables;
-- ============================================================
CREATE OR ALTER VIEW red.PerfilRegistroVariables
AS
SELECT r.modelo_inversor_id AS perfil_id, r.variable_num
FROM red.MapaRegistrosInversor r
WHERE r.vigente_hasta IS NULL;
GO
