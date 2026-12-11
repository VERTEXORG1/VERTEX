#!/bin/bash
# corre.sh - revision por linea de julio sobre VERTEX_PRUEBA (nunca VERTEX_DEMO).
# Uso:  bash corre.sh cuenta               -> TODO en una transaccion con ROLLBACK al final (procedimientos, limpieza, revision, comprobacion): muestra conteos antes/despues; nada queda escrito
#       CONFIRMO=SI bash corre.sh completa -> de verdad, por etapas: 10 aplicar, 15 limpieza, 30 derivados + resolver_mes, 60 revision de minado, 50 comprobacion, conteo de L2
# En «cuenta» se usan SET XACT_ABORT ON y -b: si algo falla, sqlcmd sale y la conexion se cierra con ROLLBACK.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
MODO=${1:-}
case "$MODO" in cuenta) ;; completa) [ "${CONFIRMO:-}" = "SI" ] || { echo "ERROR: el modo completa exige CONFIRMO=SI"; exit 2; };; *) echo "Uso: corre.sh cuenta | CONFIRMO=SI corre.sh completa"; exit 2;; esac
source "$AQUI/lib.sh"
V="-v MODO=$MODO -v MES=2026-07-01 -v ETIQ=x"
run(){ local n=$1; shift; echo "######## etapa $n ($MODO) ########"; etapa "$@" || { echo "DETENIDO: fallo la etapa $n."; exit 1; }; }
if [ "$MODO" = "cuenta" ]; then
  { echo "SET XACT_ABORT ON;"; echo "BEGIN TRANSACTION;"; echo "GO"
    juntar_procs "$PROC_DIR"
    echo ":setvar ETIQ antes"; cat 00_conteo_L2.sql; echo; echo "GO"; cat 40_estado.sql; echo; echo "GO"
    for f in 15_corte_falso.sql 30_revision.sql resolver_mes.sql 60_revision.sql; do cat "$f"; echo; echo "GO"; done
    echo ":setvar ETIQ despues"; cat 00_conteo_L2.sql; echo; echo "GO"; cat 40_estado.sql; echo; echo "GO"; cat 50_verificar.sql; echo; echo "GO"
    echo "IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;"; echo "PRINT '# cuenta terminada: TODO DESHECHO (ROLLBACK), nada quedo escrito';"; echo "GO"
  } > cuenta_todo.sql
  run cuenta cuenta_todo.sql $V
  echo "######## cuenta terminada (nada quedo escrito) ########"; exit 0
fi
juntar_procs "$PROC_DIR" > aplicar_todo.sql; echo "PRINT '# procedimientos aplicados';" >> aplicar_todo.sql
run 10 aplicar_todo.sql
run 05 00_conteo_L2.sql -v ETIQ=antes
run 05 40_estado.sql -v ETIQ=antes
run 15 15_corte_falso.sql $V
run 30 30_revision.sql $V
run 30 resolver_mes.sql -v MES=2026-07-01
run 60 60_revision.sql $V
run 50 40_estado.sql -v ETIQ=despues
run 50 50_verificar.sql $V
run 60 00_conteo_L2.sql -v ETIQ=despues
grep -q '# RESULTADO: OK' x_50_verificar.sql.out || { echo "ATENCION: la comprobacion 50 reporta fallas (ver arriba)."; exit 3; }
echo "######## revision por linea terminada ########"
