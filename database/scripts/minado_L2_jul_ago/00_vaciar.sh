#!/bin/bash
# 00_vaciar.sh - vacia julio y agosto COMPLETOS (todas las lineas) en UNA transaccion; a mitad de camino no queda nada a medias.
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) 00 vaciar jul-ago en $DB"
etapa 00_vaciar.sql
echo "== fin 00"
