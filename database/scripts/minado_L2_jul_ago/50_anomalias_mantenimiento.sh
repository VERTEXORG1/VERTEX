#!/bin/bash
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) 50 mantenimiento de los relevos de CERO"
etapa 50_anomalias_mantenimiento.sql
echo "== fin 50"
