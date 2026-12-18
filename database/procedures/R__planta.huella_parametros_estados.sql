SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.huella_parametros_estados.sql   (F07, esquema nuevo v2)
-- ESCRITA, SIN APLICAR. Huella (SHA-256) de todo lo que decide el calculo de estados, leida de v2:
--   parametros vigentes (sistema.Parametros: PORCENTAJE_EVENTO, TOLERANCIA_HUECO_MIN, CORRIENTE_CERO_MAX) + cuantos cambios llevan,
--   umbrales generales (red.Variables.ajustes: UMBRAL_MIN / UMBRAL_MAX / HABILITADO; antes ConfiguracionVariables),
--   umbrales por modelo/inversor (red.Umbrales), intervenciones que reinician el ciclo (mantenimiento.Intervenciones, tabla del dia 3),
--   posturas ACOSTADO (bandeja.EventosInversor tipo POSTURA) y la version del algoritmo de planta.recalcular_estados_equipo.
-- Misma logica que dbo.fn_vx_estados_parametros. Al cambiar una regla del recalculo, subir VERSION_ALGORITMO.
-- Tabla del dia 3 usada (nombre destino de ESQUEMA_67_TABLAS.md): mantenimiento.Intervenciones (reinicia_ciclo, creado_en), SUPUESTO: igual que la vieja.
-- ============================================================
CREATE OR ALTER FUNCTION planta.huella_parametros_estados()
RETURNS VARBINARY(32)
AS
BEGIN
    DECLARE @VERSION_ALGORITMO VARCHAR(10) = 'v3';   -- v3: la postura ACOSTADO tambien marca evento (V039)
    DECLARE @t DATETIME2(3) = SYSUTCDATETIME();

    DECLARE @calculo NVARCHAR(4000) = CONCAT(
        N'PE=', (SELECT TOP (1) p.valor FROM sistema.Parametros p
                 WHERE p.clave = 'PORCENTAJE_EVENTO' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL
                   AND p.vigente_desde <= @t AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t) ORDER BY p.vigente_desde DESC),
        N';TH=', (SELECT TOP (1) p.valor FROM sistema.Parametros p
                  WHERE p.clave = 'TOLERANCIA_HUECO_MIN' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL
                    AND p.vigente_desde <= @t AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t) ORDER BY p.vigente_desde DESC),
        N';CC=', (SELECT TOP (1) p.valor FROM sistema.Parametros p
                  WHERE p.clave = 'CORRIENTE_CERO_MAX' AND p.ambito = 'GLOBAL' AND p.ambito_id IS NULL
                    AND p.vigente_desde <= @t AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t) ORDER BY p.vigente_desde DESC),
        N';H=', (SELECT CONCAT(COUNT(*), N'/', ISNULL(MAX(p.parametro_num), 0))
                 FROM sistema.Parametros p
                 WHERE p.clave IN ('PORCENTAJE_EVENTO', 'TOLERANCIA_HUECO_MIN', 'CORRIENTE_CERO_MAX')));

    -- Umbrales generales: viven en red.Variables.ajustes (JSON). OPENJSON solo se aplica a JSON valido.
    DECLARE @umbrales NVARCHAR(4000) = (
        SELECT STRING_AGG(CONCAT(v.variable_num, N':', j.[key], N'=', j.[value]), N';') WITHIN GROUP (ORDER BY v.variable_num, j.[key])
        FROM red.Variables v
        CROSS APPLY OPENJSON(CASE WHEN ISJSON(v.ajustes) = 1 THEN v.ajustes ELSE N'{}' END) j
        WHERE j.[key] IN (N'UMBRAL_MIN', N'UMBRAL_MAX', N'HABILITADO'));
    DECLARE @por_inversor NVARCHAR(200) = (SELECT CONCAT(COUNT(*), N'/', ISNULL(MAX(umbral_num), 0)) FROM red.Umbrales);
    DECLARE @intervenciones NVARCHAR(200) = (
        SELECT CONCAT(COUNT(*), N'/', ISNULL(CONVERT(VARCHAR(30), MAX(creado_en), 126), N''))
        FROM mantenimiento.Intervenciones WHERE reinicia_ciclo = 1);
    DECLARE @posturas NVARCHAR(200) = (
        SELECT CONCAT(COUNT(*), N'/', ISNULL(MAX(evento_id), 0), N'/', ISNULL(CONVERT(VARCHAR(30), MAX(fin), 126), N''))
        FROM bandeja.EventosInversor WHERE tipo = 'POSTURA' AND postura = 'ACOSTADO');

    RETURN HASHBYTES('SHA2_256', CONCAT(@VERSION_ALGORITMO, N'|', @calculo, N'|', @umbrales, N'|', @por_inversor, N'|', @intervenciones, N'|', @posturas));
END
GO
