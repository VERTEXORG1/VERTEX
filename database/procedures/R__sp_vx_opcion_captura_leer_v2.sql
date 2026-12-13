SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_opcion_captura_leer_v2.sql  (F07, esquema v2; requiere V072 v2.Parametros)
-- Opcion de captura vigente (A | B). Solo lectura. Devuelve: opcion, desde (UTC, inicio de la vigencia abierta).
-- ConfiguracionSistema + ParametrosHistorial -> v2.Parametros: la fila GLOBAL abierta (vigente_hasta IS NULL) ES el valor.
-- Sin firma nueva. Sin fila = sin resultado (igual que antes cuando faltaba la clave).
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_opcion_captura_leer_v2
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP (1) CAST(p.valor AS VARCHAR(1)) AS opcion, p.vigente_desde AS desde
    FROM v2.Parametros p
    WHERE p.clave = 'OPCION_CAPTURA' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL AND p.vigente_hasta IS NULL
    ORDER BY p.vigente_desde DESC;
END
GO
