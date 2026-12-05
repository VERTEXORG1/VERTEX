SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_opcion_captura_leer.sql
-- Opcion de captura vigente (V011). Solo lectura.
-- Devuelve: opcion ('A' | 'B'), desde (hora UTC del ultimo cambio).
-- [S2] La opcion sale de dbo.fn_vx_parametro (ParametrosHistorial, V019); desde = inicio de su vigencia.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_opcion_captura_leer
AS
BEGIN
    SET NOCOUNT ON;

    SELECT CAST(dbo.fn_vx_parametro('OPCION_CAPTURA', 'GLOBAL', NULL, NULL) AS VARCHAR(1)) AS opcion,
           ISNULL((SELECT MAX(p.vigente_desde) FROM dbo.ParametrosHistorial p
                   WHERE p.clave = 'OPCION_CAPTURA' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL AND p.vigente_hasta IS NULL),
                  c.actualizado_en) AS desde
    FROM dbo.ConfiguracionSistema c
    WHERE c.clave = 'OPCION_CAPTURA';
END
GO
