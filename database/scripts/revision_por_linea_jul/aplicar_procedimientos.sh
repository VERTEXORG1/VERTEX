#!/bin/bash
# aplicar_procedimientos.sh - aplica o revierte SOLO los procedimientos (sin limpieza ni revision).
# Uso: CONFIRMO=SI bash aplicar_procedimientos.sh aplicar     -> fn_vx_corte_lineas + las 4 versiones nuevas (../../procedures/R__*.sql)
#      CONFIRMO=SI bash aplicar_procedimientos.sh revertir    -> las 4 versiones anteriores (previo/, copiadas de git HEAD antes del cambio) y DROP de la funcion
# Escribe en VERTEX_PRUEBA: pide «sí» nuevo al usuario antes de correrlo.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
ACCION=${1:-}
[ "${CONFIRMO:-}" = "SI" ] || { echo "ERROR: exige CONFIRMO=SI"; exit 2; }
source "$AQUI/lib.sh"
case "$ACCION" in
  aplicar)  juntar_procs "$PROC_DIR" > x_aplicar.sql ;;
  revertir) juntar_procs "$PREVIO_DIR" > x_aplicar.sql; printf 'DROP FUNCTION IF EXISTS dbo.fn_vx_corte_lineas;\nGO\nPRINT %s;\n' "'# revertido'" >> x_aplicar.sql ;;
  *) echo "Uso: CONFIRMO=SI aplicar_procedimientos.sh aplicar | revertir"; exit 2 ;;
esac
[ "$ACCION" = "aplicar" ] && printf "PRINT '# aplicado';\n" >> x_aplicar.sql
etapa x_aplicar.sql
