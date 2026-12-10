#!/bin/bash
# 60: revision del minado de julio y agosto. Los errores se dejan en la tabla del minado y se listan; NO detienen la corrida.
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) 60 revision"
for M in 2026-07 2026-08; do etapa 60_revision.sql -v MES=$M; done
etapa 60_corte.sql
echo "== fin 60 (errores del minado: tabla MinadoError; la verificacion la corre otro agente)"
