#!/bin/bash
# lib.sh - entorno comun de la revision por linea de julio. Se hace «source» desde corre.sh, aplicar_procedimientos.sh y verificar_sintaxis.sh. NO escribe nada en la base.
# El resolutor de la Bandeja (resolver_mes.sql) se toma de ../minado_L2_jul_ago (solo lectura, no se modifica).
set -euo pipefail
GEN_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
L2_DIR="$GEN_DIR/../minado_L2_jul_ago"
PROC_DIR="$GEN_DIR/../../procedures"
PREVIO_DIR="$GEN_DIR/previo"
DB=${DB:-VERTEX_PRUEBA}
[ "$DB" = "VERTEX_PRUEBA" ] || { echo "ERROR: solo VERTEX_PRUEBA (DB=$DB). Nunca VERTEX_DEMO."; exit 1; }
BASE="${TEMP:-/tmp}"; command -v cygpath >/dev/null 2>&1 && BASE="$(cygpath -m "$BASE")"
W="$BASE/vx_revision_linea"; mkdir -p "$W"
cp "$GEN_DIR"/*.sql "$W"/ 2>/dev/null
cp "$L2_DIR"/resolver_mes.sql "$W"/
cd "$W"
if [ -x /opt/mssql-tools18/bin/sqlcmd ]; then
  P=$(cat /root/.vertex-sql-sa)
  Q(){ /opt/mssql-tools18/bin/sqlcmd -C -S 127.0.0.1 -U sa -P "$P" -b -f 65001 -I -W "$@" < /dev/null; }
else
  Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
fi
ACT=$(Q -d "$DB" -h -1 -Q "SET NOCOUNT ON; SELECT DB_NAME()" | tr -d '[:space:]')
[ "$ACT" = "VERTEX_PRUEBA" ] || { echo "ERROR: la conexion apunta a '$ACT', no a VERTEX_PRUEBA"; exit 1; }
# Procedimientos tocados (la funcion va primero)
LISTA_PROC="R__fn_vx_corte_lineas R__sp_vx_interrupciones_revisar R__sp_vx_paros_revisar R__sp_vx_cambios_estado_detectar R__sp_vx_minado_revisar"
# juntar_procs <directorio> : los .sql en un solo flujo (sin BOM, con GO entre archivos)
juntar_procs(){ for p in $LISTA_PROC; do f="$1/$p.sql"; [ -f "$f" ] || continue; perl -pe 's/^\xEF\xBB\xBF//' "$f"; printf '\nGO\n'; done; }
armar(){ perl -pe 'if (/^--#INCLUDE\s+(\S+)/) { open(F, "<", $1) or die "falta $1"; local $/; $_ = <F>; close F }' "$1" > "$2"; }
# etapa archivo.sql [-v VAR=valor ...] : arma y corre; muestra solo las lineas «#...» y los errores; devuelve el codigo de sqlcmd
etapa(){
  local f=$1; shift; local rc=0
  armar "$f" "x_$f"
  Q -d "$DB" -h -1 -s"|" "$@" -i "x_$f" > "x_$f.out" 2>&1 || rc=$?
  { grep -E '^#|Msg |Level ' "x_$f.out" || true; } | cut -c1-300
  if [ "$rc" != "0" ]; then echo "FALLO en $f (codigo $rc). Salida completa: $W/x_$f.out"; return "$rc"; fi
}
