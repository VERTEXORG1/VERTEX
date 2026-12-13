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
-- R__vw_PerfilesRegistros_v2.sql  (F07, esquema v2; version de dbo.PerfilesRegistros)  ESCRITA, SIN APLICAR.
-- Un perfil de registros por modelo de inversor (v2.ModelosInversor). Vista dbo.PerfilesRegistros_v2.
-- CAMBIOS: perfil_id (guid fabricado del modelo) -> perfil_id SMALLINT = modelo_inversor_id; PerfilesRegistros_V012 esta eliminada: codigo
--   siempre sale del modelo (UPPER, espacios -> _), descripcion = notas del modelo; creado_en ya no existe. REVERSA: DROP VIEW dbo.PerfilesRegistros_v2;
-- ============================================================
CREATE OR ALTER VIEW dbo.PerfilesRegistros_v2
AS
SELECT m.modelo_inversor_id                                             AS perfil_id,
       CAST(UPPER(REPLACE(m.modelo, N' ', N'_')) AS VARCHAR(30))        AS codigo,
       CAST(m.modelo AS NVARCHAR(100))                                  AS modelo_inversor,
       m.notas                                                          AS descripcion
FROM v2.ModelosInversor m;
GO
