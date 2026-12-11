#!/bin/bash
# corre_jul.sh - minado de julio 2026 de L3, L5 y L6 sobre VERTEX_PRUEBA (nunca VERTEX_DEMO). No toca L2, L1, L4 ni agosto. Sin respaldos.
# Uso:  bash corre_jul.sh cuenta                      -> preflight (solo lectura) + etapa 10 y 2 dias de la 20, todo DESHECHO (ROLLBACK)
#       CONFIRMO=SI bash corre_jul.sh completa [N]    -> corre de verdad desde la etapa N (05 10 15 20 30 40 50 60; por defecto 05)
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
MODO=${1:-}; DESDE=${2:-05}
case "$MODO" in cuenta) ;; completa) [ "${CONFIRMO:-}" = "SI" ] || { echo "ERROR: el modo completa exige CONFIRMO=SI"; exit 2; };; *) echo "Uso: corre_jul.sh cuenta | CONFIRMO=SI corre_jul.sh completa [etapa]"; exit 2;; esac
source "$AQUI/lib.sh"
V="-v MODO=$MODO"
run(){ local n=$1; shift; [ "$n" \< "$DESDE" ] && return 0; echo "######## etapa $n ($MODO) ########"; etapa "$@" || { echo "DETENIDO: fallo la etapa $n."; exit 1; }; }
run 05 05_preflight.sql $V
[ "$MODO" = "completa" ] && run 05 00_conteo_L2.sql -v ETIQ=antes
if [ "$MODO" = "cuenta" ]; then run 10 10_programa.sql $V; run 20 20_lecturas.sql $V; echo "######## cuenta terminada (nada quedo escrito) ########"; exit 0; fi
run 10 10_programa.sql $V
run 15 15_cambios_cero.sql $V
run 20 20_lecturas.sql $V
run 30 30_derivados.sql $V
run 30 resolver_mes.sql -v MES=2026-07-01
run 30 motivos_jul.sql $V
run 40 40_produccion.sql $V
run 40 45_contadores.sql -v MES=2026-07-01
run 50 50_mantenimiento.sql $V
run 60 60_revision.sql $V
run 60 00_conteo_L2.sql -v ETIQ=despues
echo "######## minado L3/L5/L6 jul terminado (errores de las guardas y de la revision en MinadoError; la verificacion la corre otro agente) ########"
