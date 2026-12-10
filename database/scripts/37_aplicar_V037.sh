#!/bin/bash
# 37_aplicar_V037.sh  (F07 / S3 · piezas por NODO: LecturasPiezasNodo, captura de nodo.piezas, tramo/lote/mes con las piezas del nodo de la caja con sensor)
# Corre EN ESTE PC desde Git Bash (SQL Server local, autenticacion de Windows) sobre VERTEX_PRUEBA. NO toca VERTEX_DEMO ni el servidor.
# Pasos:
#   A) Aplica la migracion V037 (tabla LecturasPiezasNodo; ProduccionTramoCajas.equipo_id y cero_codigo admiten NULL).
#   B) Instala con CREATE OR ALTER, en orden: sp_vx_captura_lote_recibir, fn_vx_produccion_tramo_ceros, _cajas, _resumen, sp_vx_produccion_corte_mes, sp_vx_produccion_horas_confirmar (arranque y horas desde LecturasInversor5min).
#   C) Corre tests/V037_piezas_nodo_pruebas.sql (BEGIN TRAN ... ROLLBACK; sale con error si algo falla).
#   D) Imprime la caja con sensor por linea, las filas de LecturasPiezasNodo y MODO_DEMO_SIN_SELLO.
# Reversa: sqlcmd -d VERTEX_PRUEBA -i scripts/37_revertir_V037.sql  y reinstalar (copia anterior) las 5 versiones de V036.
# Uso:  bash database/scripts/37_aplicar_V037.sh   (temporales y log en $TEMP/vx_s37). Idempotente. Sin respaldo de datos: solo agrega una tabla y relaja dos columnas.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd); SRC="$AQUI/.."; D="${TEMP:-/tmp}/vx_s37"; WRK=$D/work; DB=VERTEX_PRUEBA
mkdir -p "$WRK"
LOG=$D/aplicar_V037_$(date -u +%Y%m%d_%H%M%S).log
exec > >(tee -a "$LOG") 2>&1
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
echo "== $(date -u +%FT%TZ) inicio V037 sobre $DB"

N=$(Q -d master -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.databases WHERE name = N'$DB'" | tr -d '[:space:]')
[ "$N" = "1" ] || { echo "ERROR: no existe $DB"; exit 1; }
N=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.columns WHERE object_id = OBJECT_ID(N'dbo.CajasInversores') AND name = N'es_sensor_piezas'" | tr -d '[:space:]')
[ "$N" = "1" ] || { echo "ERROR: falta V036 (CajasInversores.es_sensor_piezas) en $DB"; exit 1; }

PROCS="R__sp_vx_captura_lote_recibir R__fn_vx_produccion_tramo_ceros R__fn_vx_produccion_tramo_cajas R__fn_vx_produccion_tramo_resumen R__sp_vx_produccion_corte_mes R__sp_vx_produccion_horas_confirmar"
FILES="V037__piezas_por_nodo $PROCS V037_piezas_nodo_pruebas"
for f in $FILES; do
  case "$f" in V037__*) F="$SRC/migrations/$f.sql";; V037_*) F="$SRC/tests/$f.sql";; *) F="$SRC/procedures/$f.sql";; esac
  [ -f "$F" ] || { echo "ERROR: falta $F"; exit 1; }
  if head -c2 "$F" | grep -q $'\xff\xfe'; then iconv -f UTF-16 -t UTF-8 "$F" > "$WRK/$f.sql"; else cp "$F" "$WRK/$f.sql"; fi
  sed -i '1s/^\xEF\xBB\xBF//; s/\r$//' "$WRK/$f.sql"
done

echo "-- A) migracion V037"
Q -d $DB -i "$WRK/V037__piezas_por_nodo.sql"
echo "-- B) procedimientos (en orden)"
for f in $PROCS; do
  Q -d $DB -i "$WRK/$f.sql" > /dev/null || { echo "ERROR instalando $f"; exit 1; }; echo "   ok $f"
done
echo "-- C) pruebas (BEGIN TRAN ... ROLLBACK)"
Q -d $DB -i "$WRK/V037_piezas_nodo_pruebas.sql" | tee "$WRK/pruebas.out" | grep -E "^(OK|FALLO)|V037 pruebas|^Msg " || true
grep -q "^FALLO" "$WRK/pruebas.out" && { echo "ERROR: hay pruebas que fallan (ver $WRK/pruebas.out)"; exit 1; }

echo "-- D) caja con sensor por linea, piezas de nodo guardadas y modo demo"
Q -d $DB -Q "SET NOCOUNT ON; SELECT ln.codigo AS linea, c.codigo AS caja_sensor FROM dbo.CajasInversores c JOIN dbo.Lineas ln ON ln.linea_id = c.linea_id WHERE c.es_sensor_piezas = 1 ORDER BY ln.codigo; SELECT COUNT(*) AS filas_piezas_nodo FROM dbo.LecturasPiezasNodo; SELECT clave, valor FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO';"
echo "== $(date -u +%FT%TZ) fin V037"
