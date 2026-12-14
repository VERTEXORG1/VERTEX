#!/bin/bash
# Auditoria de una linea y un mes. Uso: correr_linea.sh <linea> <mes0_utc> <mes1_utc> <carpeta_salida> [carpeta_crudo_existente]
# mes0/mes1 = dia 1 05:00Z .. dia 1 siguiente 05:00Z. Intermedios pesados en $SCR/<nombre>, nunca en el repo.
unset SQLCMDUSER SQLCMDPASSWORD
SCR=${SCR:-/c/Users/ISLENDER/AppData/Local/Temp/claude/s/681611004392/scratchpad/audit}
H="$(cd "$(dirname "$0")" && pwd)"; LIN=$1; OUT=$4; NOM=$(basename "$OUT"); SC="$SCR/$NOM"; mkdir -p "$SC" "$OUT"
eval "$(python "$(cygpath -w "$H/config.py")" "$LIN" "$2" "$3" "$(cygpath -w "$SC")")" || exit 1
echo "== $NOM ext $EXT_A -> $EXT_B cajas $CAJA_MIN-$CAJA_MAX"
if [ -n "$5" ]; then mkdir -p "$SC/crudo"; cp "$5"/crudo_*.psv "$SC/crudo/"; else "$H/extraer_crudo.sh" "$SC/crudo"; fi
"$H/volcar_registro.sh" "$SC/reg" | tr '\n' ' '
export VX_SC="$(cygpath -w "$SC")"; O="$(cygpath -w "$OUT")"
python "$(cygpath -w "$H/auditar.py")" "$O" > "$SC/auditar.log" 2>&1 || { tail -20 "$SC/auditar.log"; exit 1; }
python "$(cygpath -w "$H/cuadres.py")" "$O" > /dev/null && cp "$SC/cfg.json" "$OUT/_config.json" && echo "OK $NOM"
