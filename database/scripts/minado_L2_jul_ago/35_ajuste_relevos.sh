#!/bin/bash
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) 35 ajuste de relevos: 021 y 039 no pertenecen al lote C antes de su relevo (limpia lo ya minado, sin repetir 10-30)"
etapa 35_ajuste_relevos.sql
echo "== fin 35"
