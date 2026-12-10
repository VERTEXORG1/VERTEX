#!/bin/bash
# corre_mes.sh - orquestador del generador unico de julio+agosto 2026 (VERTEX_PRUEBA). VACIA julio y agosto en pareja y los rehace (sin respaldo ni reversa).
# Uso (desde cualquier carpeta; exige CONFIRMO=SI para escribir):
#   bash corre_mes.sh cuenta                         solo cuenta lo que se vaciaria (00_vaciar con SOLO_CUENTA=1, deshace todo)
#   CONFIRMO=SI bash corre_mes.sh prueba [AAAA-MM-DD]  vacia, carga calendario+programas (10) y genera UN dia de lecturas (20) con sus conteos (por defecto 2026-07-02)
#   CONFIRMO=SI bash corre_mes.sh completa            vacia y corre todo: 10 -> por mes (20, 30, 40) -> 50 (mantenimiento) -> 60 (cierre, revision y corte)
# Orden por mes: lecturas -> derivados/Bandeja -> lotes (cierra primero los arrastrados) -> contadores. Julio completo y luego agosto con la base de julio dentro (empalme real).
# Reanudar: cada paso es idempotente; se puede relanzar un paso suelto: bash 20_lecturas.sh 2026-08-01 2026-09-01.   Duracion estimada: 1-1,5 h (lecturas = casi todo).
source "$(dirname "$0")/lib.sh"
MODO=${1:-}; DIA=${2:-2026-07-02}
S="$GEN_DIR"
run(){ echo "######## $(date -u +%FT%TZ) $*"; "$@" || { echo "ABORTA en: $*"; exit 1; }; }
conteos(){ cat > cuenta_gen.sql <<'SQL'
SET NOCOUNT ON;
SELECT 'lotes=' + CAST((SELECT COUNT(*) FROM dbo.ProduccionLotes) AS VARCHAR(6)) + ' lecturas_inv=' + CAST((SELECT COUNT_BIG(*) FROM dbo.LecturasInversor5min WHERE instante > '2026-07-01T05:00:00') AS VARCHAR(12))
     + ' nodo=' + CAST((SELECT COUNT_BIG(*) FROM dbo.LecturasNodo5min WHERE instante > '2026-07-01T05:00:00') AS VARCHAR(12))
     + ' piezas=' + CAST((SELECT COUNT_BIG(*) FROM dbo.Mediciones m JOIN dbo.Variables v ON v.variable_id = m.variable_id AND v.codigo = 'PIEZAS' WHERE m.event_time > '2026-07-01T05:00:00') AS VARCHAR(12))
     + ' sesiones=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE inicio >= '2026-07-01T05:00:00') AS VARCHAR(9)) + ' paros=' + CAST((SELECT COUNT(*) FROM dbo.Paros WHERE inicio >= '2026-07-01T05:00:00') AS VARCHAR(9))
     + ' lotes_por_estado=' + ISNULL((SELECT STRING_AGG(estado + ':' + CAST(n AS VARCHAR(4)), ',') FROM (SELECT estado, COUNT(*) n FROM dbo.ProduccionLotes GROUP BY estado) q), '-');
SELECT 'marcha_fuera_de_linea_activa=' + CAST((SELECT COUNT(*) FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
        WHERE l.instante > '2026-07-01T05:00:00' AND l.seg_marcha > 0
          AND NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas k WHERE k.linea_id = c.linea_id AND k.estado = 'ACTIVA' AND k.desde <= DATEADD(MINUTE, -5, l.instante) AND (k.hasta IS NULL OR k.hasta >= l.instante))) AS VARCHAR(12));
SQL
  Q -d $DB -h -1 -i cuenta_gen.sql | grep -v -E '^\s*$'; }
case "$MODO" in
  cuenta) run sql_ok 00_vaciar_jul_ago.sql -v SOLO_CUENTA=1 ;;
  prueba|completa)
    [ "${CONFIRMO:-}" = "SI" ] || { echo "Falta CONFIRMO=SI: este modo VACIA julio y agosto de $DB (sin respaldo)."; exit 2; }
    run sql_ok 00_vaciar_jul_ago.sql -v SOLO_CUENTA=0
    run bash "$S/10_calendario_programa.sh"
    if [ "$MODO" = "prueba" ]; then
      N=$(date -u -d "$DIA + 1 day" +%F)
      run bash "$S/20_lecturas.sh" $DIA $N
      echo "-- conteos de la prueba de 1 dia ($DIA)"; conteos
      echo "== prueba lista: revisar que marcha_fuera_de_linea_activa=0, piezas>0 y que no haya errores arriba. Luego: CONFIRMO=SI bash corre_mes.sh completa (vuelve a vaciar)."
    else
      for M in 2026-07 2026-08; do
        MA=$M-01; MS=$(date -u -d "$MA + 1 month" +%F)
        run bash "$S/20_lecturas.sh" $MA $MS
        run bash "$S/30_derivar_resolver.sh" $MA
        run bash "$S/40_produccion.sh" "$MA"
      done
      run bash "$S/50_mantenimiento.sh"
      run bash "$S/60_cierre_revision.sh" "2026-07 2026-08"
      echo "-- conteos finales"; conteos
    fi ;;
  *) echo "Uso: bash corre_mes.sh cuenta | prueba [dia] | completa"; exit 2 ;;
esac
echo "== $(date -u +%FT%TZ) fin corre_mes $MODO"
