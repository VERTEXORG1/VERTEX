#!/bin/bash
# 32_minado_correccion_en_bloque.sh  (F07 / S3 · registro del minado: correccion en bloque de los errores ABIERTOS de un mes)
# NO es un paso fijo del minado: se corre solo cuando el usuario lo pide para un mes. Solo VERTEX_PRUEBA, en este PC (Git Bash, autenticacion de Windows).
# Recorre dbo.MinadoError ABIERTOS del mes (MinadoError -> MinadoFila -> MinadoCorrida.Mes), por ErrorId, y llama al MISMO procedimiento que la
# pestaña (dbo.sp_vx_minado_accion, @Silencioso = 1) con MinadoChequeo.AccionSugerida del codigo:
#   CORRER, CANCELAR   tal cual.
#   CAMBIAR_FECHA      solo PARO_CLASIFICADO_ANTES_DEL_FIN (Paros.clasificado_en = COALESCE(fin, inicio) + 5 min, UTC). Otro codigo: no actua («sin regla de fecha»).
#   ELIMINAR o sin accion sugerida: nunca se actua (queda para el usuario).
# Cada llamada va en su propio lote (el procedimiento maneja su transaccion); un fallo se registra y se sigue.
# Al final corre sp_vx_minado_revisar @Mes (revision normal) e informa por codigo: intentados / Ok / fallidos, conteo final por Estado y lista de fallidos.
# Uso:  bash database/scripts/32_minado_correccion_en_bloque.sh 2026-07 [usuario] [--vista]     (usuario por defecto: admin)
#       --vista  solo muestra errores abiertos por codigo y accion y sale sin cambiar nada.   Log y temporales en $TEMP/vx_s32
set -euo pipefail
DB=VERTEX_PRUEBA; D="${TEMP:-/tmp}/vx_s32"; mkdir -p "$D"
MES=""; USU=""; VISTA=0
for a in "$@"; do
  case "$a" in --vista) VISTA=1;; *) if [ -z "$MES" ]; then MES="$a"; elif [ -z "$USU" ]; then USU="$a"; else echo "ERROR: argumento sobrante: $a"; exit 1; fi;; esac
done
USU="${USU:-admin}"
[[ "$MES" =~ ^[0-9]{4}-[0-9]{2}$ ]] || { echo "Uso: bash 32_minado_correccion_en_bloque.sh AAAA-MM [usuario] [--vista]"; exit 1; }
[[ "$USU" =~ ^[A-Za-z0-9_.@-]{1,60}$ ]] || { echo "ERROR: usuario no valido"; exit 1; }
LOG=$D/correccion_${MES}_$(date -u +%Y%m%d_%H%M%S).log
exec > >(tee -a "$LOG") 2>&1
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
echo "== $(date -u +%FT%TZ) correccion en bloque del minado · mes $MES · usuario $USU · base $DB $([ $VISTA = 1 ] && echo '(solo vista)')"

# Guardas: base, registro del minado y corrida del mes
N=$(Q -d master -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.databases WHERE name = N'$DB'" | tr -d '[:space:]')
[ "$N" = "1" ] || { echo "ERROR: no existe $DB"; exit 1; }
N=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.tables WHERE name IN (N'MinadoCorrida',N'MinadoFila',N'MinadoChequeo',N'MinadoError')" | tr -d '[:space:]')
[ "$N" = "4" ] || { echo "ERROR: falta el registro del minado (V033) en $DB"; exit 1; }
N=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.MinadoCorrida WHERE Mes = '$MES'" | tr -d '[:space:]')
[ "$N" -ge 1 ] 2>/dev/null || { echo "ERROR: el mes $MES no tiene corrida en MinadoCorrida"; exit 1; }

# Clasificacion comun (vista previa y recorrido): Accion = CORRER | CANCELAR | CAMBIAR_FECHA | SIN_REGLA_FECHA | NO_ACTUAR
PLAN_CTE="WITH x AS (
  SELECT e.ErrorId, e.Codigo, ISNULL(ch.AccionSugerida, '(ninguna)') AS Sugerida,
         CASE WHEN ch.AccionSugerida IN ('CORRER','CANCELAR') THEN ch.AccionSugerida
              WHEN ch.AccionSugerida = 'CAMBIAR_FECHA' AND e.Codigo = 'PARO_CLASIFICADO_ANTES_DEL_FIN' THEN 'CAMBIAR_FECHA'
              WHEN ch.AccionSugerida = 'CAMBIAR_FECHA' THEN 'SIN_REGLA_FECHA'
              ELSE 'NO_ACTUAR' END AS Accion
  FROM dbo.MinadoError e
  JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId
  JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId AND c.Mes = '$MES'
  LEFT JOIN dbo.MinadoChequeo ch ON ch.Codigo = e.Codigo
  WHERE e.Estado = 'ABIERTO')"

echo "-- Vista previa: errores ABIERTOS de $MES por codigo y accion"
Q -d $DB -Q "SET NOCOUNT ON; $PLAN_CTE SELECT Codigo, Sugerida, Accion, COUNT(*) AS Abiertos FROM x GROUP BY Codigo, Sugerida, Accion ORDER BY Accion, Codigo;
$PLAN_CTE SELECT Accion, COUNT(*) AS Abiertos FROM x GROUP BY Accion ORDER BY Accion;"
if [ "$VISTA" = 1 ]; then echo "== --vista: no se cambio nada. Log: $LOG"; exit 0; fi

# Lista de trabajo (solo los que se actuan), en orden por ErrorId
LISTA=$D/lista_$MES.txt; RES=$D/resultado_$MES.txt; : > "$RES"
Q -d $DB -h -1 -s '|' -Q "SET NOCOUNT ON; $PLAN_CTE SELECT ErrorId, Codigo, Accion FROM x WHERE Accion IN ('CORRER','CANCELAR','CAMBIAR_FECHA') ORDER BY ErrorId" | tr -d '\r' | grep -E '^[0-9]+\|' > "$LISTA" || true
TOT=$(wc -l < "$LISTA" | tr -d ' ')
echo "-- Actuando sobre $TOT errores (uno por lote)"
while IFS='|' read -r EID COD PLAN; do
  SQL="SET NOCOUNT ON; SET QUOTED_IDENTIFIER ON;
DECLARE @ok BIT = 0, @msg NVARCHAR(400) = NULL, @f DATETIME2(3) = NULL, @col SYSNAME = NULL;
BEGIN TRY
  IF '$PLAN' = 'CAMBIAR_FECHA'
  BEGIN
    SELECT @f = DATEADD(MINUTE, 5, COALESCE(p.fin, p.inicio)), @col = N'clasificado_en'
    FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId AND f.Tabla = N'Paros'
    JOIN dbo.Paros p ON CONVERT(NVARCHAR(100), p.paro_id) = f.Clave WHERE e.ErrorId = $EID;
    IF @f IS NULL SET @msg = N'No se pudo calcular la fecha nueva (paro no encontrado).';
  END
  IF @msg IS NULL
    EXEC dbo.sp_vx_minado_accion @ErrorId = $EID, @Accion = '$PLAN', @NuevaFecha = @f, @Columna = @col, @Usuario = N'$USU', @Silencioso = 1, @Ok = @ok OUTPUT, @Mensaje = @msg OUTPUT;
END TRY
BEGIN CATCH
  SET @ok = 0; SET @msg = LEFT(CONCAT(N'EXCEPCION ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()), 400);
END CATCH
SELECT CONCAT('RES|', $EID, '|$COD|$PLAN|', CAST(@ok AS INT), '|', REPLACE(REPLACE(ISNULL(@msg, N''), CHAR(13), N' '), CHAR(10), N' '));"
  LINEA=$(Q -d $DB -h -1 -Q "$SQL" 2>&1 | tr -d '\r' | grep -E '^RES\|' | head -1 || true)
  [ -n "$LINEA" ] || LINEA="RES|$EID|$COD|$PLAN|0|sqlcmd no devolvio resultado"
  echo "$LINEA" >> "$RES"
done < "$LISTA"

echo "-- Revision normal del mes (sp_vx_minado_revisar)"
Q -d $DB -Q "SET NOCOUNT ON; EXEC dbo.sp_vx_minado_revisar @Mes = '$MES', @Silencioso = 1;" || echo "AVISO: la revision devolvio error"

echo "-- Informe por codigo (intentados / Ok / fallidos)"
awk -F'|' '{k=$3" ["$4"]"; n[k]++; if($5=="1") o[k]++; else f[k]++} END{printf "%-52s %10s %5s %8s\n","Codigo [accion]","Intentados","Ok","Fallidos"; for(k in n) printf "%-52s %10d %5d %8d\n",k,n[k],o[k]+0,f[k]+0}' "$RES" | sort
echo "-- Conteo final por Estado de MinadoError ($MES)"
Q -d $DB -Q "SET NOCOUNT ON; SELECT e.Estado, COUNT(*) AS N FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId WHERE c.Mes = '$MES' GROUP BY e.Estado ORDER BY e.Estado;"
echo "-- Sin tocar: ELIMINAR / sin accion (para el usuario) y CAMBIAR_FECHA sin regla de fecha"
Q -d $DB -Q "SET NOCOUNT ON; $PLAN_CTE SELECT Codigo, CASE Accion WHEN 'SIN_REGLA_FECHA' THEN 'sin regla de fecha' ELSE 'queda para el usuario' END AS Motivo, COUNT(*) AS N FROM x WHERE Accion IN ('NO_ACTUAR','SIN_REGLA_FECHA') GROUP BY Codigo, Accion ORDER BY Accion, Codigo;"
echo "-- Fallidos (ErrorId | Codigo | Accion | Mensaje)"
awk -F'|' '$5!="1"{print $2" | "$3" | "$4" | "$6}' "$RES" | sed 's/^$//' || true
[ -s "$RES" ] && awk -F'|' '$5!="1"{x=1} END{exit x}' "$RES" && echo "(ninguno)"
echo "== $(date -u +%FT%TZ) fin. Log: $LOG"
