SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_opcion_captura_leer.sql
-- Opcion de captura vigente (V011). Solo lectura.
-- Devuelve: opcion ('A' | 'B'), desde (hora UTC del ultimo cambio).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_opcion_captura_leer
AS
BEGIN
    SET NOCOUNT ON;

    SELECT CAST(valor AS VARCHAR(1)) AS opcion, actualizado_en AS desde
    FROM dbo.ConfiguracionSistema
    WHERE clave = 'OPCION_CAPTURA';
END
GO
