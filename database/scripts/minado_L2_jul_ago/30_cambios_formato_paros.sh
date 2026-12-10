#!/bin/bash
# 30: derivados + paros del plan (cambio de formato y hueco con equipos encendidos) + resolucion de la Bandeja (generador) + motivos de frecuencia
source "$(dirname "$0")/lib.sh"
echo "== $(date -u +%FT%TZ) 30 cambios de formato y paros"
etapa 30_cambios_formato_paros.sql
for M in 2026-07-01 2026-08-01; do echo "== resolver $M"; etapa resolver_mes.sql -v MES=$M; done
etapa motivos.sql
echo "== fin 30"
