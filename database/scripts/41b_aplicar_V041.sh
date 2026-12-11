#!/bin/bash
# 41b_aplicar_V041.sh  (F07 · resultados individuales por procedimiento). Corre EN ESTE PC desde Git Bash sobre VERTEX_PRUEBA.
# 0) guarda: MODO_DEMO_SIN_SELLO = 1 o se detiene  A) migracion: V041 no lleva cambios de esquema (los indices UX_ResultadoVigente* ya existen)  B) procedimiento
# C) pruebas V041 del agente QA (ROLLBACK)  D) estado informativo. La corrida real sobre el lote A va en minado_1b2_loteA/41_minado_1b2_loteA.sh (etapa 50).
# Reversa: DROP PROCEDURE dbo.sp_vx_resultados_individuales_recalcular (y, si se quiere, DELETE de las filas con precargado_demo = 0 de ResultadosIndividuales). Uso: bash database/scripts/41b_aplicar_V041.sh
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd); SRC="$AQUI/.."; D="${TEMP:-/tmp}/vx_s41b"; WRK=$D/work; DB=VERTEX_PRUEBA
mkdir -p "$WRK"; exec > >(tee -a "$D/aplicar_V041_$(date -u +%Y%m%d_%H%M%S).log") 2>&1
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
echo "-- 0) guarda MODO_DEMO_SIN_SELLO"
MODO=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT ISNULL((SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO'), N'?')" | tr -d '[:space:]')
[ "$MODO" = "1" ] || { echo "ERROR: MODO_DEMO_SIN_SELLO = '$MODO' (se esperaba 1). No se aplica nada: nada debe bloquear el minado."; exit 1; }
F="$SRC/procedures/R__sp_vx_resultados_individuales_recalcular.sql"
[ -f "$F" ] || { echo "ERROR: falta $F"; exit 1; }
if head -c2 "$F" | grep -q $'\xff\xfe'; then iconv -f UTF-16 -t UTF-8 "$F" > "$WRK/sp.sql"; else cp "$F" "$WRK/sp.sql"; fi
sed -i '1s/^\xEF\xBB\xBF//; s/\r$//' "$WRK/sp.sql"
echo "-- A) migracion: sin cambios de esquema en V041"
echo "-- B) procedimiento"; Q -d $DB -i "$WRK/sp.sql" > /dev/null || { echo "ERROR instalando sp_vx_resultados_individuales_recalcular"; exit 1; }; echo "   ok R__sp_vx_resultados_individuales_recalcular"
echo "-- C) pruebas V041 del agente QA"
T="$SRC/tests/V041_resultados_individuales_pruebas_qa.sql"; sed "1s/^\xEF\xBB\xBF//; s/\r$//" "$T" > "$WRK/qa.sql"; Q -d $DB -i "$WRK/qa.sql"
echo "-- D) estado"
Q -d $DB -Q "SELECT tipo_resultado, COUNT(*) filas, SUM(CAST(is_current AS INT)) vigentes FROM dbo.ResultadosIndividuales GROUP BY tipo_resultado"
echo "== fin V041"
