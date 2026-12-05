SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_produccion_config_leer.sql (y R__sp_vx_produccion_config_cambiar.sql)
-- Umbrales del Programa de produccion en ConfiguracionSistema (V015):
--   PROD_ESPERA_PAQUETE_MIN      1..240  minutos de espera del primer paquete tras el clic
--   PROD_FORMATO_TOLERANCIA_PCT  1..100  % arriba y abajo de la huella del formato
--   PROD_FORMATO_PAQUETES        1..100  paquetes seguidos fuera del rango para avisar
--   PROD_HUECO_MAX_MIN           1..240  tope del tiempo entre lecturas (horas y A·h)
-- sp_vx_produccion_config_leer: clave, valor, descripcion, actualizado_en, actualizado_por.
-- sp_vx_produccion_config_cambiar: solo ADMINISTRADOR (50403); valor entero en su
--   rango (50400); audita PROD_UMBRAL_CAMBIAR con antes/despues. La clave la pide el backend.
-- [S2] El valor sale de dbo.fn_vx_parametro (ParametrosHistorial GLOBAL vigente, luego ConfiguracionSistema), la misma
--      fuente que usan los demas procedimientos; las filas y columnas son las de siempre.
-- Re-ejecutable.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_config_leer
AS
BEGIN
    SET NOCOUNT ON;
    SELECT c.clave, ISNULL(CAST(dbo.fn_vx_parametro(c.clave, 'GLOBAL', NULL, NULL) AS NVARCHAR(1000)), c.valor) AS valor, c.descripcion, c.actualizado_en, u.username AS actualizado_por
    FROM dbo.ConfiguracionSistema c
    LEFT JOIN dbo.Usuarios u ON u.usuario_id = c.actualizado_por
    WHERE c.clave IN ('PROD_ESPERA_PAQUETE_MIN', 'PROD_FORMATO_TOLERANCIA_PCT', 'PROD_FORMATO_PAQUETES', 'PROD_HUECO_MAX_MIN')
    ORDER BY CASE c.clave WHEN 'PROD_ESPERA_PAQUETE_MIN' THEN 1 WHEN 'PROD_HUECO_MAX_MIN' THEN 2
                          WHEN 'PROD_FORMATO_TOLERANCIA_PCT' THEN 3 ELSE 4 END;
END
GO

