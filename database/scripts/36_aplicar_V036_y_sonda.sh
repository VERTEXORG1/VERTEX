#!/bin/bash
# 36_aplicar_V036_y_sonda.sh  (F07 / S3 · sensor de piezas al final de la linea, CEROS por sonda, arranque con CERO en marcha, sin sellos al minar)
# Corre EN ESTE PC desde Git Bash (SQL Server local, autenticacion de Windows) sobre VERTEX_PRUEBA. NO toca VERTEX_DEMO ni el servidor.
# Pasos:
#   A) Aplica la migracion V036 (CajasInversores.es_sensor_piezas, indice unico filtrado por linea, marca la ultima caja de cada linea).
#   B) Instala con CREATE OR ALTER, en orden: fn_vx_energia_linea, fn_vx_lote_equipo_mes, fn_vx_produccion_tramo_ceros, fn_vx_produccion_tramo_cajas,
#      fn_vx_produccion_tramo_resumen, sp_vx_produccion_corte_mes, sp_vx_produccion_horas_confirmar, sp_vx_cierre_mes_archivar, sp_vx_produccion_lote_cerrar.
#   C) Corre tests/V036_piezas_arranque_pruebas.sql (BEGIN TRAN ... ROLLBACK; sale con error si algo falla).
#   D) Imprime la caja marcada por linea y el valor de MODO_DEMO_SIN_SELLO.
# Reversa: sqlcmd -d VERTEX_PRUEBA -i scripts/36_revertir_V036.sql  y reinstalar (git) las versiones anteriores de los 5 procedimientos que leen la columna.
# Uso:  bash database/scripts/36_aplicar_V036_y_sonda.sh   (temporales y log en $TEMP/vx_s36). Idempotente. Sin respaldo de datos: solo cambia una columna nueva.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd); SRC="$AQUI/.."; D="${TEMP:-/tmp}/vx_s36"; WRK=$D/work; DB=VERTEX_PRUEBA
mkdir -p "$WRK"
LOG=$D/aplicar_V036_$(date -u +%Y%m%d_%H%M%S).log
exec > >(tee -a "$LOG") 2>&1
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
echo "== $(date -u +%FT%TZ) inicio V036 sobre $DB"

N=$(Q -d master -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.databases WHERE name = N'$DB'" | tr -d '[:space:]')
[ "$N" = "1" ] || { echo "ERROR: no existe $DB"; exit 1; }
N=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.objects WHERE name IN (N'ProduccionLoteMes', N'ProduccionLoteEquipo', N'fn_vx_modo_demo', N'sp_vx_produccion_corte_mes')" | tr -d '[:space:]')
[ "$N" = "4" ] || { echo "ERROR: faltan V026/V031/V033/V034 en $DB"; exit 1; }

# Copias de trabajo: UTF-8 sin BOM ni CR (los .sql pueden venir en UTF-16 de Windows)
PROCS="R__fn_vx_energia_linea R__fn_vx_lote_equipo_mes R__fn_vx_produccion_tramo_ceros R__fn_vx_produccion_tramo_cajas R__fn_vx_produccion_tramo_resumen R__sp_vx_produccion_corte_mes R__sp_vx_produccion_horas_confirmar R__sp_vx_cierre_mes_archivar R__sp_vx_produccion_lote_cerrar"
FILES="V036__sensor_piezas_fin_de_linea $PROCS V036_piezas_arranque_pruebas"
for f in $FILES; do
  case "$f" in V036__*) F="$SRC/migrations/$f.sql";; V036_*) F="$SRC/tests/$f.sql";; *) F="$SRC/procedures/$f.sql";; esac
  [ -f "$F" ] || { echo "ERROR: falta $F"; exit 1; }
  if head -c2 "$F" | grep -q $'\xff\xfe'; then iconv -f UTF-16 -t UTF-8 "$F" > "$WRK/$f.sql"; else cp "$F" "$WRK/$f.sql"; fi
  sed -i '1s/^\xEF\xBB\xBF//; s/\r$//' "$WRK/$f.sql"
done

echo "-- A) migracion V036"
Q -d $DB -i "$WRK/V036__sensor_piezas_fin_de_linea.sql"
echo "-- B) procedimientos (en orden)"
for f in $PROCS; do
  Q -d $DB -i "$WRK/$f.sql" > /dev/null || { echo "ERROR instalando $f"; exit 1; }; echo "   ok $f"
done
echo "-- C) pruebas (BEGIN TRAN ... ROLLBACK)"
Q -d $DB -i "$WRK/V036_piezas_arranque_pruebas.sql" | tee "$WRK/pruebas.out" | grep -E "^(OK|FALLO)|V036 pruebas|^Msg " || true
grep -q "^FALLO" "$WRK/pruebas.out" && { echo "ERROR: hay pruebas que fallan (ver $WRK/pruebas.out)"; exit 1; }

echo "-- D) caja con sensor de piezas por linea y modo demo"
Q -d $DB -Q "SET NOCOUNT ON; SELECT ln.codigo AS linea, c.codigo AS caja_sensor, c.posicion FROM dbo.CajasInversores c JOIN dbo.Lineas ln ON ln.linea_id = c.linea_id WHERE c.es_sensor_piezas = 1 ORDER BY ln.codigo; SELECT clave, valor FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO';"
echo "== $(date -u +%FT%TZ) fin V036"
