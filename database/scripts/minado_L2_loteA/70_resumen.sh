#!/bin/bash
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) 70 resumen"
etapa 70_resumen.sql
