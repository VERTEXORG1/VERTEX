#!/bin/bash
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) 40 produccion: INICIAR 19:00 UTC y cierre del lote A (21/07 13:00 UTC)"
etapa 40_produccion.sql
echo "== fin 40"
