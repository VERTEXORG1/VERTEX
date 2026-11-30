#!/usr/bin/env bash
# VERTEX · Copia semanal del respaldo más reciente de cada base a Google Drive (remoto de rclone "vertex-drive").
# El remoto lo autoriza el usuario en su propia cuenta (ver docs/fases/F04_implementacion/respaldo_nocturno.md).
# Ejecutar como root. Sale con código distinto de 0 si algo falla.
set -uo pipefail

BASES=("VERTEX_DEMO" "VERTEX_REAL")
DIR_RESPALDO="/var/opt/mssql/backup"
REMOTO="vertex-drive"
CARPETA="VERTEX-respaldos"
DIAS_EN_DRIVE=35      # en Drive se borran las copias de más de 35 días (quedan ~5 semanas)
LOG="/var/log/vertex-respaldo.log"

log() { echo "$(date '+%F %T') [drive] $*" >> "$LOG"; }
fallo() { log "ERROR: $*"; echo "ERROR: $*" >&2; exit 1; }

command -v rclone >/dev/null || fallo "rclone no está instalado"
rclone listremotes | grep -qx "${REMOTO}:" || fallo "no existe el remoto ${REMOTO}: (autorizarlo con rclone config)"

exec 9>/var/lock/vertex-drive.lock
flock -n 9 || fallo "ya hay otra copia en marcha"

log "=== Inicio de la copia semanal ==="
errores=0
for base in "${BASES[@]}"; do
  ultimo=$(ls -1 "$DIR_RESPALDO/${base}-nocturno-"*.bak 2>/dev/null | sort | tail -n 1)
  if [ -z "$ultimo" ]; then log "[$base] no hay respaldo nocturno que subir"; errores=$((errores+1)); continue; fi
  log "[$base] subiendo $(basename "$ultimo")"
  if rclone copy "$ultimo" "${REMOTO}:${CARPETA}/${base}" --checksum >> "$LOG" 2>&1; then
    log "[$base] OK"
  else
    log "[$base] FALLÓ la subida"; errores=$((errores+1))
  fi
done

# Limpieza en Drive (solo dentro de la carpeta de VERTEX)
rclone delete "${REMOTO}:${CARPETA}" --min-age "${DIAS_EN_DRIVE}d" >> "$LOG" 2>&1 || { log "aviso: no se pudo limpiar lo antiguo en Drive"; errores=$((errores+1)); }

if [ "$errores" -ne 0 ]; then fallo "$errores problema(s); revisar $LOG"; fi
log "=== Fin correcto ==="
exit 0
