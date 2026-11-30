#!/usr/bin/env bash
# VERTEX · Respaldo nocturno de VERTEX_DEMO y VERTEX_REAL (SQL Server 2025 Express, sin SQL Agent: se programa con cron).
# Guarda los últimos 7 respaldos por base. Sin COMPRESSION: Express no la incluye (Microsoft, 2025).
# Ejecutar como root. Sale con código distinto de 0 si algo falla. NO muestra la contraseña.
set -uo pipefail

BASES=("VERTEX_DEMO" "VERTEX_REAL")
DIR_RESPALDO="/var/opt/mssql/backup"
GUARDAR=7
LOG="/var/log/vertex-respaldo.log"
FICHERO_CLAVE="/root/.vertex-sql-sa"
SQLCMD="/opt/mssql-tools18/bin/sqlcmd"
MIN_LIBRE_MB=3000
ESTAMPA="$(date +%Y%m%d-%H%M)"

log() { echo "$(date '+%F %T') $*" >> "$LOG"; }
fallo() { log "ERROR: $*"; echo "ERROR: $*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || fallo "ejecutar como root"
[ -r "$FICHERO_CLAVE" ] || fallo "no se puede leer el archivo de clave"
[ -x "$SQLCMD" ] || fallo "no existe sqlcmd"
mkdir -p "$DIR_RESPALDO" || fallo "no se pudo crear $DIR_RESPALDO"

# Evita dos ejecuciones a la vez
exec 9>/var/lock/vertex-respaldo.lock
flock -n 9 || fallo "ya hay otro respaldo en marcha"

# La clave va por variable de entorno (no aparece en la lista de procesos ni en el log)
export SQLCMDPASSWORD="$(cat "$FICHERO_CLAVE")"
sql() { "$SQLCMD" -C -S 127.0.0.1 -U sa -b -h -1 -W -Q "$1"; }

libre_mb=$(df -Pm "$DIR_RESPALDO" | awk 'NR==2{print $4}')
[ "${libre_mb:-0}" -ge "$MIN_LIBRE_MB" ] || fallo "poco espacio libre (${libre_mb} MB; mínimo ${MIN_LIBRE_MB} MB)"

log "=== Inicio del respaldo $ESTAMPA ==="
errores=0
for base in "${BASES[@]}"; do
  archivo="$DIR_RESPALDO/${base}-nocturno-${ESTAMPA}.bak"
  log "[$base] respaldando en $(basename "$archivo")"
  if ! sql "BACKUP DATABASE [$base] TO DISK = N'$archivo' WITH CHECKSUM, STATS = 25, NAME = N'$base nocturno $ESTAMPA'" >> "$LOG" 2>&1; then
    log "[$base] FALLÓ el respaldo"; rm -f "$archivo"; errores=$((errores+1)); continue
  fi
  if ! sql "RESTORE VERIFYONLY FROM DISK = N'$archivo' WITH CHECKSUM" >> "$LOG" 2>&1; then
    log "[$base] FALLÓ la verificación; se borra el archivo defectuoso"; rm -f "$archivo"; errores=$((errores+1)); continue
  fi
  log "[$base] OK $(du -m "$archivo" | cut -f1) MB, verificado"

  # Conservar solo los últimos $GUARDAR de esta base (solo archivos "nocturno"; los respaldos manuales no se tocan)
  mapfile -t viejos < <(ls -1 "$DIR_RESPALDO/${base}-nocturno-"*.bak 2>/dev/null | sort -r | tail -n +$((GUARDAR+1)))
  for v in "${viejos[@]}"; do
    [ -n "$v" ] && rm -f -- "$v" && log "[$base] borrado el más antiguo: $(basename "$v")"
  done
done

unset SQLCMDPASSWORD
if [ "$errores" -ne 0 ]; then fallo "$errores base(s) con error; revisar $LOG"; fi
log "=== Fin correcto ==="
exit 0
