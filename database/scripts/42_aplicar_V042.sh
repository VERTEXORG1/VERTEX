#!/bin/bash
# 42_aplicar_V042.sh  (V042 · detector sin avisos de CEROS reemplazados + horas_acumuladas del contador). Corre EN ESTE PC desde Git Bash sobre VERTEX_PRUEBA.
# 0) guarda: MODO_DEMO_SIN_SELLO = 1 o se detiene  B) instala sp_vx_cambios_estado_detectar y sp_vx_resultados_individuales_recalcular (sin cambios de esquema)
# C) pruebas V042 del agente QA (tests/V042_detector_y_horas_pruebas_qa.sql; si no existe, se detiene)  D) recalcula HORAS_CICLO del lote A y muestra horas_acumuladas.
# Reversa: no hay cambios de esquema. Antes de instalar, el paso B guarda la definicion VIGENTE de cada procedimiento en $TEMP/vx_s42/previo_<sp>.sql
#   (V039-V041 no estan en git: HEAD tiene versiones anteriores). Para volver: sqlcmd -S localhost -E -C -I -d VERTEX_PRUEBA -i <ese archivo> (es CREATE OR ALTER).
#   horas_acumuladas ya escritas quedan con su valor (son horas por reloj reales; no se revierten).
# Uso: bash database/scripts/42_aplicar_V042.sh
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd); SRC="$AQUI/.."; D="${TEMP:-/tmp}/vx_s42"; WRK=$D/work; DB=VERTEX_PRUEBA
mkdir -p "$WRK"; exec > >(tee -a "$D/aplicar_V042_$(date -u +%Y%m%d_%H%M%S).log") 2>&1
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
echo "-- 0) guarda MODO_DEMO_SIN_SELLO"
MODO=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT ISNULL((SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO'), N'?')" | tr -d '[:space:]')
[ "$MODO" = "1" ] || { echo "ERROR: MODO_DEMO_SIN_SELLO = '$MODO' (se esperaba 1). No se aplica nada: nada debe bloquear el minado."; exit 1; }
T="$SRC/tests/V042_detector_y_horas_pruebas_qa.sql"
[ -f "$T" ] || { echo "ERROR: falta $T (lo escribe el agente QA). No se aplica nada."; exit 1; }
echo "-- A) migracion: sin cambios de esquema en V042"
echo "-- B) procedimientos"
for N in R__sp_vx_cambios_estado_detectar R__sp_vx_resultados_individuales_recalcular; do
  F="$SRC/procedures/$N.sql"; [ -f "$F" ] || { echo "ERROR: falta $F"; exit 1; }
  P="$D/previo_${N#R__}.sql"
  sqlcmd -S localhost -E -C -b -f 65001 -I -d $DB -y 0 -Q "SET NOCOUNT ON; SELECT OBJECT_DEFINITION(OBJECT_ID(N'dbo.${N#R__}'))" < /dev/null | tail -n +3 | sed -E '0,/^CREATE +PROCEDURE/s//CREATE OR ALTER PROCEDURE/' > "$P"
  [ -s "$P" ] || { echo "ERROR: no se pudo respaldar dbo.${N#R__}"; exit 1; }; echo "   respaldo $P"
  if head -c2 "$F" | grep -q $'\xff\xfe'; then iconv -f UTF-16 -t UTF-8 "$F" > "$WRK/sp.sql"; else cp "$F" "$WRK/sp.sql"; fi
  sed -i '1s/^\xEF\xBB\xBF//; s/\r$//' "$WRK/sp.sql"
  Q -d $DB -i "$WRK/sp.sql" > /dev/null || { echo "ERROR instalando $N"; exit 1; }; echo "   ok $N"
done
echo "-- C) pruebas V042 del agente QA"
sed "1s/^\xEF\xBB\xBF//; s/\r$//" "$T" > "$WRK/qa.sql"; Q -d $DB -i "$WRK/qa.sql"
echo "-- D) recalcular resultados individuales de los 10 CEROS del lote A (misma llamada que la etapa 50) y horas_acumuladas"
cat > "$WRK/recalc.sql" <<'SQL'
SET NOCOUNT ON;
DECLARE @A1 DATETIME2(0) = (SELECT CAST(fin_real AS DATETIME2(0)) FROM dbo.ProduccionLotes WHERE codigo = 'L2-2607-01' AND estado = 'TERMINADO');
IF @A1 IS NULL THROW 50404, N'No esta el lote L2-2607-01 (TERMINADO).', 1;
DECLARE @hasta DATETIME2(0) = DATEADD(MINUTE, 5, @A1), @eq UNIQUEIDENTIFIER, @c VARCHAR(30);
DECLARE ce CURSOR LOCAL FAST_FORWARD FOR
    SELECT codigo, equipo_id FROM dbo.Equipos WHERE codigo IN ('CERO-060','CERO-010','CERO-053','CERO-033','CERO-056','CERO-058','CERO-039','CERO-029','CERO-069','CERO-021') ORDER BY codigo;
OPEN ce; FETCH ce INTO @c, @eq;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_resultados_individuales_recalcular @equipo_id = @eq, @hasta = @hasta, @silencioso = 1;
    FETCH ce INTO @c, @eq;
END
CLOSE ce; DEALLOCATE ce;
SELECT e.codigo, k.ciclo_numero, k.horas_acumuladas, r.valor AS horas_ciclo_vigente
FROM dbo.Equipos e
LEFT JOIN dbo.ContadoresCicloMotor k ON k.equipo_id = e.equipo_id AND k.activo = 1
LEFT JOIN dbo.ResultadosIndividuales r ON r.entidad_tipo = 'MOTOR' AND r.motor_id = k.motor_id AND r.tipo_resultado = 'HORAS_CICLO' AND r.is_current = 1
WHERE e.codigo IN ('CERO-060','CERO-010','CERO-053','CERO-033','CERO-056','CERO-058','CERO-039','CERO-029','CERO-069','CERO-021') ORDER BY e.codigo;
SQL
Q -d $DB -i "$WRK/recalc.sql"
echo "== fin V042"
