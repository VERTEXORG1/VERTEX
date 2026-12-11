#!/bin/bash
# 39_aplicar_V039.sh  (F07 / Fase 1b-1 · eventos por sonda/postura, conexion por sonda, manual como senal). Corre EN ESTE PC desde Git Bash sobre VERTEX_PRUEBA.
# 0) guarda: MODO_DEMO_SIN_SELLO = 1 o se detiene  A) migracion V039  B) procedimientos en orden  C) pruebas V039 (ROLLBACK)  D) estados del CERO 162 con el algoritmo v3 (informativo).
# Sin reversa (dec. 112). No toca datos: los estados se recalculan solos (la huella v3 invalida la cache). Uso: bash database/scripts/39_aplicar_V039.sh
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd); SRC="$AQUI/.."; D="${TEMP:-/tmp}/vx_s39"; WRK=$D/work; DB=VERTEX_PRUEBA
mkdir -p "$WRK"; exec > >(tee -a "$D/aplicar_V039_$(date -u +%Y%m%d_%H%M%S).log") 2>&1
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
echo "-- 0) guarda MODO_DEMO_SIN_SELLO"
MODO=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT ISNULL((SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO'), N'?')" | tr -d '[:space:]')
[ "$MODO" = "1" ] || { echo "ERROR: MODO_DEMO_SIN_SELLO = '$MODO' (se esperaba 1). No se aplica nada: nada debe bloquear el minado."; exit 1; }
FILES="V039__eventos_sonda_postura_y_conexion_por_sonda R__fn_vx_ubicacion_cero_en R__fn_vx_conexion_en R__fn_vx_estados_parametros R__sp_vx_estados_recalcular R__sp_vx_resumen_estados R__sp_vx_cambios_estado_detectar R__sp_vx_equipo_mover R__sp_vx_compilacion_mensual R__sp_vx_archivo_mensual_registrar R__sp_vx_produccion_lote_cerrar V039_eventos_sonda_postura_pruebas"
for f in $FILES; do
  case "$f" in V039__*) F="$SRC/migrations/$f.sql";; V039_*) F="$SRC/tests/$f.sql";; *) F="$SRC/procedures/$f.sql";; esac
  [ -f "$F" ] || { echo "ERROR: falta $F"; exit 1; }
  if head -c2 "$F" | grep -q $'\xff\xfe'; then iconv -f UTF-16 -t UTF-8 "$F" > "$WRK/$f.sql"; else cp "$F" "$WRK/$f.sql"; fi
  sed -i '1s/^\xEF\xBB\xBF//; s/\r$//' "$WRK/$f.sql"
done
echo "-- A) migracion"; Q -d $DB -i "$WRK/V039__eventos_sonda_postura_y_conexion_por_sonda.sql"
echo "-- B) procedimientos (orden: ubicacion, conexion, parametros, estados, resumen, detector, mover, compilacion, archivo, cierre de lote)"
for f in R__fn_vx_ubicacion_cero_en R__fn_vx_conexion_en R__fn_vx_estados_parametros R__sp_vx_estados_recalcular R__sp_vx_resumen_estados R__sp_vx_cambios_estado_detectar R__sp_vx_equipo_mover R__sp_vx_compilacion_mensual R__sp_vx_archivo_mensual_registrar R__sp_vx_produccion_lote_cerrar; do
  Q -d $DB -i "$WRK/$f.sql" > /dev/null || { echo "ERROR instalando $f"; exit 1; }; echo "   ok $f"
done
echo "-- C) pruebas"; Q -d $DB -i "$WRK/V039_eventos_sonda_postura_pruebas.sql"
echo "-- D) estados del CERO 162 (algoritmo v3, recalculo completo)"
Q -d $DB -Q "DECLARE @e UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE equipo_num = 162); EXEC dbo.sp_vx_estados_recalcular @equipo_id = @e, @completo = 1; SELECT segmento, COUNT(*) tramos, SUM(registros) registros FROM dbo.EstadoTramos WHERE equipo_id = @e GROUP BY segmento ORDER BY 1"
echo "== fin V039"
