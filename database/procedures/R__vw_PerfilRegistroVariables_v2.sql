SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__vw_PerfilRegistroVariables_v2.sql  (F07, esquema v2; version de dbo.PerfilRegistroVariables)  ESCRITA, SIN APLICAR.
-- Variables que lee cada perfil (modelo de inversor): registros vigentes de v2.MapaRegistrosInversor. Vista dbo.PerfilRegistroVariables_v2.
-- CAMBIOS: perfil_id guid -> SMALLINT (= modelo_inversor_id, igual que dbo.PerfilesRegistros_v2); variable_id guid -> variable_num SMALLINT.
-- REVERSA: DROP VIEW dbo.PerfilRegistroVariables_v2;
-- ============================================================
CREATE OR ALTER VIEW dbo.PerfilRegistroVariables_v2
AS
SELECT r.modelo_inversor_id AS perfil_id, r.variable_num
FROM v2.MapaRegistrosInversor r
WHERE r.vigente_hasta IS NULL;
GO
