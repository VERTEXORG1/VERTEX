#!/bin/bash
# lib.sh - entorno comun del minado L2 jul-ago (se hace «source» desde cada etapa). NO escribe nada en la base.
# Local (Windows, Git Bash, sqlcmd con autenticacion de Windows). Trabaja en una carpeta temporal con rutas RELATIVAS en -i.
set -euo pipefail
GEN_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
DB=${DB:-VERTEX_PRUEBA}
[ "$DB" = "VERTEX_PRUEBA" ] || { echo "ERROR: solo VERTEX_PRUEBA (DB=$DB). Nunca VERTEX_DEMO."; exit 1; }
BASE="${TEMP:-/tmp}"; command -v cygpath >/dev/null 2>&1 && BASE="$(cygpath -m "$BASE")"
W="$BASE/vx_L2"; mkdir -p "$W"
cp "$GEN_DIR"/*.sql "$W"/ 2>/dev/null
cd "$W"
if [ -x /opt/mssql-tools18/bin/sqlcmd ]; then
  P=$(cat /root/.vertex-sql-sa)
  Q(){ /opt/mssql-tools18/bin/sqlcmd -C -S 127.0.0.1 -U sa -P "$P" -b -f 65001 -I -W "$@" < /dev/null; }
else
  Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
fi
ACT=$(Q -d "$DB" -h -1 -Q "SET NOCOUNT ON; SELECT DB_NAME()" | tr -d '[:space:]')
[ "$ACT" = "VERTEX_PRUEBA" ] || { echo "ERROR: la conexion apunta a '$ACT', no a VERTEX_PRUEBA"; exit 1; }
# Expansor de sorteos H(a, b, c) = SHA2-256 de 'semilla|a|b|c' (igual al del generador y los bloques 3 y agosto)
cat > h.pl <<'PL'
while (<>) { s/(?<![A-Za-z0-9_.])H\(([^()]*)\)/hx($1)/ge; print; }
sub hx { my $a = shift; $a =~ s/\s*,\s*/,'|',/g; return "(CAST(HASHBYTES('SHA2_256',CONCAT(\@seed,'|',$a)) AS INT)&0x7FFFFFFF)"; }
PL
# armar origen.sql destino.sql : sustituye «--#INCLUDE archivo» por su contenido y expande H()
armar(){ perl -pe 'if (/^--#INCLUDE\s+(\S+)/) { open(F, "<", $1) or die "falta $1"; local $/; $_ = <F>; close F }' "$1" | perl h.pl > "$2"; }
# etapa archivo.sql [-v VAR=valor ...] : arma y corre; muestra solo las lineas «#...» y los errores; devuelve el codigo de sqlcmd (-b: cualquier error SQL lo da distinto de 0)
etapa(){
  local f=$1; shift; local rc=0
  armar "$f" "x_$f"
  Q -d "$DB" -h -1 -s"|" "$@" -i "x_$f" > "x_$f.out" 2>&1 || rc=$?
  { grep -E '^#|Msg |Level ' "x_$f.out" || true; } | cut -c1-300
  if [ "$rc" != "0" ]; then echo "FALLO en $f (codigo $rc). Salida completa: $W/x_$f.out"; return "$rc"; fi
}
