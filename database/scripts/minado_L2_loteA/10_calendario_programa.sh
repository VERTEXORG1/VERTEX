#!/bin/bash
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) 10 calendario y programa (lote A)"
etapa 10_calendario_programa.sql
echo "== fin 10"
