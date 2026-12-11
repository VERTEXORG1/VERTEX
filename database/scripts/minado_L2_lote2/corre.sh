#!/bin/bash
# corre.sh - minado de L2 lote 2 (Cervino blanco 30x60, 21/07 19:00 -> 05/08 19:00 UTC) sobre VERTEX_PRUEBA (nunca VERTEX_DEMO).
# Uso:  bash corre.sh cuenta                    -> TODO en UNA transaccion con ROLLBACK al final, con solo 2 dias de lecturas (21 y 22/07): muestra conteos y la tabla de siembras; no queda nada escrito
#       CONFIRMO=SI bash corre.sh completa [N]  -> de verdad, por etapas (00 05 10 15 20 30 40 45 50 60); N = etapa desde la que arrancar (por defecto 00)
#       BORRA_SD=1 (opcional): la etapa 00 borra tambien los 3 avisos SIN_DATOS falsos de 010/053/060 (por defecto solo los muestra)
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
MODO=${1:-}; DESDE=${2:-00}
case "$MODO" in cuenta|correccion) ;; completa) [ "${CONFIRMO:-}" = "SI" ] || { echo "ERROR: el modo completa exige CONFIRMO=SI"; exit 2; };; *) echo "Uso: corre.sh cuenta | CONFIRMO=SI corre.sh completa [etapa]"; exit 2;; esac
source "$AQUI/lib.sh"
V="-v MODO=$MODO -v BORRA_SD=${BORRA_SD:-0}"
run(){ local n=$1; shift; [ "$n" \< "$DESDE" ] && return 0; echo "######## etapa $n ($MODO) ########"; etapa "$@" || { echo "DETENIDO: fallo la etapa $n."; exit 1; }; }
armar_cat(){ armar "$1" "x_$1"; cat "x_$1"; echo; echo "GO"; }
norm(){ grep -h 'CONTEO L356' "$@" | sed -E 's/CONTEO L356 (antes|despues)/CONTEO L356/' | sort -u; }
if [ "$MODO" = "cuenta" ]; then
  { echo "SET XACT_ABORT ON;"; echo "BEGIN TRANSACTION;"; echo "GO"
    echo ":setvar ETIQ antes"; armar_cat 00_conteo.sql
    for f in 00_limpieza 05_cero021 10_programa 15_cambio_formato 20_lecturas 30_derivados; do armar_cat $f.sql; done
    echo ":setvar MES 2026-07-01"; armar_cat resolver_mes.sql; echo ":setvar MES 2026-08-01"; armar_cat resolver_mes.sql
    for f in 40_produccion 45_contadores 50_revision 60_comprobacion; do armar_cat $f.sql; done
    echo ":setvar ETIQ despues"; armar_cat 00_conteo.sql
    echo "IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;"; echo "PRINT '# cuenta terminada: TODO DESHECHO (ROLLBACK), nada quedo escrito';"; echo "GO"
  } > cuenta_todo.sql
  run cuenta cuenta_todo.sql $V
  A=$(norm x_cuenta_todo.sql.out | wc -l); echo "######## L3/L5/L6 antes = despues: $([ "$A" = "1" ] && echo SI || echo NO) ########"
  echo "######## cuenta terminada (nada quedo escrito) ########"; exit 0
fi
if [ "$MODO" = "correccion" ]; then
  # correccion 11/12 (Opus): limpieza 2 + etapas 30 y 50 corregidas + comprobacion, en UNA transaccion. COMMIT solo con CONFIRMO=SI; si no, ROLLBACK.
  FIN="IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION; PRINT '# correccion: PRUEBA, TODO DESHECHO (ROLLBACK)';"
  [ "${CONFIRMO:-}" = "SI" ] && FIN="IF @@TRANCOUNT > 0 COMMIT TRANSACTION; PRINT '# correccion: ESCRITA (COMMIT)';"
  { echo "SET XACT_ABORT ON;"; echo "BEGIN TRANSACTION;"; echo "GO"
    echo ":setvar ETIQ antes"; armar_cat 00_conteo.sql
    for f in 01_limpieza2 30_derivados 50_revision 60_comprobacion; do armar_cat $f.sql; done
    echo ":setvar ETIQ despues"; armar_cat 00_conteo.sql
    echo "$FIN"; echo "GO"
  } > correccion_todo.sql
  run correccion correccion_todo.sql -v MODO=completa -v BORRA_SD=0
  A=$(norm x_correccion_todo.sql.out | wc -l); echo "######## L3/L5/L6 antes = despues: $([ "$A" = "1" ] && echo SI || echo NO) ########"; exit 0
fi
run 00 00_conteo.sql -v ETIQ=antes; cp x_00_conteo.sql.out antes.out
run 00 00_limpieza.sql $V
run 05 05_cero021.sql $V
run 10 10_programa.sql $V
run 15 15_cambio_formato.sql $V
run 20 20_lecturas.sql $V
run 30 30_derivados.sql $V
run 30 resolver_mes.sql -v MES=2026-07-01
run 30 resolver_mes.sql -v MES=2026-08-01
run 40 40_produccion.sql $V
run 45 45_contadores.sql $V
run 50 50_revision.sql $V
run 60 60_comprobacion.sql $V
run 60 00_conteo.sql -v ETIQ=despues; cp x_00_conteo.sql.out despues.out
if [ -f antes.out ] && [ "$(norm antes.out despues.out | wc -l)" = "1" ]; then echo "######## L3/L5/L6 antes = despues: SI ########"; else echo "######## ATENCION: conteos de L3/L5/L6 distintos antes/despues (o falta antes.out si arrancaste en otra etapa) ########"; fi
echo "######## minado L2 lote 2 terminado (la verificacion la corre otro agente) ########"
