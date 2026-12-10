#!/bin/bash
# 34_aplicar_V034.sh  (F07 / S3 · corte de produccion por mes, dec. 113-116)
# Corre EN ESTE PC desde Git Bash (SQL Server local, autenticacion de Windows) sobre VERTEX_PRUEBA. NO toca VERTEX_DEMO ni el servidor.
# Pasos:
#   A) Aplica la migracion V034 (columnas de ProduccionLoteMes, vista vw_EnergiaProductoLinea por mes del corte, 2 disparadores con modo demo).
#   B) Instala con CREATE OR ALTER, en orden: fn_vx_lote_equipo_mes (corte 05:00 UTC), sp_vx_produccion_corte_mes (nuevo),
#      sp_vx_cierre_mes_archivar, sp_vx_produccion_lote_cerrar, sp_vx_compilacion_mensual.
#   C) Corre tests/V034_corte_mes_pruebas.sql (BEGIN TRAN ... ROLLBACK; sale con error si algo falla).
#   D) Corre el corte de JULIO real (sp_vx_produccion_corte_mes, sin @instante: tramo abierto hasta el corte del mes) y de AGOSTO con @instante = 2026-09-01 05:00 UTC
#      solo si hay lotes de agosto, e imprime el resumen por linea x lote (desde, hasta, m2, kWh, equipos, costo) y el total por linea.
# Reversa: sqlcmd -d VERTEX_PRUEBA -i scripts/34_revertir_V034.sql  y reinstalar (git) las versiones anteriores de los 4 procedimientos.
# Uso:  bash database/scripts/34_aplicar_V034.sh   (temporales y log en $TEMP/vx_s34). Idempotente. Respaldo: no se hace (tabla con 0 filas).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd); SRC="$AQUI/.."; D="${TEMP:-/tmp}/vx_s34"; WRK=$D/work; DB=VERTEX_PRUEBA
mkdir -p "$WRK"
LOG=$D/aplicar_V034_$(date -u +%Y%m%d_%H%M%S).log
exec > >(tee -a "$LOG") 2>&1
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
echo "== $(date -u +%FT%TZ) inicio V034 sobre $DB"

N=$(Q -d master -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.databases WHERE name = N'$DB'" | tr -d '[:space:]')
[ "$N" = "1" ] || { echo "ERROR: no existe $DB"; exit 1; }
N=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.objects WHERE name IN (N'ProduccionLoteMes', N'ProduccionLoteEquipo', N'fn_vx_modo_demo')" | tr -d '[:space:]')
[ "$N" = "3" ] || { echo "ERROR: faltan V026/V031/V033 en $DB"; exit 1; }

# Copias de trabajo: UTF-8 sin BOM ni CR (los .sql pueden venir en UTF-16 de Windows)
FILES="V034__corte_produccion_por_mes R__fn_vx_lote_equipo_mes R__sp_vx_produccion_corte_mes R__sp_vx_cierre_mes_archivar R__sp_vx_produccion_lote_cerrar R__sp_vx_compilacion_mensual V034_corte_mes_pruebas"
for f in $FILES; do
  case "$f" in V034__*) F="$SRC/migrations/$f.sql";; V034_*) F="$SRC/tests/$f.sql";; *) F="$SRC/procedures/$f.sql";; esac
  [ -f "$F" ] || { echo "ERROR: falta $F"; exit 1; }
  if head -c2 "$F" | grep -q $'\xff\xfe'; then iconv -f UTF-16 -t UTF-8 "$F" > "$WRK/$f.sql"; else cp "$F" "$WRK/$f.sql"; fi
  sed -i '1s/^\xEF\xBB\xBF//; s/\r$//' "$WRK/$f.sql"
done

echo "-- A) migracion V034"
Q -d $DB -i "$WRK/V034__corte_produccion_por_mes.sql"
echo "-- B) procedimientos (en orden)"
for f in R__fn_vx_lote_equipo_mes R__sp_vx_produccion_corte_mes R__sp_vx_cierre_mes_archivar R__sp_vx_produccion_lote_cerrar R__sp_vx_compilacion_mensual; do
  Q -d $DB -i "$WRK/$f.sql" > /dev/null || { echo "ERROR instalando $f"; exit 1; }; echo "   ok $f"
done
echo "-- C) pruebas (BEGIN TRAN ... ROLLBACK)"
Q -d $DB -i "$WRK/V034_corte_mes_pruebas.sql" | tee "$WRK/pruebas.out" | grep -E "^(OK|FALLO)|V034 pruebas|^Msg " || true
grep -q "^FALLO" "$WRK/pruebas.out" && { echo "ERROR: hay pruebas que fallan (ver $WRK/pruebas.out)"; exit 1; }

cat > "$WRK/corte.sql" <<'SQL'
SET NOCOUNT ON;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = NULL, @devolver = 0;
IF EXISTS (SELECT 1 FROM dbo.ProduccionTramos WHERE inicio_real >= '2026-08-01T05:00:00')
    EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-08-01', @instante = '2026-09-01T05:00:00', @devolver = 0;
SELECT ln.codigo AS linea, l.codigo AS lote, lm.mes, lm.estado_lote AS estado, lm.desde, lm.hasta, lm.horas, lm.m2, lm.kwh, lm.equipos, lm.costo_energia AS costo
FROM dbo.ProduccionLoteMes lm
JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id
LEFT JOIN dbo.Lineas ln ON ln.linea_id = l.linea_id
ORDER BY lm.mes, ln.codigo, lm.desde;
SELECT ln.codigo AS linea, lm.mes, COUNT(*) AS lotes, CAST(SUM(lm.horas) AS DECIMAL(12,2)) AS horas, CAST(SUM(lm.m2) AS DECIMAL(14,2)) AS m2,
       CAST(SUM(lm.kwh) AS DECIMAL(14,3)) AS kwh, CAST(SUM(lm.costo_energia) AS DECIMAL(16,2)) AS costo
FROM dbo.ProduccionLoteMes lm
JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id
LEFT JOIN dbo.Lineas ln ON ln.linea_id = l.linea_id
GROUP BY ln.codigo, lm.mes ORDER BY lm.mes, ln.codigo;
SQL
echo "-- D) corte real de julio (y agosto si hay) y resumen por linea x lote"
Q -d $DB -i "$WRK/corte.sql"
echo "== $(date -u +%FT%TZ) fin V034"
