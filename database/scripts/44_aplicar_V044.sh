#!/usr/bin/env bash
# 44_aplicar_V044.sh (10/12/2026) · V044 (calidad TERCERA desactivada) + dona sin lecturas, solo en VERTEX_PRUEBA.
# 1) copia de las definiciones vigentes en %TEMP%\vx_s44\previo_*.sql (para volver: sqlcmd -S localhost -E -C -I -f 65001 -d VERTEX_PRUEBA -i <archivo>)
# 2) V044  3) 8 procedimientos (CREATE OR ALTER)  4) pruebas del agente 13 -> %TEMP%\vx_s44\pruebas.txt
# Reversa de V044: scripts/44_revertir_V044.sql. El procedimiento nuevo sp_vx_resumen_estados_sin_lecturas se quita con DROP PROCEDURE.
set -euo pipefail
cd "$(dirname "$0")/.."
DB=VERTEX_PRUEBA
OUT="${TEMP:-/tmp}/vx_s44"; mkdir -p "$OUT"
S(){ sqlcmd -S localhost -E -C -b -f 65001 -I -d $DB "$@" < /dev/null; }
PROCS="sp_vx_resumen_estados sp_vx_resumen_estados_cache sp_vx_precios_producto_sembrar sp_vx_precio_producto_guardar sp_vx_produccion_m2_guardar sp_vx_produccion_lote_accion sp_vx_produccion_lote_cerrar"
echo "== 1) copia previa"
for N in $PROCS; do
  P="$OUT/previo_$N.sql"
  S -y 0 -Q "SET NOCOUNT ON; SELECT OBJECT_DEFINITION(OBJECT_ID(N'dbo.$N'))" | tail -n +3 | sed -E '0,/^CREATE +PROCEDURE/s//CREATE OR ALTER PROCEDURE/' > "$P"
  [ -s "$P" ] || { echo "copia vacia: $N"; exit 1; }
done
ls -la "$OUT" | grep previo_ | wc -l
echo "== 2) V044"
S -i migrations/V044__calidad_tercera_desactivada.sql
echo "== 3) procedimientos"
for N in sp_vx_resumen_estados_sin_lecturas $PROCS; do S -i "procedures/R__$N.sql" > /dev/null && echo "ok $N"; done
echo "== 4) pruebas"
S -i tests/V044_tercera_y_dona_sin_lecturas_pruebas_qa.sql > "$OUT/pruebas.txt" 2>&1 && echo "pruebas sin error 51000" || echo "pruebas con FALLO o error (ver $OUT/pruebas.txt)"
