#!/bin/bash
# corre.sh - minado de L3 lote 2 (Solera 30x60, L3-2607-02, 16/07 13:45 -> 11/08 13:45 UTC; cambio de referencia 13:00-13:45) sobre VERTEX_PRUEBA (nunca VERTEX_DEMO).
# Uso:  bash corre.sh cuenta                    -> TODO en UNA transaccion con ROLLBACK al final, con solo 2 dias de lecturas (16 y 17/07): muestra conteos y la tabla de siembras; no queda nada escrito
#       CONFIRMO=SI bash corre.sh completa [N]  -> de verdad, por etapas (00 10 15 20 30 35 40 45 50 60); N = etapa desde la que arrancar (por defecto 00)
#       La etapa 00 borra SIEMPRE los 9 SIN_DATOS CERRADOS falsos de L3; la 35 borra los CambiosEstado falsos que el detector creo en otras lineas durante la corrida (registrado_en >= INI).
# Comparacion antes/despues: L2 (incluido su lote 2 y el sello de agosto), L5 y L6 deben quedar INTACTAS (00_conteo.sql, lineas «CONTEO L256»).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
MODO=${1:-}; DESDE=${2:-00}
case "$MODO" in cuenta) ;; completa) [ "${CONFIRMO:-}" = "SI" ] || { echo "ERROR: el modo completa exige CONFIRMO=SI"; exit 2; };; *) echo "Uso: corre.sh cuenta | CONFIRMO=SI corre.sh completa [etapa]"; exit 2;; esac
source "$AQUI/lib.sh"
INIF="$W/inicio_corrida.txt"
if [ "$MODO" = "cuenta" ] || [ "$DESDE" = "00" ] || [ ! -s "$INIF" ]; then Q -d "$DB" -h -1 -Q "SET NOCOUNT ON; DECLARE @n DATETIME2(3) = SYSUTCDATETIME(); SELECT CONVERT(VARCHAR(8), @n, 112) + REPLACE(REPLACE(CONVERT(VARCHAR(12), @n, 114), ':', ''), '.', '')" | tr -d '[:space:]' > "$INIF"; fi
INI=$(cat "$INIF")
V="-v MODO=$MODO -v BORRA_SD=0 -v INI=$INI"
run(){ local n=$1; shift; [ "$n" \< "$DESDE" ] && return 0; echo "######## etapa $n ($MODO) ########"; etapa "$@" || { echo "DETENIDO: fallo la etapa $n."; exit 1; }; }
armar_cat(){ armar "$1" "x_$1"; cat "x_$1"; echo; echo "GO"; }
norm(){ grep -h 'CONTEO L256' "$@" | sed -E 's/CONTEO L256 (antes|despues)/CONTEO L256/' | sort -u; }
if [ "$MODO" = "cuenta" ]; then
  { echo "SET XACT_ABORT ON;"; echo "BEGIN TRANSACTION;"; echo "GO"
    echo ":setvar ETIQ antes"; armar_cat 00_conteo.sql
    echo ":setvar INI $INI"; echo ":setvar MODO cuenta"
    for f in 00_limpieza 10_programa 15_cambio_referencia 20_lecturas 30_derivados; do armar_cat $f.sql; done
    echo ":setvar MES 2026-07-01"; armar_cat resolver_mes.sql; echo ":setvar MES 2026-08-01"; armar_cat resolver_mes.sql
    armar_cat 35_limpieza_falsos.sql
    for f in 40_produccion 45_contadores 50_revision 60_comprobacion; do armar_cat $f.sql; done
    echo ":setvar ETIQ despues"; armar_cat 00_conteo.sql
    echo "IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;"; echo "PRINT '# cuenta terminada: TODO DESHECHO (ROLLBACK), nada quedo escrito';"; echo "GO"
  } > cuenta_todo.sql
  run cuenta cuenta_todo.sql $V
  A=$(norm x_cuenta_todo.sql.out | wc -l); echo "######## L2/L5/L6 antes = despues: $([ "$A" = "1" ] && echo SI || echo NO) ########"
  echo "######## cuenta terminada (nada quedo escrito) ########"; exit 0
fi
run 00 00_conteo.sql -v ETIQ=antes; cp x_00_conteo.sql.out antes.out
run 00 00_limpieza.sql $V
run 10 10_programa.sql $V
run 15 15_cambio_referencia.sql $V
run 20 20_lecturas.sql $V
run 30 30_derivados.sql $V
run 30 resolver_mes.sql -v MES=2026-07-01
run 30 resolver_mes.sql -v MES=2026-08-01
run 35 35_limpieza_falsos.sql $V
run 40 40_produccion.sql $V
run 45 45_contadores.sql $V
run 50 50_revision.sql $V
run 60 60_comprobacion.sql $V
run 60 00_conteo.sql -v ETIQ=despues; cp x_00_conteo.sql.out despues.out
if [ -f antes.out ] && [ "$(norm antes.out despues.out | wc -l)" = "1" ]; then echo "######## L2/L5/L6 antes = despues: SI ########"; else echo "######## ATENCION: conteos de L2/L5/L6 distintos antes/despues (o falta antes.out si arrancaste en otra etapa) ########"; fi
echo "######## minado L3 lote 2 terminado (la verificacion la corre otro agente) ########"
