SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.leer_opcion_captura.sql  (F07, esquema v2; requiere V072 sistema.Parametros)
-- Opcion de captura vigente (A | B). Solo lectura. Devuelve: opcion, desde (UTC, inicio de la vigencia abierta).
-- ConfiguracionSistema + ParametrosHistorial -> sistema.Parametros: la fila GLOBAL abierta (vigente_hasta IS NULL) ES el valor.
-- Sin firma nueva. Sin fila = sin resultado (igual que antes cuando faltaba la clave).
-- ============================================================
CREATE OR ALTER PROCEDURE red.leer_opcion_captura
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP (1) CAST(p.valor AS VARCHAR(1)) AS opcion, p.vigente_desde AS desde
    FROM sistema.Parametros p
    WHERE p.clave = 'OPCION_CAPTURA' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL AND p.vigente_hasta IS NULL
    ORDER BY p.vigente_desde DESC;
END
GO
