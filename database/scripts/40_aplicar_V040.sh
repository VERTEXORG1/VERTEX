#!/bin/bash
# 40_aplicar_V040.sh  (F07 · detector de relevos incremental). Corre EN ESTE PC desde Git Bash sobre VERTEX_PRUEBA.
# 0) guarda: MODO_DEMO_SIN_SELLO = 1 o se detiene  A) migracion V040  B) procedimiento  C) pruebas V040 del agente QA independiente (ROLLBACK)  D) corrida real incremental (informativa).
# Reversa: scripts/40_revertir_V040.sql. Uso: bash database/scripts/40_aplicar_V040.sh
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd); SRC="$AQUI/.."; D="${TEMP:-/tmp}/vx_s40"; WRK=$D/work; DB=VERTEX_PRUEBA
mkdir -p "$WRK"; exec > >(tee -a "$D/aplicar_V040_$(date -u +%Y%m%d_%H%M%S).log") 2>&1
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
echo "-- 0) guarda MODO_DEMO_SIN_SELLO"
MODO=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT ISNULL((SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO'), N'?')" | tr -d '[:space:]')
[ "$MODO" = "1" ] || { echo "ERROR: MODO_DEMO_SIN_SELLO = '$MODO' (se esperaba 1). No se aplica nada: nada debe bloquear el minado."; exit 1; }
FILES="V040__detector_relevos_incremental R__sp_vx_cambios_estado_detectar V040_detector_incremental_pruebas_qa"
for f in $FILES; do
  case "$f" in V040__*) F="$SRC/migrations/$f.sql";; V040_*) F="$SRC/tests/$f.sql";; *) F="$SRC/procedures/$f.sql";; esac
  [ -f "$F" ] || { echo "ERROR: falta $F"; exit 1; }
  if head -c2 "$F" | grep -q $'\xff\xfe'; then iconv -f UTF-16 -t UTF-8 "$F" > "$WRK/$f.sql"; else cp "$F" "$WRK/$f.sql"; fi
  sed -i '1s/^\xEF\xBB\xBF//; s/\r$//' "$WRK/$f.sql"
done
echo "-- A) migracion"; Q -d $DB -i "$WRK/V040__detector_relevos_incremental.sql"
echo "-- B) procedimiento"; Q -d $DB -i "$WRK/R__sp_vx_cambios_estado_detectar.sql" > /dev/null || { echo "ERROR instalando el detector"; exit 1; }; echo "   ok R__sp_vx_cambios_estado_detectar"
echo "-- C) pruebas"; Q -d $DB -i "$WRK/V040_detector_incremental_pruebas_qa.sql"
echo "-- D) estado de la marca (la primera corrida real, sin marca, recorre todo; no se ejecuta aqui)"
Q -d $DB -Q "SELECT clave, valor FROM dbo.ConfiguracionSistema WHERE clave LIKE 'DETECTOR_RELEVOS%'"
echo "== fin V040"
