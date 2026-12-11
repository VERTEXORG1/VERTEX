#!/usr/bin/env bash
# 45_aplicar_V045.sh · V045 (accion SONDA_EDITAR) + 4 procedimientos de 2c-5, solo en VERTEX_PRUEBA.
# 1) copia de las definiciones vigentes en %TEMP%\vx_s45\previo_*.sql (para volver: sqlcmd -S localhost -E -C -I -f 65001 -d VERTEX_PRUEBA -i <archivo>)
# 2) V045  3) procedimientos (CREATE OR ALTER; sonda_editar tras V045)  4) pruebas -> %TEMP%\vx_s45\pruebas.txt
# Reversa: scripts/45_revertir_V045.sql + volver a los previo_*.sql. Nota: sp_vx_umbral_inversor_guardar cambia @usuario_id -> @actor_id (backend: ver informe).
set -euo pipefail
cd "$(dirname "$0")/.."
DB=VERTEX_PRUEBA
OUT="${TEMP:-/tmp}/vx_s45"; mkdir -p "$OUT"
S(){ sqlcmd -S localhost -E -C -b -f 65001 -I -d $DB "$@" < /dev/null; }
PROCS="sp_vx_inversor_registrar sp_vx_sonda_registrar sp_vx_umbral_inversor_guardar"
echo "== 1) copia previa"
for N in $PROCS; do
  P="$OUT/previo_$N.sql"
  S -y 0 -Q "SET NOCOUNT ON; SELECT OBJECT_DEFINITION(OBJECT_ID(N'dbo.$N'))" | tail -n +3 | sed -E '0,/^CREATE +PROCEDURE/s//CREATE OR ALTER PROCEDURE/' > "$P"
  [ -s "$P" ] || { echo "copia vacia: $N"; exit 1; }
done
echo "== 2) V045"
S -i migrations/V045__auditoria_accion_sonda_editar.sql
echo "== 3) procedimientos"
for N in sp_vx_sonda_editar $PROCS; do S -i "procedures/R__$N.sql" > /dev/null && echo "ok $N"; done
echo "== 4) pruebas"
S -i tests/sp_2c5_correcciones_pruebas.sql > "$OUT/pruebas.txt" 2>&1 && echo "pruebas sin FALLO (ver $OUT/pruebas.txt)" || echo "pruebas con FALLO o error (ver $OUT/pruebas.txt)"
