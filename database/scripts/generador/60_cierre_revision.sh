#!/bin/bash
# 60_cierre_revision.sh ["2026-07 2026-08"] - registro del minado (sp_vx_minado_indexar), revision (sp_vx_minado_revisar) y corte de produccion por mes (V034), solo lectura/derivados normales.
# Resultado esperado de la revision: SOLO los errores provocados del escenario (ver GENERADOR_JUL_AGO.md, «Errores provocados»); cero FECHA_NULA, FECHA_FUERA_MES, LOTE_VENCIDO_SIN_CERRAR, TRAMO_SIN_CIERRE de lotes en transicion.
source "$(dirname "$0")/lib.sh"
MESES=${1:-"2026-07 2026-08"}
for M in $MESES; do
  cat > rev_$M.sql <<SQL
SET NOCOUNT ON;
DECLARE @c INT;
EXEC dbo.sp_vx_minado_indexar @Mes = '$M', @Bloque = N'GENERADOR', @Guion = N'corre_mes.sh', @Silencioso = 1, @CorridaId = @c OUTPUT;
EXEC dbo.sp_vx_minado_revisar @Mes = '$M', @Silencioso = 1;
SELECT '$M errores por codigo' AS Concepto, e.Codigo, e.Estado, COUNT(*) AS Filas FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida k ON k.CorridaId = f.CorridaId
WHERE CONVERT(VARCHAR(7), k.Mes, 120) = '$M' GROUP BY e.Codigo, e.Estado ORDER BY e.Codigo, e.Estado;
SQL
  echo "== $(date -u +%FT%TZ) indexar y revisar $M"
  Q -d $DB -s"|" -W -i rev_$M.sql || { echo "FALLO revision $M"; exit 1; }
done
cat > corte_gen.sql <<'SQL'
SET NOCOUNT ON;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = '2026-08-01T05:00:00', @devolver = 0;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-08-01', @instante = '2026-09-01T05:00:00', @devolver = 0;
SELECT CONVERT(VARCHAR(7), lm.mes, 120) AS mes, ln.codigo AS linea, l.codigo AS lote, lm.estado_lote AS estado, lm.desde, lm.hasta, lm.horas, lm.m2, lm.kwh, lm.equipos, lm.costo_energia AS costo
FROM dbo.ProduccionLoteMes lm JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id LEFT JOIN dbo.Lineas ln ON ln.linea_id = l.linea_id
WHERE lm.mes IN ('2026-07-01', '2026-08-01') ORDER BY lm.mes, ln.codigo, lm.desde;
SELECT 'lotes en transicion al 01/09' AS Concepto, c.lote_id, c.estado_mostrado FROM dbo.fn_vx_lote_condicion('2026-09-01') c WHERE c.condicion IS NOT NULL;
SQL
echo "== $(date -u +%FT%TZ) corte de produccion por mes y resumen por linea x lote (desde, hasta, m2, kWh, equipos, costo)"
Q -d $DB -s"|" -W -i corte_gen.sql || { echo "FALLO el corte"; exit 1; }
echo "== $(date -u +%FT%TZ) fin 60_cierre_revision"
