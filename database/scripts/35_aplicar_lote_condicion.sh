#!/bin/bash
# 35_aplicar_lote_condicion.sh  (F07 / S3 · lote entre meses = condicion normal, no error)
# Corre EN ESTE PC desde Git Bash (SQL Server local, autenticacion de Windows) sobre VERTEX_PRUEBA. NUNCA toca VERTEX_DEMO ni el servidor.
# Pasos:
#   A) Instala con CREATE OR ALTER, en orden: fn_vx_lote_condicion (primero: la usan los demas), sp_vx_minado_revisar (usa la condicion en
#      LOTE_VENCIDO_SIN_CERRAR y TRAMO_SIN_CIERRE), sp_vx_produccion_lotes_listar y sp_vx_produccion_lote_detalle (columnas condicion, estado_codigo y estado_mostrado).
#      Tambien instala sp_vx_programa_modificar y sp_vx_calendario_lineas_guardar (sus archivos R__ van por delante de la base: el primero escribe
#      ProduccionLoteFechas al desprogramar).
#   B) Corre tests/lote_condicion_pruebas.sql (BEGIN TRAN ... ROLLBACK; sale con error si algo falla).
# Reversa: reinstalar las versiones anteriores de esos 6 archivos desde git (la funcion nueva se puede dejar: nadie mas la usa) o
#          DROP FUNCTION dbo.fn_vx_lote_condicion tras reinstalar sp_vx_minado_revisar, listar y detalle anteriores.
# Uso:  bash database/scripts/35_aplicar_lote_condicion.sh   (temporales y log en $TEMP/vx_s35). Idempotente. Sin respaldo: solo procedimientos, sin cambio de datos.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd); SRC="$AQUI/.."; D="${TEMP:-/tmp}/vx_s35"; WRK=$D/work; DB=VERTEX_PRUEBA
[ "$DB" = "VERTEX_PRUEBA" ] || { echo "ERROR: solo VERTEX_PRUEBA"; exit 1; }
mkdir -p "$WRK"
LOG=$D/aplicar_lote_condicion_$(date -u +%Y%m%d_%H%M%S).log
exec > >(tee -a "$LOG") 2>&1
# -i con ruta relativa (sqlcmd de Windows no acepta rutas /tmp ni C:/ en -i desde Git Bash): se entra a $WRK antes
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
echo "== $(date -u +%FT%TZ) inicio lote_condicion sobre $DB"

N=$(Q -d master -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.databases WHERE name = N'$DB'" | tr -d '[:space:]')
[ "$N" = "1" ] || { echo "ERROR: no existe $DB"; exit 1; }
ACT=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT DB_NAME()" | tr -d '[:space:]')
[ "$ACT" = "VERTEX_PRUEBA" ] || { echo "ERROR: la conexion apunta a '$ACT', no a VERTEX_PRUEBA"; exit 1; }
N=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.objects WHERE name IN (N'ProduccionLotes', N'ProduccionTramos', N'ProduccionLoteFechas', N'MinadoFila', N'MinadoError', N'sp_vx_produccion_corte_mes')" | tr -d '[:space:]')
[ "$N" = "6" ] || { echo "ERROR: faltan tablas/V033/V034 en $DB (hay $N de 6)"; exit 1; }

# Copias de trabajo: UTF-8 sin BOM ni CR (los .sql pueden venir en UTF-16 de Windows)
FILES="R__fn_vx_lote_condicion R__sp_vx_minado_revisar R__sp_vx_produccion_lotes_listar R__sp_vx_produccion_lote_detalle R__sp_vx_programa_modificar R__sp_vx_calendario_lineas_guardar lote_condicion_pruebas"
for f in $FILES; do
  case "$f" in lote_condicion_pruebas) F="$SRC/tests/$f.sql";; *) F="$SRC/procedures/$f.sql";; esac
  [ -f "$F" ] || { echo "ERROR: falta $F"; exit 1; }
  if head -c2 "$F" | grep -q $'\xff\xfe'; then iconv -f UTF-16 -t UTF-8 "$F" > "$WRK/$f.sql"; else cp "$F" "$WRK/$f.sql"; fi
  sed -i '1s/^\xEF\xBB\xBF//; s/\r$//' "$WRK/$f.sql"
done

echo "-- A) procedimientos (en orden)"
for f in R__fn_vx_lote_condicion R__sp_vx_minado_revisar R__sp_vx_produccion_lotes_listar R__sp_vx_produccion_lote_detalle R__sp_vx_programa_modificar R__sp_vx_calendario_lineas_guardar; do
  (cd "$WRK" && Q -d $DB -i "$f.sql") > /dev/null || { echo "ERROR instalando $f"; exit 1; }; echo "   ok $f"
done
echo "-- B) pruebas (BEGIN TRAN ... ROLLBACK)"
(cd "$WRK" && Q -d $DB -i "lote_condicion_pruebas.sql") > "$WRK/pruebas.out" || true
grep -E "^(OK|FALLO)|lote_condicion pruebas|^Msg " "$WRK/pruebas.out" || true
grep -q "^lote_condicion pruebas" "$WRK/pruebas.out" || { echo "ERROR: la prueba no termino (ver $WRK/pruebas.out)"; exit 1; }
grep -qE "^FALLO|^Msg " "$WRK/pruebas.out" && { echo "ERROR: hay pruebas que fallan (ver $WRK/pruebas.out)"; exit 1; }
echo "== $(date -u +%FT%TZ) fin lote_condicion"
