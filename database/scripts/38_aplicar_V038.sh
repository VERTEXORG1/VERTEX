#!/bin/bash
# 38_aplicar_V038.sh  (F07 / S3 · calculo por sonda y kWh por equipo). Corre EN ESTE PC desde Git Bash sobre VERTEX_PRUEBA.
# A) migracion V038  B) procedimientos en orden  C) pruebas V038 (ROLLBACK)  D) corte de JULIO sin @instante (llena ProduccionLoteEquipo, origen CORTE_MES) y muestra el lote A.
# Sin reversa (dec. 112). No hace respaldo: el corte rehace ProduccionLoteMes del mes y solo agrega filas por equipo. Uso: bash database/scripts/38_aplicar_V038.sh
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd); SRC="$AQUI/.."; D="${TEMP:-/tmp}/vx_s38"; WRK=$D/work; DB=VERTEX_PRUEBA
mkdir -p "$WRK"; exec > >(tee -a "$D/aplicar_V038_$(date -u +%Y%m%d_%H%M%S).log") 2>&1
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
FILES="V038__calculo_por_sonda_y_kwh_por_equipo R__fn_vx_ubicacion_cero_en R__fn_vx_lote_equipo_5min R__fn_vx_lote_equipo_total R__fn_vx_lecturas_equipo_conexion R__sp_vx_produccion_corte_mes R__sp_vx_compilacion_datos R__sp_vx_estados_recalcular R__sp_vx_resumen_estados V038_calculo_por_sonda_pruebas"
for f in $FILES; do
  case "$f" in V038__*) F="$SRC/migrations/$f.sql";; V038_*) F="$SRC/tests/$f.sql";; *) F="$SRC/procedures/$f.sql";; esac
  [ -f "$F" ] || { echo "ERROR: falta $F"; exit 1; }
  if head -c2 "$F" | grep -q $'\xff\xfe'; then iconv -f UTF-16 -t UTF-8 "$F" > "$WRK/$f.sql"; else cp "$F" "$WRK/$f.sql"; fi
  sed -i '1s/^\xEF\xBB\xBF//; s/\r$//' "$WRK/$f.sql"
done
echo "-- A) migracion"; Q -d $DB -i "$WRK/V038__calculo_por_sonda_y_kwh_por_equipo.sql"
echo "-- B) procedimientos (orden: ubicacion, 5min, total, conexion, corte, datos, estados, resumen)"
for f in R__fn_vx_ubicacion_cero_en R__fn_vx_lote_equipo_5min R__fn_vx_lote_equipo_total R__fn_vx_lecturas_equipo_conexion R__sp_vx_produccion_corte_mes R__sp_vx_compilacion_datos R__sp_vx_estados_recalcular R__sp_vx_resumen_estados; do
  Q -d $DB -i "$WRK/$f.sql" > /dev/null || { echo "ERROR instalando $f"; exit 1; }; echo "   ok $f"
done
echo "-- C) pruebas"; Q -d $DB -i "$WRK/V038_calculo_por_sonda_pruebas.sql"
echo "-- D) corte de julio (llena ProduccionLoteEquipo del lote A)"
Q -d $DB -Q "EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = NULL, @devolver = 1; SELECT lote_id, mes, equipo_num, kwh, seg_marcha, origen FROM dbo.ProduccionLoteEquipo WHERE lote_id = 158 ORDER BY equipo_num"
echo "== fin V038"
