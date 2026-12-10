#!/bin/bash
# 60: corte de julio, registro y revision del minado. Los errores se dejan en MinadoError y se listan; NO detienen la corrida.
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) 60 revision"
etapa 60_revision.sql
echo "== fin 60"
