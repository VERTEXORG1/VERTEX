#!/bin/bash
# CEROS: extrae solo las cajas y dias necesarios. Uso: correr_ceros.sh <carpeta_salida>
unset SQLCMDUSER SQLCMDPASSWORD
SCR=${SCR:-/c/Users/ISLENDER/AppData/Local/Temp/claude/s/681611004392/scratchpad/audit}
H="$(cd "$(dirname "$0")" && pwd)"; OUT=$1; SC="$SCR/CEROS"; mkdir -p "$SC" "$OUT"
export JOBS="19|2026-07-11T05:00:00|2026-07-16T05:00:00 59|2026-08-16T05:00:00|2026-08-21T05:00:00 11|2026-09-17T05:00:00|2026-09-22T05:00:00 25|2026-10-05T05:00:00|2026-10-10T05:00:00 46|2026-11-30T05:00:00|2026-12-05T05:00:00 19|2026-08-11T05:00:00|2026-08-16T05:00:00 25|2026-10-19T05:00:00|2026-10-24T05:00:00"
"$H/extraer_crudo.sh" "$SC/crudo"
export CAJA_F="in (11,19,25,46,59)" SIS_F="in (2,3,5,6)" INV_F="in (166,181,193,194,235,236,262)" EXT_A=2026-07-10T05:00:00 EXT_B=2026-12-06T00:00:00
export LEC_T="((instante>='2026-07-11T05:00:00' and instante<'2026-07-16T05:00:00') or (instante>='2026-08-16T05:00:00' and instante<'2026-08-21T05:00:00') or (instante>='2026-09-17T05:00:00' and instante<'2026-09-22T05:00:00') or (instante>='2026-10-05T05:00:00' and instante<'2026-10-10T05:00:00') or (instante>='2026-11-30T05:00:00' and instante<'2026-12-05T05:00:00') or (instante>='2026-08-11T05:00:00' and instante<'2026-08-16T05:00:00') or (instante>='2026-10-19T05:00:00' and instante<'2026-10-24T05:00:00'))"
"$H/volcar_registro.sh" "$SC/reg" | tr '\n' ' '
export VX_SC="$(cygpath -w "$SC")"
python "$(cygpath -w "$H/auditar_ceros.py")" "$(cygpath -w "$OUT")" "CERO-069|2026-07-11|2026-07-15" "CERO-036|2026-08-16|2026-08-20" "CERO-060|2026-09-17|2026-09-21" "CERO-059|2026-10-05|2026-10-09" "CERO-017|2026-11-30|2026-12-04" "CERO-069|2026-08-11|2026-08-15" "CERO-059|2026-10-19|2026-10-23"
