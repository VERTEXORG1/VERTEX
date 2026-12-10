SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- V034__corte_produccion_por_mes.sql   (F07 / S3, dec. 113-116)
-- Corte de produccion por mes, exacto y sin prorrateo:
--   1) ProduccionLoteMes (0 filas hoy) gana columnas: desde, hasta (trozo del lote dentro del mes), tramos, equipos, ceros,
--      equipos_lista, kwh_total (todos los equipos de la linea), horas_marcha_ceros, tarifa_cop_kwh y estado_lote.
--      kwh = kWh de los CEROS (igual que el cierre del lote); kwh_total = todos los equipos; costo_energia = kwh x tarifa del mes.
--      El detalle por equipo NO se duplica: ya vive en ProduccionLoteEquipo (sello lote x mes x equipo, V031).
--   2) vw_EnergiaProductoLinea pasa a leer ProduccionLoteMes: cada kWh y m2 cuenta en el MES REAL del corte, no en el del programa.
--   3) TR_CortesVista_no_borrar y TR_IntFun_congelada respetan dbo.fn_vx_modo_demo() (dec. 115), como los demas.
-- Mes de corte: va de las 05:00 UTC del dia 1 a las 05:00 UTC del dia 1 siguiente (23:59 Colombia del ultimo dia).
-- Los procedimientos (R__sp_vx_produccion_corte_mes, R__fn_vx_lote_equipo_mes, cierre de mes, cierre de lote, compilacion)
-- se instalan despues con CREATE OR ALTER. Reversa: scripts/34_revertir_V034.sql. Requiere V026, V030, V031, V033.
-- ============================================================

IF COL_LENGTH('dbo.ProduccionLoteMes', 'desde') IS NULL
    ALTER TABLE dbo.ProduccionLoteMes ADD
        desde              DATETIME2(3)   NULL,
        hasta              DATETIME2(3)   NULL,
        tramos             SMALLINT       NULL,
        equipos            SMALLINT       NULL,
        ceros              SMALLINT       NULL,
        equipos_lista      NVARCHAR(400)  NULL,
        kwh_total          DECIMAL(12, 3) NULL,
        horas_marcha_ceros DECIMAL(10, 2) NULL,
        tarifa_cop_kwh     DECIMAL(12, 4) NULL,
        estado_lote        VARCHAR(12)    NULL;
GO

-- La vista: por producto, formato, linea y MES DEL CORTE (no del programa). Incluye lotes aun abiertos.
-- Calidad (primera, segunda, tercera, rotura) = lo del cierre del lote repartido por la parte de m2 censados que cayo en el mes.
CREATE OR ALTER VIEW dbo.vw_EnergiaProductoLinea AS
SELECT
    l.producto_id,
    pr.nombre                                        AS producto,
    l.formato_id,
    f.codigo                                         AS formato,
    l.linea_id,
    ln.codigo                                        AS linea_codigo,
    mes              = lm.mes,
    lotes            = COUNT(*),
    lotes_corregidos = SUM(CASE WHEN c.version > 1 THEN 1 ELSE 0 END),
    kwh              = SUM(lm.kwh),
    horas_marcha     = SUM(lm.horas_marcha_ceros),
    m2_primera       = SUM(c.m2_censado_primera * s.parte),
    m2_segunda       = SUM(c.m2_censado_segunda * s.parte),
    m2_tercera       = SUM(c.m2_censado_tercera * s.parte),
    m2_rotura        = SUM(c.m2_censado_rotura * s.parte),
    m2_total         = SUM(lm.m2),
    kwh_por_m2       = CAST(SUM(lm.kwh) / NULLIF(SUM(lm.m2), 0) AS DECIMAL(12, 4)),
    ceros_usados     = SUM(CAST(lm.ceros AS INT))
FROM dbo.ProduccionLoteMes lm
JOIN dbo.ProduccionLotes l       ON l.lote_id = lm.lote_id
JOIN dbo.ProduccionProductos pr  ON pr.producto_id = l.producto_id
JOIN dbo.ProduccionFormatos f    ON f.formato_id = l.formato_id
LEFT JOIN dbo.Lineas ln          ON ln.linea_id = l.linea_id
LEFT JOIN (SELECT x.*, rn = ROW_NUMBER() OVER (PARTITION BY x.lote_id ORDER BY x.version DESC)
           FROM dbo.ProduccionLoteCierre x) c ON c.lote_id = l.lote_id AND c.rn = 1
OUTER APPLY (SELECT parte = CASE WHEN t.m2_lote > 0 THEN lm.m2 / t.m2_lote END
             FROM (SELECT m2_lote = SUM(y.m2) FROM dbo.ProduccionLoteMes y WHERE y.lote_id = lm.lote_id) t) s
GROUP BY l.producto_id, pr.nombre, l.formato_id, f.codigo, l.linea_id, ln.codigo, lm.mes;
GO

-- Disparadores que no respetaban el modo demo (dec. 115)
IF OBJECT_ID('dbo.CortesEnergia', 'V') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_CortesVista_no_borrar ON dbo.CortesEnergia INSTEAD OF DELETE AS
    BEGIN
        SET NOCOUNT ON;
        IF dbo.fn_vx_modo_demo() = 1
        BEGIN
            DELETE i FROM dbo.InterrupcionesEnergiaRed i
            JOIN deleted d ON CONVERT(UNIQUEIDENTIFIER, CAST(i.interrupcion_id AS BINARY(16))) = d.corte_id
            WHERE i.clase = ''ENERGIA_PLANTA'';
            RETURN;
        END;
        THROW 50400, N''El historial de cortes de energia no se borra.'', 1;
    END');
GO

IF OBJECT_ID('dbo.IntervalosFuncionamiento', 'U') IS NOT NULL
    EXEC (N'CREATE OR ALTER TRIGGER dbo.TR_IntFun_congelada ON dbo.IntervalosFuncionamiento INSTEAD OF INSERT AS
    BEGIN
        SET NOCOUNT ON;
        IF dbo.fn_vx_modo_demo() = 1
        BEGIN
            INSERT INTO dbo.IntervalosFuncionamiento (intervalo_id, motor_id, equipo_id, inicio, fin, duracion_min, tipo_cierre, provenance, creado_en)
            SELECT intervalo_id, motor_id, equipo_id, inicio, fin, duracion_min, tipo_cierre, provenance, creado_en FROM inserted;
            RETURN;
        END;
        THROW 50401, N''IntervalosFuncionamiento esta congelada (V021): la marcha sale de SesionesMarcha.'', 1;
    END');
GO

PRINT '-- V034 aplicada (instalar despues los procedimientos: scripts/34_aplicar_V034.sh).';
GO
