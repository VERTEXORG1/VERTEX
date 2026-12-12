#!/bin/bash
# verificar_sintaxis.sh - bash -n de los .sh y SET PARSEONLY de los .sql YA expandidos (includes y H() sustituidos). No ejecuta nada en la base.
source "$(dirname "$0")/lib.sh"
for s in "$GEN_DIR"/*.sh; do bash -n "$s" && echo "bash -n ok: $(basename "$s")"; done
for f in $(ls *.sql | grep -v -E '\.inc\.sql$|^x_|^p_|^pp_|^errores_|^cuenta_|^correccion_'); do
  armar "$f" "p_$f"; { echo "SET PARSEONLY ON;"; cat "p_$f"; } > "pp_$f"
  rc=0; Q -d "$DB" -h -1 -v MODO=completa -v ETIQ=x -v LINEA=TODAS -v TRAMO=TODOS -v DESDE=AUTO -v HASTA=AUTO -v INI=20261211000000000 -i "pp_$f" > "pp_$f.out" 2>&1 || rc=$?
  if [ "$rc" = "0" ] && ! grep -q -E 'Msg |Level ' "pp_$f.out"; then echo "parse ok: $f"; else echo "PARSE ERROR: $f"; grep -E 'Msg |Level ' "pp_$f.out" | head -5 | cut -c1-250; fi
done
