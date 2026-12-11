SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__fn_vx_estados_parametros.sql
-- Huella (SHA-256) de todo lo que decide el calculo de estados: los parametros vigentes (dbo.fn_vx_parametro),
-- los umbrales generales (ConfiguracionVariables), los umbrales por modelo/inversor (UmbralesInversor), el historial
-- de parametros de esas claves, las intervenciones que reinician el ciclo y la version del algoritmo de
-- dbo.sp_vx_estados_recalcular. Si cambia, la cache (V008) se recalcula entera en la siguiente consulta.
--
-- [S2] VERSION_ALGORITMO v2: un hueco > TOLERANCIA_HUECO_MIN es SIN_SENAL (ya no MANTENIMIENTO) y no reinicia el ciclo;
-- el ciclo solo se reinicia con una IntervencionesMantenimiento con reinicia_ciclo = 1; los parametros y umbrales se
-- evaluan en el instante de cada lectura (fn_vx_parametro / fn_vx_umbral).
-- Al cambiar una regla en sp_vx_estados_recalcular, subir VERSION_ALGORITMO.
-- Re-ejecutable (CREATE OR ALTER).
-- ============================================================

SET NOCOUNT ON;
GO

CREATE OR ALTER FUNCTION dbo.fn_vx_estados_parametros()
RETURNS VARBINARY(32)
AS
BEGIN
    DECLARE @VERSION_ALGORITMO VARCHAR(10) = 'v3';   -- [V039] v3: la postura ACOSTADO tambien marca evento

    DECLARE @calculo NVARCHAR(4000) = CONCAT(
        N'PE=', dbo.fn_vx_parametro('PORCENTAJE_EVENTO', 'GLOBAL', NULL, NULL),
        N';TH=', dbo.fn_vx_parametro('TOLERANCIA_HUECO_MIN', 'GLOBAL', NULL, NULL),
        N';CC=', dbo.fn_vx_parametro('CORRIENTE_CERO_MAX', 'GLOBAL', NULL, NULL),
        N';H=', (SELECT CONCAT(COUNT(*), N'/', ISNULL(MAX(param_hist_id), 0))
                 FROM dbo.ParametrosHistorial
                 WHERE clave IN ('PORCENTAJE_EVENTO', 'TOLERANCIA_HUECO_MIN', 'CORRIENTE_CERO_MAX')));
    DECLARE @umbrales NVARCHAR(4000) = (
        SELECT STRING_AGG(CONCAT(CONVERT(CHAR(36), variable_id), N':', clave, N'=', valor), N';')
               WITHIN GROUP (ORDER BY variable_id, clave)
        FROM dbo.ConfiguracionVariables
        WHERE clave IN ('UMBRAL_MIN', 'UMBRAL_MAX', 'HABILITADO')
    );
    DECLARE @por_inversor NVARCHAR(200) = (SELECT CONCAT(COUNT(*), N'/', ISNULL(MAX(umbral_id), 0)) FROM dbo.UmbralesInversor);
    DECLARE @intervenciones NVARCHAR(200) = (
        SELECT CONCAT(COUNT(*), N'/', ISNULL(CONVERT(VARCHAR(30), MAX(creado_en), 126), N''))
        FROM dbo.IntervencionesMantenimiento WHERE reinicia_ciclo = 1);

    DECLARE @posturas NVARCHAR(200) = (SELECT CONCAT(COUNT(*), N'/', ISNULL(MAX(postura_id), 0), N'/', ISNULL(CONVERT(VARCHAR(30), MAX(fin), 126), N'')) FROM dbo.EventosPostura WHERE postura = 'ACOSTADO');

    RETURN HASHBYTES('SHA2_256', CONCAT(@VERSION_ALGORITMO, N'|', @calculo, N'|', @umbrales, N'|', @por_inversor, N'|', @intervenciones, N'|', @posturas));
END
GO
