#!/usr/bin/env bash
# Configura en el servidor el correo de las copias del cierre de mes. Ejecutar como root:
#   bash configurar_correo.sh
# La clave no se muestra ni se pasa como argumento a ningún proceso (printf y read son internos de bash).
set -euo pipefail
set +x
umask 077

ENV_FILE=/opt/vertex/apps/backend/.env

[ "$(id -u)" -eq 0 ] || { echo 'Ejecuta este guion como root.' >&2; exit 1; }
[ -f "$ENV_FILE" ] || { echo "No existe $ENV_FILE." >&2; exit 1; }

read -r -p 'Cuenta que envía (CORREO_USUARIO): ' usuario
read -r -p 'Destino del correo 1 (CORREO_1): ' correo1
read -r -p 'Destino del correo 2 (CORREO_2): ' correo2
read -r -s -p 'Contraseña de aplicación (no se muestra): ' clave
echo
clave=${clave//[[:space:]]/}

for valor in "$usuario" "$correo1" "$correo2" "$clave"; do
  [ -n "$valor" ] || { echo 'Ningún dato puede quedar vacío. No se cambió nada.' >&2; exit 1; }
  case $valor in
    *[[:space:]]* | *'#'* | *'"'* | *"'"*) echo 'Los datos no pueden llevar espacios, comillas ni #. No se cambió nada.' >&2; exit 1 ;;
  esac
done

# Temporal en la misma carpeta para que el reemplazo sea atómico
tmp=$(mktemp "${ENV_FILE}.XXXXXX")
trap 'rm -f "$tmp"' EXIT
chown --reference="$ENV_FILE" "$tmp"
chmod --reference="$ENV_FILE" "$tmp"

{
  while IFS= read -r linea || [ -n "$linea" ]; do
    case $linea in
      CORREO_USUARIO=* | CORREO_CLAVE=* | CORREO_1=* | CORREO_2=*) ;;
      *) printf '%s\n' "$linea" ;;
    esac
  done < "$ENV_FILE"
  printf 'CORREO_USUARIO=%s\n' "$usuario"
  printf 'CORREO_CLAVE=%s\n' "$clave"
  printf 'CORREO_1=%s\n' "$correo1"
  printf 'CORREO_2=%s\n' "$correo2"
} > "$tmp"

mv -f "$tmp" "$ENV_FILE"
unset clave
systemctl restart vertex
echo 'Correo configurado y servicio vertex reiniciado.'
