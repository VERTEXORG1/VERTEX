#!/bin/bash
# 52_aplicar_programa_modificar.sh  (F07 · @agregar en sp_vx_programa_modificar). Corre EN ESTE PC desde Git Bash sobre VERTEX_PRUEBA. Solo reinstala el procedimiento (sin tablas, sin datos).
# Guarda: base = VERTEX_PRUEBA. Despues comprueba que el procedimiento quedo con @agregar. Reversa: scripts/52_revertir_programa_modificar.sql (version anterior).
# Uso: bash database/scripts/52_aplicar_programa_modificar.sh
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd); SRC="$AQUI/.."; D="${TEMP:-/tmp}/vx_s52"; DB=VERTEX_PRUEBA
mkdir -p "$D"
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
ACT=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT DB_NAME()" | tr -d '[:space:]')
[ "$ACT" = "VERTEX_PRUEBA" ] || { echo "ERROR: la conexion apunta a '$ACT', no a VERTEX_PRUEBA"; exit 1; }
F="$SRC/procedures/R__sp_vx_programa_modificar.sql"; [ -f "$F" ] || { echo "ERROR: falta $F"; exit 1; }
if head -c2 "$F" | grep -q $'\xff\xfe'; then iconv -f UTF-16 -t UTF-8 "$F" > "$D/pm.sql"; else cp "$F" "$D/pm.sql"; fi
sed -i '1s/^\xEF\xBB\xBF//; s/\r$//' "$D/pm.sql"
Q -d $DB -i "$D/pm.sql" > /dev/null || { echo "ERROR instalando sp_vx_programa_modificar"; exit 1; }
N=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.parameters WHERE object_id = OBJECT_ID('dbo.sp_vx_programa_modificar') AND name = '@agregar'" | tr -d '[:space:]')
[ "$N" = "1" ] && echo "== ok: sp_vx_programa_modificar con @agregar" || { echo "ERROR: el procedimiento no quedo con @agregar"; exit 1; }
