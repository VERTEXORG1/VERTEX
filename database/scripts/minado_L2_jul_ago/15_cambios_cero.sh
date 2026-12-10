#!/bin/bash
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) 15 relevos de CERO en el historial de tomas"
etapa 15_cambios_cero.sql
echo "== fin 15"
