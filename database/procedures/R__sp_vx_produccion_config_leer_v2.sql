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
-- R__sp_vx_produccion_config_leer_v2.sql  (F07, esquema v2; version de R__sp_vx_produccion_config_leer.sql)
-- ESCRITA, SIN APLICAR. Lee los 4 umbrales PROD_* de la fila GLOBAL abierta de v2.Parametros. Mismas columnas: clave, valor, descripcion, actualizado_en
-- (= vigente_desde), actualizado_por (username de cambiado_por). Solo lectura. REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_config_leer_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_config_leer_v2
AS
BEGIN
    SET NOCOUNT ON;
    SELECT p.clave, p.valor, p.descripcion, p.vigente_desde AS actualizado_en, u.username AS actualizado_por
    FROM v2.Parametros p
    LEFT JOIN v2.Usuarios u ON u.usuario_id = p.cambiado_por
    WHERE p.ambito = 'GLOBAL' AND p.ambito_id IS NULL AND p.vigente_hasta IS NULL
      AND p.clave IN ('PROD_ESPERA_PAQUETE_MIN', 'PROD_FORMATO_TOLERANCIA_PCT', 'PROD_FORMATO_PAQUETES', 'PROD_HUECO_MAX_MIN')
    ORDER BY CASE p.clave WHEN 'PROD_ESPERA_PAQUETE_MIN' THEN 1 WHEN 'PROD_HUECO_MAX_MIN' THEN 2
                          WHEN 'PROD_FORMATO_TOLERANCIA_PCT' THEN 3 ELSE 4 END;
END
GO

SET NOEXEC OFF;
GO
