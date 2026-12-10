#!/bin/bash
# corre_loteA.sh - minado DESDE CERO del LOTE A de la linea 2 (julio 2026) sobre VERTEX_PRUEBA (nunca VERTEX_DEMO). Asume V036 y V037 ya aplicadas. Una sola corrida, sin detenerse.
# Uso (Git Bash, SQL Server local con autenticacion de Windows):   bash database/scripts/minado_L2_loteA/corre_loteA.sh [desde_etapa]     (acepta «20» o «desde 20»)
#   Sin argumento corre desde 00 y VACIA TODO jul-ago (lo minado), dejando catalogo, ubicaciones de siembra, usuarios y frontend.
# Las comprobaciones NO detienen: registran por fila en MinadoError (corregir en la pestaña Errores del minado). Solo detienen: base distinta de VERTEX_PRUEBA y errores SQL reales (entonces dice cual etapa).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
[ "${1:-}" = "desde" ] && shift
DESDE=${1:-00}
ETAPAS="00_vaciar 10_calendario_programa 20_lecturas 40_produccion 60_revision 70_resumen"
case " $ETAPAS " in *" ${DESDE}_"*) ;; *) echo "ERROR: etapa inicial '$DESDE' no valida. Opciones: 00 10 20 40 60 70"; exit 2;; esac
echo "######## minado L2 lote A: desde la etapa $DESDE ########"
for e in $ETAPAS; do
  n=${e%%_*}; [ "$n" \< "$DESDE" ] && continue
  echo "######## etapa $e ########"
  bash "$AQUI/$e.sh" || { echo "DETENIDO: fallo la etapa $e. No se siguio con las demas."; exit 1; }
done
echo "######## minado L2 lote A terminado (los errores estan en MinadoError; la verificacion corre otro agente) ########"
