SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- 34_revertir_V034.sql
-- Quita V034: (1) vw_EnergiaProductoLinea vuelve a la definicion de V026 (por lote cerrado y mes del programa), (2) los dos
-- disparadores vuelven a bloquear siempre, (3) borra sp_vx_produccion_corte_mes, (4) vacia ProduccionLoteMes y quita sus columnas nuevas.
-- Despues de correr esto hay que reinstalar las versiones ANTERIORES (git) de R__fn_vx_lote_equipo_mes, R__sp_vx_cierre_mes_archivar,
-- R__sp_vx_produccion_lote_cerrar y R__sp_vx_compilacion_mensual (git checkout de esos 4 archivos y volver a aplicarlos).
-- Ejecutar con un login con escritura. Idempotente.
-- ============================================================
SET NOCOUNT ON;
GO
IF OBJECT_ID('dbo.sp_vx_produccion_corte_mes', 'P') IS NOT NULL DROP PROCEDURE dbo.sp_vx_produccion_corte_mes;
GO
CREATE OR ALTER VIEW dbo.vw_EnergiaProductoLinea AS
SELECT
    l.producto_id,
    pr.nombre                                        AS producto,
    l.formato_id,
    f.codigo                                         AS formato,
    l.linea_id,
    ln.codigo                                        AS linea_codigo,
    mes = COALESCE(pm.mes, DATEFROMPARTS(YEAR(l.inicio_prog), MONTH(l.inicio_prog), 1)),
    lotes            = COUNT(*),
    lotes_corregidos = SUM(CASE WHEN c.version > 1 THEN 1 ELSE 0 END),
    kwh              = SUM(c.kwh_ceros),
    horas_marcha     = SUM(c.horas_marcha_ceros),
    m2_primera       = SUM(c.m2_censado_primera),
    m2_segunda       = SUM(c.m2_censado_segunda),
    m2_tercera       = SUM(c.m2_censado_tercera),
    m2_rotura        = SUM(c.m2_censado_rotura),
    m2_total         = SUM(c.m2_censado_primera + c.m2_censado_segunda + ISNULL(c.m2_censado_tercera, 0)),
    kwh_por_m2       = CAST(SUM(c.kwh_ceros) / NULLIF(SUM(c.m2_censado_primera + c.m2_censado_segunda + ISNULL(c.m2_censado_tercera, 0)), 0) AS DECIMAL(12, 4)),
    ceros_usados     = SUM(CAST(c.ceros_usados AS INT))
FROM dbo.ProduccionLotes l
JOIN (SELECT x.*, rn = ROW_NUMBER() OVER (PARTITION BY x.lote_id ORDER BY x.version DESC)
      FROM dbo.ProduccionLoteCierre x) c ON c.lote_id = l.lote_id AND c.rn = 1
JOIN dbo.ProduccionProductos pr ON pr.producto_id = l.producto_id
JOIN dbo.ProduccionFormatos f   ON f.formato_id = l.formato_id
LEFT JOIN dbo.Lineas ln         ON ln.linea_id = l.linea_id
LEFT JOIN dbo.ProgramasMensuales pm ON pm.programa_id = l.programa_id
GROUP BY l.producto_id, pr.nombre, l.formato_id, f.codigo, l.linea_id, ln.codigo,
         COALESCE(pm.mes, DATEFROMPARTS(YEAR(l.inicio_prog), MONTH(l.inicio_prog), 1));
GO
IF OBJECT_ID('dbo.CortesEnergia', 'V') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_CortesVista_no_borrar ON dbo.CortesEnergia INSTEAD OF DELETE AS
    BEGIN THROW 50400, N''El historial de cortes de energia no se borra.'', 1; END');
GO
IF OBJECT_ID('dbo.IntervalosFuncionamiento', 'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_IntFun_congelada ON dbo.IntervalosFuncionamiento INSTEAD OF INSERT AS
    BEGIN THROW 50401, N''IntervalosFuncionamiento esta congelada (V021): la marcha sale de SesionesMarcha.'', 1; END');
GO
-- ProduccionLoteMes: se vacia (las filas del corte no sirven con la forma anterior) y se quitan las columnas
DELETE FROM dbo.ProduccionLoteMes;
GO
IF COL_LENGTH('dbo.ProduccionLoteMes', 'desde') IS NOT NULL
    ALTER TABLE dbo.ProduccionLoteMes DROP COLUMN desde, hasta, tramos, equipos, ceros, equipos_lista, kwh_total,
                                                  horas_marcha_ceros, tarifa_cop_kwh, estado_lote;
GO
PRINT '-- V034 revertida: reinstala las versiones anteriores (git) de fn_vx_lote_equipo_mes, cierre_mes_archivar, lote_cerrar y compilacion_mensual.';
GO
