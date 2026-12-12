#!/bin/bash
# corre.sh - minado de los motores de tramo (MT-xxx) sobre VERTEX_PRUEBA (nunca VERTEX_DEMO). Parametros por variables de entorno:
#   LINEA=1..6|TODAS (por defecto TODAS)   TRAMO=MT-043|TODOS (por defecto TODOS)   DESDE / HASTA=aaaammddhhmm UTC | AUTO (por defecto AUTO = rango de plan.inc.sql)   GLOBALES=SI (agrega la etapa 35)
# Uso:  [LINEA=3 TRAMO=MT-041] bash corre.sh cuenta                 -> UNA transaccion con ROLLBACK, 1 tramo (por defecto L3 MT-041) y 2 dias: nada queda escrito
#       CONFIRMO=SI [LINEA=..] [TRAMO=..] bash corre.sh completa [N] -> de verdad, por etapas (00 20 30 35 45 60); N = etapa desde la que arrancar. La 45 (medidores) corre aparte: CONFIRMO=SI bash corre.sh completa 45
# Independencia: 00_conteo (linea «CONTEO FUERA») antes y despues debe ser IGUAL: lo que no es del alcance no cambia.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
MODO=${1:-}; DESDE_ET=${2:-00}
case "$MODO" in cuenta) ;; completa) [ "${CONFIRMO:-}" = "SI" ] || { echo "ERROR: el modo completa exige CONFIRMO=SI"; exit 2; };; *) echo "Uso: corre.sh cuenta | CONFIRMO=SI corre.sh completa [etapa]"; exit 2;; esac
if [ "$MODO" = "cuenta" ]; then LINEA=${LINEA:-3}; TRAMO=${TRAMO:-MT-041}; else LINEA=${LINEA:-TODAS}; TRAMO=${TRAMO:-TODOS}; fi
FDESDE=${DESDE:-AUTO}; FHASTA=${HASTA:-AUTO}
source "$AQUI/lib.sh"
V="-v MODO=$MODO -v LINEA=$LINEA -v TRAMO=$TRAMO -v DESDE=$FDESDE -v HASTA=$FHASTA"
run(){ local n=$1; shift; [ "$n" \< "$DESDE_ET" ] && return 0; echo "######## etapa $n ($MODO, LINEA=$LINEA TRAMO=$TRAMO) ########"; etapa "$@" || { echo "DETENIDO: fallo la etapa $n."; exit 1; }; }
armar_cat(){ armar "$1" "x_$1"; cat "x_$1"; echo; echo "GO"; }
norm(){ grep -h 'CONTEO FUERA' "$@" | sort -u; }
if [ "$MODO" = "cuenta" ]; then
  { echo "SET XACT_ABORT ON;"; echo "BEGIN TRANSACTION;"; echo "GO"
    echo ":setvar ETIQ antes"; armar_cat 00_conteo.sql
    for f in 20_lecturas 30_derivados 45_contadores 60_comprobacion; do armar_cat $f.sql; done
    echo ":setvar ETIQ despues"; armar_cat 00_conteo.sql
    echo "IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;"; echo "PRINT '# cuenta terminada: TODO DESHECHO (ROLLBACK), nada quedo escrito';"; echo "GO"
  } > cuenta_todo.sql
  run cuenta cuenta_todo.sql $V -v ETIQ=x
  A=$(norm x_cuenta_todo.sql.out | wc -l); echo "######## fuera del alcance antes = despues: $([ "$A" = "1" ] && echo SI || echo NO) ########"
  echo "######## cuenta terminada (nada quedo escrito) ########"; exit 0
fi
run 00 00_conteo.sql $V -v ETIQ=antes; cp x_00_conteo.sql.out antes.out
run 20 20_lecturas.sql $V
run 25 25_unir_sesiones.sql $V
run 30 30_derivados.sql $V
[ "${GLOBALES:-NO}" = "SI" ] && run 35 35_globales.sql $V
run 45 45_contadores.sql $V
run 60 60_comprobacion.sql $V
run 60 00_conteo.sql $V -v ETIQ=despues; cp x_00_conteo.sql.out despues.out
if [ -f antes.out ] && [ "$(norm antes.out despues.out | wc -l)" = "1" ]; then echo "######## fuera del alcance antes = despues: SI ########"; else echo "######## ATENCION: lo que no es del alcance CAMBIO (o falta antes.out) ########"; fi
echo "######## minado de tramos terminado (etapa 45 de medidores aparte: CONFIRMO=SI bash corre.sh completa 45; la verificacion la corre otro agente) ########"
