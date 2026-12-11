#!/bin/bash
# 41_minado_1b2_loteA.sh  (minado 1b2 del LOTE A, linea 2, julio 2026). Corre EN ESTE PC desde Git Bash sobre VERTEX_PRUEBA. Escribe datos: lo corre el usuario tras el «si» (NO lo corre el agente 09).
# 0) guarda MODO_DEMO_SIN_SELLO = 1 y base = VERTEX_PRUEBA  1) catalogos, roles, energia, permisos, repuestos  2) ciclo de los 5 CEROS apagados (baliza/banco/orden/regreso; guarda de choque)
# 3) estados y relevos de los 10 CEROS  9) conteos informativos. Todo con procedimientos sp_vx_* (sin INSERT directo). Errores de siembra: se anotan en MinadoError y se sigue; solo un CHOQUE detiene (THROW 50900).
# Re-ejecutable y determinista. Uso: bash database/scripts/minado_1b2_loteA/41_minado_1b2_loteA.sh
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd); D="${TEMP:-/tmp}/vx_s41"; WRK=$D/work; DB=VERTEX_PRUEBA
mkdir -p "$WRK"; exec > >(tee -a "$D/minado_1b2_loteA_$(date -u +%Y%m%d_%H%M%S).log") 2>&1
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
# etapa archivo : corre el .sql armado, muestra solo las lineas «#...» y los errores; si sqlcmd falla (-b: error SQL o CHOQUE 50900) detiene todo
etapa(){ local rc=0; Q -d $DB -h -1 -i "$WRK/$1.sql" > "$WRK/$1.out" 2>&1 || rc=$?; { grep -E '^#|Msg ' "$WRK/$1.out" || true; } | cut -c1-300; [ "$rc" = "0" ] || { echo "DETENIDO: fallo $1 (codigo $rc). Salida completa: $WRK/$1.out"; exit "$rc"; }; }
echo "-- 0) guardas"
ACT=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT DB_NAME()" | tr -d '[:space:]')
[ "$ACT" = "VERTEX_PRUEBA" ] || { echo "ERROR: la conexion apunta a '$ACT', no a VERTEX_PRUEBA"; exit 1; }
MODO=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT ISNULL((SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO'), N'?')" | tr -d '[:space:]')
[ "$MODO" = "1" ] || { echo "ERROR: MODO_DEMO_SIN_SELLO = '$MODO' (se esperaba 1). No se escribe nada: nada debe bloquear el minado."; exit 1; }
for f in errores_ini.inc errores_fin.inc 10_catalogos_energia_permisos 20_ciclos_apagados 30_estados 50_intervalos_resultados 90_resumen; do
  [ -f "$AQUI/$f.sql" ] || { echo "ERROR: falta $AQUI/$f.sql"; exit 1; }
  sed '1s/^\xEF\xBB\xBF//; s/\r$//' "$AQUI/$f.sql" > "$WRK/$f.sql"
done
# armar: sustituye «--#INCLUDE archivo» por su contenido (los x_*.sql son los que se corren)
for f in 10_catalogos_energia_permisos 20_ciclos_apagados 30_estados 50_intervalos_resultados; do
  (cd "$WRK" && perl -pe 'if (/^--#INCLUDE\s+(\S+)/) { open(F, "<", $1) or die "falta $1"; local $/; $_ = <F>; close F }' "$f.sql" > "x_$f.sql")
done
echo "-- 1) catalogos, roles, precios, costos, permisos, repuestos y contadores de energia"; etapa x_10_catalogos_energia_permisos
echo "-- 2) ciclo de los CEROS apagados (guarda de choque)";                                   etapa x_20_ciclos_apagados
echo "-- 3) estados y relevos de los CEROS de L2";                                             etapa x_30_estados
echo "-- 5) resultados individuales (horas por motor y por CERO)";                              etapa x_50_intervalos_resultados
echo "-- 9) conteos por tabla (informativo)";                                                  Q -d $DB -i "$WRK/90_resumen.sql"
echo "== fin minado 1b2 lote A (errores de siembra: tabla MinadoError, pestana Errores del minado)"
