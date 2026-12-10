#!/bin/bash
# lib.sh - entorno comun del generador jul-ago (se hace «source» desde cada paso). NO escribe nada en la base.
# Local (Windows, Git Bash, sqlcmd con autenticacion de Windows) o servidor (/opt/mssql-tools18). Trabaja en una carpeta temporal y con
# rutas RELATIVAS en -i (sqlcmd local no acepta rutas absolutas ni valores con «:» en -v).
set -u
GEN_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
DB=${DB:-VERTEX_PRUEBA}
BASE="${TEMP:-/tmp}"; command -v cygpath >/dev/null 2>&1 && BASE="$(cygpath -m "$BASE")"
W="$BASE/vx_gen"; mkdir -p "$W"
cp "$GEN_DIR"/*.sql "$W"/ 2>/dev/null
cd "$W"
if [ -x /opt/mssql-tools18/bin/sqlcmd ]; then
  P=$(cat /root/.vertex-sql-sa)
  Q(){ /opt/mssql-tools18/bin/sqlcmd -C -S 127.0.0.1 -U sa -P "$P" -b -f 65001 -I -W "$@" < /dev/null; }
else
  Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
fi
# Expansor de sorteos H(a, b, c) = SHA2-256 de 'semilla|a|b|c' (igual al de los bloques 3 y agosto)
cat > h.pl <<'PL'
while (<>) { s/(?<![A-Za-z0-9_.])H\(([^()]*)\)/hx($1)/ge; print; }
sub hx { my $a = shift; $a =~ s/\s*,\s*/,'|',/g; return "(CAST(HASHBYTES('SHA2_256',CONCAT(\@seed,'|',$a)) AS INT)&0x7FFFFFFF)"; }
PL
# armar origen.src.sql destino.sql : sustituye las lineas «--#INCLUDE archivo» por su contenido y expande H()
armar(){ perl -pe 'if (/^--#INCLUDE\s+(\S+)/) { open(F, "<", $1) or die "falta $1"; local $/; $_ = <F>; close F }' "$1" | perl h.pl > "$2"; }
# corre_sql archivo [-v VAR=valor ...] : corre y devuelve el codigo de salida de sqlcmd; muestra solo lineas utiles
sql_ok(){ local f=$1; shift; Q -d $DB -h -1 -s"|" "$@" -i "$f" > "$f.out" 2>&1; local rc=$?; grep -v -E '^\s*$' "$f.out" | cut -c1-260; return $rc; }
