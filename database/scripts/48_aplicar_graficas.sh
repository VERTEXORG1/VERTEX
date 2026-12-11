#!/usr/bin/env bash
# 48_aplicar_graficas.sh (11/12/2026) - procedimientos de la pestana Graficas del C3, solo en VERTEX_PRUEBA. Sin migracion (usa GraficasGuardadas de V027).
# 1) copia previa de los que ya existan en %TEMP%\vx_s48\previo_*.sql   2) aplica los 6 (CREATE OR ALTER, re-ejecutable)
# Reversa: scripts/48_revertir_graficas.sql (DROP de los 6).
set -euo pipefail
cd "$(dirname "$0")/.."
DB=VERTEX_PRUEBA
OUT="${TEMP:-/tmp}/vx_s48"; mkdir -p "$OUT"
S(){ sqlcmd -S localhost -E -C -b -f 65001 -I -d $DB "$@" < /dev/null; }
PROCS="sp_vx_graficas_objetos sp_vx_graficas_series sp_vx_graficas_bandas sp_vx_grafica_vista_guardar sp_vx_graficas_listar sp_vx_grafica_borrar"
echo "== 1) copia previa (si existian)"
for N in $PROCS; do
  P="$OUT/previo_$N.sql"
  S -y 0 -Q "SET NOCOUNT ON; SELECT ISNULL(OBJECT_DEFINITION(OBJECT_ID(N'dbo.$N')), N'')" | tail -n +3 | sed -E '0,/^CREATE +PROCEDURE/s//CREATE OR ALTER PROCEDURE/' > "$P"
  [ -s "$P" ] && echo "copia: $N" || { rm -f "$P"; echo "nuevo: $N"; }
done
echo "== 2) procedimientos"
for N in $PROCS; do S -i "procedures/R__$N.sql" > /dev/null && echo "ok $N"; done
