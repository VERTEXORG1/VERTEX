#!/bin/bash
# 20_lecturas.sh - lecturas de 5 min y sesiones de los CEROS en marcha de A + piezas del nodo L2-C10 (21 dias, una transaccion por dia). Si falla a mitad, se vuelve a correr desde 00_vaciar.
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) 20 lecturas y sesiones del lote A"
etapa 20_lecturas.sql
echo "== fin 20"
