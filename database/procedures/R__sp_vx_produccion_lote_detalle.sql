SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_produccion_lote_detalle.sql
-- Detalle de un lote de produccion (V015). Lote inexistente: 50404.
-- Devuelve:
--   1) cabecera: datos del lote, atraso_inicio_min (inicio real del tramo 1 -
--      inicio programado), atraso_fin_min (lote TERMINADO: fin real del ultimo
--      tramo - fin programado), en_proceso_linea (otro lote EN PROCESO en la linea),
--      anteriores (lotes PROGRAMADO de la linea con inicio programado antes).
--   2) tramos: horas de clic y reales con su fuente, quien inicio y cerro, notas,
--      totales (grabados o en vivo), sellado y los m2 de primera/segunda/rotura.
--   3) cajas: tabla de CEROS de cada tramo (fn_vx_produccion_tramo_cajas).
--   4) movimientos del lote que no cierran un tramo (Cancelar o Finalizar de un
--      lote PROGRAMADO o DETENIDO), con quien, cuando y la nota.
--   5) recuadros del lote (una fila): m2_programados y la suma de sus tramos
--      (piezas, m2_sensor, m2 de primera/segunda/rotura, horas, ah).
--   6) [S2] cierres del lote (ProduccionLoteCierre, una fila por version, la mas alta primero).
-- [S2] (V026) Columnas nuevas al final: cabecera (linea_id, linea_codigo, programa_id, m2_necesidad, m2_stock, umbral_pct,
--      m2_esperados, duracion_estimada_h, fin_tentativo); tramos (kwh, m2_tercera); cajas (kwh, seg_marcha, arranques,
--      rol_cero); recuadros (m2_tercera, kwh). La linea «en proceso» y los «anteriores» se buscan por linea_id.
-- [Lote entre meses] Parametro opcional @mes (DATE; NULL = mes actual, hora de Colombia) y tres columnas al final de la cabecera:
--      condicion (EN_TRANSICION | NULL), estado_codigo y estado_mostrado (dec. 118: Programado, En proceso, Suspendido, En transición, Cerrado, Cancelado).
-- Solo lectura. Re-ejecutable.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_lote_detalle
    @lote_id INT,
    @mes DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @lote_id)
        THROW 50404, N'El lote no existe.', 1;

    SET @mes = ISNULL(@mes, CAST(DATEADD(HOUR, -5, SYSUTCDATETIME()) AS DATE));
    DECLARE @t1_inicio DATETIME2(3), @ult_fin DATETIME2(3);
    SELECT TOP (1) @t1_inicio = inicio_real FROM dbo.ProduccionTramos WHERE lote_id = @lote_id ORDER BY numero;
    SELECT TOP (1) @ult_fin = fin_real FROM dbo.ProduccionTramos WHERE lote_id = @lote_id ORDER BY numero DESC;

    SELECT l.lote_id, l.codigo, p.nombre AS producto, f.codigo AS formato, f.area_m2, l.linea, l.estado,
           l.inicio_prog, l.fin_prog, l.m2_programados, l.adelantado, l.creado_en,
           uc.username AS creado_por,
           l.cancelado_en, ux.username AS cancelado_por, l.cancelado_nota,
           DATEDIFF(MINUTE, l.inicio_prog, @t1_inicio) AS atraso_inicio_min,
           CASE WHEN l.estado = 'TERMINADO' THEN DATEDIFF(MINUTE, l.fin_prog, @ult_fin) END AS atraso_fin_min,
           (SELECT TOP (1) o.codigo FROM dbo.ProduccionLotes o
            WHERE o.linea_id = l.linea_id AND o.estado = 'EN_PROCESO' AND o.lote_id <> l.lote_id) AS en_proceso_linea,
           (SELECT STRING_AGG(o.codigo, ', ') WITHIN GROUP (ORDER BY o.inicio_prog)
            FROM dbo.ProduccionLotes o
            WHERE o.linea_id = l.linea_id AND o.estado = 'PROGRAMADO' AND o.lote_id <> l.lote_id
              AND o.inicio_prog < l.inicio_prog) AS anteriores,
           l.linea_id, ln.codigo AS linea_codigo, l.programa_id, l.m2_necesidad, l.m2_stock, l.umbral_pct, l.m2_esperados,
           l.duracion_estimada_h, l.fin_tentativo,
           lc.condicion, lc.estado_codigo, lc.estado_mostrado
    FROM dbo.ProduccionLotes l
    LEFT JOIN dbo.Lineas ln        ON ln.linea_id = l.linea_id
    LEFT JOIN dbo.fn_vx_lote_condicion(@mes) lc ON lc.lote_id = l.lote_id
    JOIN dbo.ProduccionProductos p ON p.producto_id = l.producto_id
    JOIN dbo.ProduccionFormatos f  ON f.formato_id = l.formato_id
    LEFT JOIN dbo.Usuarios uc ON uc.usuario_id = l.creado_por
    LEFT JOIN dbo.Usuarios ux ON ux.usuario_id = l.cancelado_por
    WHERE l.lote_id = @lote_id;

    SELECT t.tramo_id, t.numero, f.codigo AS formato, t.area_m2,
           t.inicio_clic, ui.username AS inicio_por, t.inicio_nota, t.inicio_real, t.inicio_fuente,
           t.cierre_tipo, t.cierre_clic, uf.username AS cierre_por, t.cierre_nota, t.fin_real, t.fin_fuente,
           r.piezas_prom, r.m2_prom, r.perdida, r.obstruido_s, r.horas, r.ah,
           t.sellado_en, CONVERT(VARCHAR(64), t.hash, 2) AS hash,
           q.m2_primera, q.m2_segunda, q.m2_rotura, q.nota AS m2_nota, uq.username AS m2_por, q.guardado_en AS m2_en,
           r.kwh, q.m2_tercera
    FROM dbo.ProduccionTramos t
    JOIN dbo.ProduccionFormatos f ON f.formato_id = t.formato_id
    LEFT JOIN dbo.Usuarios ui ON ui.usuario_id = t.inicio_por
    LEFT JOIN dbo.Usuarios uf ON uf.usuario_id = t.cierre_por
    LEFT JOIN dbo.ProduccionTramoM2 q ON q.tramo_id = t.tramo_id
    LEFT JOIN dbo.Usuarios uq ON uq.usuario_id = q.guardado_por
    OUTER APPLY dbo.fn_vx_produccion_tramo_resumen(t.tramo_id) r
    WHERE t.lote_id = @lote_id
    ORDER BY t.numero;

    SELECT t.tramo_id, c.caja_codigo, c.posicion, c.cero_codigo,
           c.piezas, c.m2, c.perdida, c.obstruido_s, c.horas, c.ah,
           c.kwh, c.seg_marcha, c.arranques, c.rol_cero
    FROM dbo.ProduccionTramos t
    CROSS APPLY dbo.fn_vx_produccion_tramo_cajas(t.tramo_id) c
    WHERE t.lote_id = @lote_id
    ORDER BY t.numero, c.posicion, c.cero_codigo;

    -- motivo = "LT-00001: nota" (sp_vx_produccion_lote_accion)
    SELECT a.fecha, a.username, a.accion,
           CASE WHEN a.motivo LIKE l.codigo + ': %' THEN SUBSTRING(a.motivo, LEN(l.codigo) + 3, 1000) ELSE a.motivo END AS nota
    FROM dbo.Auditoria a
    JOIN dbo.ProduccionLotes l ON l.lote_id = @lote_id AND a.entidad_id = l.codigo
    WHERE a.entidad = 'ProduccionLotes' AND a.resultado = 'EXITO'
      AND a.accion IN ('PROD_CANCELAR', 'PROD_FINALIZAR')
      AND JSON_VALUE(a.valor_anterior, '$.estado') IN ('PROGRAMADO', 'DETENIDO')
    ORDER BY a.fecha;

    -- 5) recuadros del lote (02/12/2026): misma formula que los de sp_vx_produccion_lotes_listar,
    --    con todos los tramos del lote (cualquier estado)
    SELECT CAST(l.m2_programados AS DECIMAL(14, 2))  AS m2_programados,
           CAST(SUM(r.piezas_prom) AS DECIMAL(14, 2)) AS piezas,
           CAST(SUM(r.m2_prom) AS DECIMAL(14, 4))     AS m2_sensor,
           CAST(SUM(q.m2_primera) AS DECIMAL(14, 2))  AS m2_primera,
           CAST(SUM(q.m2_segunda) AS DECIMAL(14, 2))  AS m2_segunda,
           CAST(SUM(q.m2_rotura) AS DECIMAL(14, 2))   AS m2_rotura,
           CAST(SUM(r.horas) AS DECIMAL(14, 4))       AS horas,
           CAST(SUM(r.ah) AS DECIMAL(16, 4))          AS ah,
           CAST(SUM(q.m2_tercera) AS DECIMAL(14, 2))  AS m2_tercera,
           CAST(SUM(r.kwh) AS DECIMAL(14, 3))         AS kwh
    FROM dbo.ProduccionLotes l
    LEFT JOIN dbo.ProduccionTramos t  ON t.lote_id = l.lote_id
    LEFT JOIN dbo.ProduccionTramoM2 q ON q.tramo_id = t.tramo_id
    OUTER APPLY dbo.fn_vx_produccion_tramo_resumen(t.tramo_id) r
    WHERE l.lote_id = @lote_id
    GROUP BY l.m2_programados;

    -- 6) cierres del lote (censado y digitado por calidad, kWh); la version mas alta es la que vale
    SELECT c.version, c.corrige_motivo,
           c.m2_censado_primera, c.m2_censado_segunda, c.m2_censado_tercera, c.m2_censado_rotura,
           c.m2_digitado_primera, c.m2_digitado_segunda, c.m2_digitado_tercera, c.m2_digitado_rotura,
           c.kwh_ceros, c.horas_marcha_ceros, c.ceros_usados, c.nota, u.username AS cerrado_por, c.cerrado_en
    FROM dbo.ProduccionLoteCierre c
    LEFT JOIN dbo.Usuarios u ON u.usuario_id = c.cerrado_por
    WHERE c.lote_id = @lote_id
    ORDER BY c.version DESC;
END
GO
