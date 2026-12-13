#!/bin/bash
# corre_mes.sh - minado mensual ago-dic 2026 sobre VERTEX_PRUEBA (nunca VERTEX_DEMO). Orden del PLAN.md. Los errores NO detienen: cada etapa/dia va en TRY/CATCH y, si algo falla, se registra (MinadoError) y sigue.
# Uso:  MES=2026-08 [LINEAS=2,3,5,6] [HASTA=AUTO|aaaammddhhmm] bash corre_mes.sh cuenta
#          -> por linea, UNA transaccion con ROLLBACK: 2 dias desde el ultimo dato (05 10 15 20 30 40 50 60 75). Nada queda escrito. (Los motores de tramo no entran en cuenta: usa minado_tramos/corre.sh cuenta.)
#       CONFIRMO=SI MES=2026-08 [LINEAS=5,6] [HASTA=202609010500] [DESDE_ETAPA=20] bash corre_mes.sh completa
#          -> de verdad. Por linea: 05 programa, 10 paros, 15 relevos CEROS, 20 lecturas CEROS, 25 tramos (minado_tramos 20/25/30), 30 derivados, 40 mantenimiento, 50 produccion, 60 contadores, 75 paros abiertos.
#             Luego (una vez): 70 limpieza de CambiosEstado ajenos, 78 resolver_mes de cada mes tocado, 80 minado_indexar/revisar + corte_mes (no diciembre). DESDE_ETAPA reanuda (cada etapa es repetible); L0 de cada linea queda en l0_<MES>_L<n>.txt.
# Cada etapa imprime su duracion (t=Ns). Salida completa: <MES>_<modo>_salida.txt. Al final: resumen de errores abiertos.
AQUI=$(cd "$(dirname "$0")" && pwd)
MODO=${1:-}; MESX=${MES:-}; LINEAS=${LINEAS:-2,3,5,6}; HASTA=${HASTA:-AUTO}; DESDE_ETAPA=${DESDE_ETAPA:-00}
case "$MODO" in cuenta) ;; completa) [ "${CONFIRMO:-}" = "SI" ] || { echo "ERROR: el modo completa exige CONFIRMO=SI"; exit 2; };; *) echo "Uso: MES=aaaa-mm corre_mes.sh cuenta | CONFIRMO=SI MES=aaaa-mm corre_mes.sh completa"; exit 2;; esac
[[ "$MESX" =~ ^2026-(0[89]|1[0-2])$ ]] || { echo "ERROR: MES debe ser 2026-08 .. 2026-12"; exit 2; }
source "$AQUI/lib.sh"
MESD="${MESX}-01"; SAL="$AQUI/${MESX}_${MODO}_salida.txt"
exec > >(tee -a "$SAL") 2>&1
echo "######## minado mensual $MESX ($MODO) lineas=$LINEAS hasta=$HASTA inicio $(date '+%F %T') ########"
Q -d "$DB" -h -1 -Q "SET NOCOUNT ON; DECLARE @n DATETIME2(3) = SYSUTCDATETIME(); SELECT CONVERT(VARCHAR(8), @n, 112) + REPLACE(REPLACE(CONVERT(VARCHAR(12), @n, 114), ':', ''), '.', '')" | tr -d '[:space:]' > "$W/inicio_corrida.txt"
INI=$(cat "$W/inicio_corrida.txt")
run(){ local n=$1 t0=$(date +%s); shift; [ "$n" \< "$DESDE_ETAPA" ] && return 0; echo "---- etapa $n ($*)"; etapa "$@" || echo "ERROR en etapa $n: se registra y SIGUE"; echo "     t=$(( $(date +%s) - t0 ))s"; }
runT(){ local n=$1 t0=$(date +%s); shift; [ "$n" \< "$DESDE_ETAPA" ] && return 0; echo "---- etapa $n tramos ($*)"; etapaT "$@" || echo "ERROR en tramos $n: se registra y SIGUE"; echo "     t=$(( $(date +%s) - t0 ))s"; }
MIN_L0=999999999999
for L in ${LINEAS//,/ }; do
  V="-v MODO=$MODO -v LINEA=$L -v MES=$MESD -v HASTA=$HASTA -v LINEAS=${LINEAS//,/_} -v INI=$INI -v MES_DESDE=$MESD"
  echo "######## L$L ########"
  etapa 00_rango.sql $V -v L0=AUTO | tee "$W/rango.txt"
  R=$(grep -m1 '# RANGO' "$W/rango.txt" || true); NLOT=$(echo "$R" | sed -n 's/.*LOTES=\([0-9]*\).*/\1/p'); LF=$(echo "$R" | sed -n 's/.* LF=\([0-9]*\).*/\1/p'); L0A=$(echo "$R" | sed -n 's/.* L0=\([0-9]*\).*/\1/p')
  if [ -z "${NLOT:-}" ] || [ "$NLOT" = "0" ]; then echo "L$L sin lotes en el plan (apagada): se salta"; continue; fi
  S="$AQUI/l0_${MESX}_L${L}.txt"; [ "$MODO" = "completa" ] && { [ -s "$S" ] || echo "$L0A" > "$S"; L0=$(cat "$S"); } || L0=$L0A
  [ "$LF" -le "$L0" ] && { echo "L$L: sin datos que minar este mes (LF $LF <= L0 $L0)"; continue; }
  [ "$L0" -lt "$MIN_L0" ] && MIN_L0=$L0
  V="$V -v L0=$L0"
  if [ "$MODO" = "cuenta" ]; then
    { echo "SET XACT_ABORT OFF;"; echo "BEGIN TRANSACTION;"; echo "GO"
      for f in 05_programa 10_paros 15_relevos 20_lecturas 30_derivados 40_mantenimiento 50_produccion 60_contadores 75_paros_abiertos; do armar $f.sql x_$f.sql; cat x_$f.sql; echo; echo "GO"; done
      echo "IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;"; echo "PRINT '# cuenta terminada: TODO DESHECHO (ROLLBACK), nada quedo escrito';"; echo "GO"
    } > cuenta_L$L.sql
    t0=$(date +%s); etapa cuenta_L$L.sql $V; echo "     t=$(( $(date +%s) - t0 ))s"
    continue
  fi
  run 05 05_programa.sql $V; run 10 10_paros.sql $V; run 15 15_relevos.sql $V; run 20 20_lecturas.sql $V
  runT 25 20_lecturas.sql -v MODO=completa -v LINEA=$L -v TRAMO=TODOS -v DESDE=${L0:0:12} -v HASTA=${LF:0:12}
  runT 25 25_unir_sesiones.sql -v MODO=completa -v LINEA=$L -v TRAMO=TODOS -v DESDE=${L0:0:12} -v HASTA=${LF:0:12}
  runT 25 30_derivados.sql -v MODO=completa -v LINEA=$L -v TRAMO=TODOS -v DESDE=${L0:0:12} -v HASTA=${LF:0:12}
  run 30 30_derivados.sql $V; run 40 40_mantenimiento.sql $V; run 50 50_produccion.sql $V; run 60 60_contadores.sql $V; run 75 75_paros_abiertos.sql $V
done
if [ "$MODO" = "completa" ]; then
  FIRST=${LINEAS%%,*}; V="-v MODO=completa -v LINEA=$FIRST -v MES=$MESD -v HASTA=$HASTA -v LINEAS=${LINEAS//,/_} -v INI=$INI -v L0=AUTO"
  # meses tocados: del mes del primer dato (L0 menos 5 h, aprox. por el dia) al mes minado
  MD="${MESD}"; if [ "$MIN_L0" != "999999999999" ]; then MD="${MIN_L0:0:4}-${MIN_L0:4:2}-01"; fi
  V="$V -v MES_DESDE=$MD"
  run 70 70_limpieza.sql $V
  m="$MD"; while [ "$m" \< "$MESD" ] || [ "$m" = "$MESD" ]; do run 78 resolver_mes.sql -v MES=$m; m=$(date -d "$m +1 month" +%F); done
  run 80 80_cierre.sql $V
fi
echo "######## RESUMEN de errores ABIERTOS (MinadoError) ########"
Q -d "$DB" -h -1 -s"|" -Q "SET NOCOUNT ON; SELECT '# ' + e.Codigo + ' = ' + CAST(COUNT(*) AS VARCHAR(9)) FROM dbo.MinadoError e WHERE e.Estado = 'ABIERTO' GROUP BY e.Codigo; SELECT '# TOTAL ABIERTOS = ' + CAST(COUNT(*) AS VARCHAR(9)) FROM dbo.MinadoError WHERE Estado = 'ABIERTO'"
echo "######## fin $(date '+%F %T'); la verificacion la corre otro agente ########"
