#!/bin/bash
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) 40 produccion: arranque y cierre de los lotes + contadores de energia"
etapa 40_produccion.sql
for M in 2026-07-01 2026-08-01; do echo "== contadores $M"; etapa 45_contadores.sql -v MES=$M; done
echo "== fin 40"
