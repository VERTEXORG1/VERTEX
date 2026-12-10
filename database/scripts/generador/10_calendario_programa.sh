#!/bin/bash
# 10_calendario_programa.sh - E1/E2: calendario, capacidades, programas de julio y agosto y edicion. Correr SOLO este paso primero y revisar la salida.
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) calendario y programas"
sql_ok 10_calendario_programa.sql || { echo "FALLO en 10_calendario_programa"; exit 1; }
