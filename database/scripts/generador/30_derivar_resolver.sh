#!/bin/bash
# 30_derivar_resolver.sh [mes=2026-07-01] - derivados de las lecturas del mes y resolucion de la Bandeja, solo con procedimientos normales (@instante explicito):
#   sp_vx_interrupciones_revisar, sp_vx_cambios_estado_detectar, sp_vx_paros_revisar (dia a dia, @instante = fin del dia), sp_vx_interrupcion_resolver y sp_vx_paro_clasificar (resolver_mes.sql: ~70 %;
#   queda sin resolver la ultima ENERGIA_CAJA y el ultimo bajon del mes). Las huerfanas sin sonda NO se resuelven. Idempotente: solo actua sobre lo pendiente.
source "$(dirname "$0")/lib.sh"
MES=${1:-2026-07-01}
echo "== $(date -u +%FT%TZ) derivar mes $MES"
sql_ok derivar_mes.sql -v MES=$MES || { echo "FALLO al derivar"; exit 1; }
NXT=$(date -u -d "$MES + 1 month" +%F)
d=$MES
while [ "$d" != "$NXT" ]; do
  sql_ok paros_dia.sql -v DIA=$d || { echo "FALLO paros $d"; exit 1; }
  d=$(date -u -d "$d + 1 day" +%F)
done
echo "== $(date -u +%FT%TZ) resolver mes $MES (Bandeja)"
sql_ok resolver_mes.sql -v MES=$MES | grep -E "ahora=|Msg |Error"
[ "${PIPESTATUS[0]}" != "0" ] && { echo "FALLO al resolver"; exit 1; }
echo "== $(date -u +%FT%TZ) fin 30_derivar_resolver $MES"
