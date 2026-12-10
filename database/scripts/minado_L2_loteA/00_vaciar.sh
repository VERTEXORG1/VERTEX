#!/bin/bash
# 00_vaciar.sh - vacia julio y agosto COMPLETOS (todo lo minado; catalogo, ubicaciones de siembra, usuarios y frontend quedan) en UNA transaccion. Antes comprueba MODO_DEMO_SIN_SELLO = 1.
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) 00 vaciar jul-ago en $DB"
etapa 00_vaciar.sql
echo "== fin 00"
