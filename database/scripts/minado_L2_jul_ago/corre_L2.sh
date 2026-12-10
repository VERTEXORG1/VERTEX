#!/bin/bash
# corre_L2.sh - minado de la LINEA 2, julio y agosto 2026, sobre VERTEX_PRUEBA (nunca VERTEX_DEMO). Sin respaldos ni reversas (norma del minado).
# Uso (Git Bash, SQL Server local con autenticacion de Windows):   bash database/scripts/minado_L2_jul_ago/corre_L2.sh [desde_etapa]     (acepta «40» o «desde 40»)
#   Sin argumento corre desde 00 y VACIA TODO jul-ago; para no re-minar 10-30 usar «35» (limpia 021/039 de lo ya minado y sigue) o «40».
# Cada etapa va en su propia transaccion con guarda de base. Las comprobaciones de 40 y 50 NO detienen: registran por fila en MinadoError; solo detienen la base distinta de VERTEX_PRUEBA,
# los datos previos que faltan y los errores SQL reales (entonces dice cual etapa y sigue sin las demas). Si falla la 20, volver a correr desde 00.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
[ "${1:-}" = "desde" ] && shift
DESDE=${1:-00}
ETAPAS="00_vaciar 10_calendario_programa 15_cambios_cero 20_lecturas 30_cambios_formato_paros 35_ajuste_relevos 40_produccion 50_anomalias_mantenimiento 60_revision"
case " $ETAPAS " in *" ${DESDE}_"*) ;; *) echo "ERROR: etapa inicial '$DESDE' no valida. Opciones: 00 10 15 20 30 35 40 50 60"; exit 2;; esac
echo "######## minado L2 jul-ago: desde la etapa $DESDE ########"
for e in $ETAPAS; do
  n=${e%%_*}; [ "$n" \< "$DESDE" ] && continue
  echo "######## etapa $e ########"
  bash "$AQUI/$e.sh" || { echo "DETENIDO: fallo la etapa $e. No se siguio con las demas."; exit 1; }
done
echo "######## minado L2 jul-ago terminado (los errores de las guardas y de la revision estan en MinadoError; la verificacion corre otro agente) ########"
