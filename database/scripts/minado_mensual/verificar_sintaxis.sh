#!/bin/bash
# verificar_sintaxis.sh - bash -n de los .sh y SET PARSEONLY de los .sql YA expandidos (includes y H() sustituidos). No ejecuta nada en la base.
source "$(dirname "$0")/lib.sh"
for s in "$GEN_DIR"/*.sh; do bash -n "$s" && echo "bash -n ok: $(basename "$s")"; done
for f in $(ls *.sql | grep -v -E '\.inc\.sql$|^x_|^p_|^pp_|^errores_|^cuenta_|^resolver_mes'); do
  armar "$f" "p_$f"; { echo "SET PARSEONLY ON;"; cat "p_$f"; } > "pp_$f"
  rc=0; Q -d "$DB" -h -1 -v MES=2026-08-01 -v MES_DESDE=2026-07-01 -v MODO=completa -v LINEA=5 -v HASTA=AUTO -v L0=AUTO -v LINEAS=2_3_5_6 -v INI=20261211000000000 -i "pp_$f" > "pp_$f.out" 2>&1 || rc=$?
  if [ "$rc" = "0" ] && ! grep -q -E 'Msg |Level ' "pp_$f.out"; then echo "parse ok: $f"; else echo "PARSE ERROR: $f"; grep -E 'Msg |Level ' "pp_$f.out" | head -5 | cut -c1-250; fi
done
f=resolver_mes.sql; armar "$f" "p_$f"; { echo "SET PARSEONLY ON;"; cat "p_$f"; } > "pp_$f"; Q -d "$DB" -h -1 -v MES=2026-08-01 -i "pp_$f" > "pp_$f.out" 2>&1; grep -q -E 'Msg |Level ' "pp_$f.out" && { echo "PARSE ERROR: $f"; grep -E 'Msg ' "pp_$f.out" | head -3; } || echo "parse ok: $f"
