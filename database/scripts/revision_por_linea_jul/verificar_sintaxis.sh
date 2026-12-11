#!/bin/bash
# verificar_sintaxis.sh - bash -n de los .sh y SET PARSEONLY de los .sql (guiones con variables sustituidas) y de los R__ tocados. No ejecuta nada en la base.
source "$(dirname "$0")/lib.sh"
for s in "$GEN_DIR"/*.sh; do bash -n "$s" && echo "bash -n ok: $(basename "$s")"; done
chk(){ local n=$1 f=$2; { echo "SET PARSEONLY ON;"; perl -pe 's/^\xEF\xBB\xBF//' "$f"; echo; } > "pp_$n"
  rc=0; Q -d "$DB" -h -1 -v MODO=completa -v MES=2026-07-01 -v ETIQ=x -i "pp_$n" > "pp_$n.out" 2>&1 || rc=$?
  if [ "$rc" = "0" ] && ! grep -q -E 'Msg |Level ' "pp_$n.out"; then echo "parse ok: $n"; else echo "PARSE ERROR: $n"; grep -E 'Msg |Level ' "pp_$n.out" | head -5 | cut -c1-250; fi; }
for f in 00_conteo_L2.sql 15_corte_falso.sql 30_revision.sql 40_estado.sql 50_verificar.sql 60_revision.sql resolver_mes.sql; do chk "$f" "$f"; done
for p in $LISTA_PROC; do chk "$p.sql" "$PROC_DIR/$p.sql"; done
for p in R__sp_vx_interrupciones_revisar R__sp_vx_paros_revisar R__sp_vx_cambios_estado_detectar R__sp_vx_minado_revisar; do chk "previo_$p.sql" "$PREVIO_DIR/$p.sql"; done
