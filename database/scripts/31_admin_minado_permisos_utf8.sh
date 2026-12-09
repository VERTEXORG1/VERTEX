#!/bin/bash
# 31_admin_minado_permisos_utf8.sh  (F07 / S3 · pestaña «Errores del minado»: permisos y codificacion)
# Corre EN ESTE PC desde Git Bash (SQL Server local, autenticacion de Windows) sobre VERTEX_PRUEBA. Dos defectos probados el 09/12:
#  1) Permisos: sp_vx_minado_accion usa SQL dinamico y app_demo_user no tiene UPDATE/DELETE (error 229). Arreglo: el procedimiento lleva
#     WITH EXECUTE AS OWNER (sin permisos a tablas). El actor queda en MinadoError.Usuario por el parametro @Usuario del backend
#     (ORIGINAL_LOGIN() si viniera vacio; dentro del EXECUTE AS, SUSER_SNAME() devolveria al propietario).
#  2) Codificacion: los textos salian como «BajÃ³n» por instalar sin UTF-8. Se reinstala con sqlcmd -f 65001.
# Pasos (todos idempotentes):
#   A) Reinstala con -f 65001 R__fn_vx_minado_filas, R__sp_vx_minado_indexar, R__sp_vx_minado_revisar, R__sp_vx_minado_accion (CREATE OR ALTER).
#   B) Re-siembra el catalogo MinadoChequeo ejecutando el MISMO bloque MERGE de V033 (texto bueno del archivo; no toca Activo).
#   C) Corre el procedimiento normal sp_vx_minado_revisar en cada mes con corrida: actualiza el Detalle de los errores ABIERTOS (sin parches).
#   D) Control (solo informe): conteos, textos con tildes, errores NO abiertos que siguen con «Ã» (id, estado) y permiso EXECUTE de app_demo_user.
# Uso:  bash database/scripts/31_admin_minado_permisos_utf8.sh   (lee los .sql de ../procedures y ../migrations; temporales y log en $TEMP/vx_s31)
# No hace respaldo: no cambia tablas ni esquema (solo procedimientos y catalogo).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd); SRC="$AQUI/.."; D="${TEMP:-/tmp}/vx_s31"; WRK=$D/work; DB=VERTEX_PRUEBA
mkdir -p "$WRK"
LOG=$D/permisos_utf8_$(date -u +%Y%m%d_%H%M%S).log
exec > >(tee -a "$LOG") 2>&1
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
echo "== $(date -u +%FT%TZ) inicio permisos + UTF-8 del registro del minado sobre $DB"

# Guardas: la base debe existir y tener el registro del minado (V033)
N=$(Q -d master -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.databases WHERE name = N'$DB'" | tr -d '[:space:]')
[ "$N" = "1" ] || { echo "ERROR: no existe $DB"; exit 1; }
N=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.tables WHERE name IN (N'MinadoCorrida',N'MinadoFila',N'MinadoChequeo',N'MinadoError')" | tr -d '[:space:]')
[ "$N" = "4" ] || { echo "ERROR: falta el registro del minado (V033) en $DB"; exit 1; }

# Copias de trabajo: UTF-8 sin BOM ni CR (los .sql pueden venir en UTF-16 de Windows)
for f in R__fn_vx_minado_filas R__sp_vx_minado_indexar R__sp_vx_minado_revisar R__sp_vx_minado_accion V033__registro_minado; do
  F="$SRC/procedures/$f.sql"; case "$f" in V*) F="$SRC/migrations/$f.sql";; esac
  [ -f "$F" ] || { echo "ERROR: falta $F"; exit 1; }
  if head -c2 "$F" | grep -q $'\xff\xfe'; then iconv -f UTF-16 -t UTF-8 "$F" > "$WRK/$f.sql"; else cp "$F" "$WRK/$f.sql"; fi
  sed -i '1s/^\xEF\xBB\xBF//; s/\r$//' "$WRK/$f.sql"
done
grep -q 'WITH EXECUTE AS OWNER' "$WRK/R__sp_vx_minado_accion.sql" || { echo "ERROR: la copia de sp_vx_minado_accion no trae EXECUTE AS OWNER "; exit 1; }
grep -q 'ORIGINAL_LOGIN' "$WRK/R__sp_vx_minado_accion.sql" || { echo "ERROR: la copia de sp_vx_minado_accion no trae ORIGINAL_LOGIN"; exit 1; }

echo "-- A) reinstalar procedimientos con -f 65001"
for f in R__fn_vx_minado_filas R__sp_vx_minado_indexar R__sp_vx_minado_revisar R__sp_vx_minado_accion; do
  Q -d $DB -i "$WRK/$f.sql" > /dev/null && echo "   ok $f"
done

echo "-- B) re-sembrar el catalogo MinadoChequeo (bloque MERGE de V033)"
sed -n '/^-- ---------- Catalogo de chequeos/,/^PRINT .++ Cat/p' "$WRK/V033__registro_minado.sql" > "$WRK/catalogo.sql"
grep -q '^MERGE dbo.MinadoChequeo' "$WRK/catalogo.sql" && grep -q '^COMMIT TRANSACTION;' "$WRK/catalogo.sql" || { echo "ERROR: no se pudo extraer el bloque del catalogo de V033"; exit 1; }
Q -d $DB -i "$WRK/catalogo.sql"

echo "-- C) revisar cada mes con corrida (procedimiento normal; actualiza Detalle de los ABIERTOS)"
MESES=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT DISTINCT Mes FROM dbo.MinadoCorrida ORDER BY Mes" | tr -d '\r' | grep -E '^[0-9]{4}-[0-9]{2}$' || true)
[ -n "$MESES" ] || echo "   (no hay corridas: nada que revisar)"
for M in $MESES; do
  echo "   revisar $M"
  Q -d $DB -Q "SET NOCOUNT ON; EXEC dbo.sp_vx_minado_revisar @Mes = '$M', @Silencioso = 1;"
done

echo "-- D) control (solo informe)"
cat > "$WRK/control.sql" <<'SQL'
SET NOCOUNT ON; SET QUOTED_IDENTIFIER ON;
DECLARE @pat NVARCHAR(40) = N'%[' + NCHAR(195) + NCHAR(194) + N']%';
SELECT 'Catalogo' AS Que, COUNT(*) AS N, SUM(CASE WHEN Descripcion LIKE @pat OR Explicacion LIKE @pat THEN 1 ELSE 0 END) AS ConMojibake FROM dbo.MinadoChequeo;
SELECT 'Errores ' + Estado AS Que, COUNT(*) AS N, SUM(CASE WHEN Detalle LIKE @pat OR ValorAnterior LIKE @pat OR ValorNuevo LIKE @pat THEN 1 ELSE 0 END) AS ConMojibake FROM dbo.MinadoError GROUP BY Estado ORDER BY Estado;
SELECT ErrorId, Estado, LEFT(Detalle, 100) AS DetalleConMojibake FROM dbo.MinadoError WHERE Estado <> 'ABIERTO' AND (Detalle LIKE @pat OR ValorAnterior LIKE @pat OR ValorNuevo LIKE @pat) ORDER BY ErrorId;
SELECT TOP (5) Codigo, Descripcion FROM dbo.MinadoChequeo WHERE Codigo IN ('BAJON_FIN_INVALIDO','BAJON_SIN_RESOLVER','SESION_FIN_INVALIDO','INTERRUPCION_SIN_RESOLVER','LOTE_VENCIDO_SIN_CERRAR') ORDER BY Codigo;
SELECT TOP (5) ErrorId, Codigo, Estado, LEFT(Detalle, 120) AS Detalle FROM dbo.MinadoError WHERE Detalle LIKE N'%[áéíóúñ]%' ORDER BY ErrorId DESC;
SELECT p.name AS Procedimiento, CASE WHEN m.execute_as_principal_id IS NOT NULL THEN 'EXECUTE AS OWNER' ELSE 'sin EXECUTE AS' END AS Contexto,
       ISNULL(HAS_PERMS_BY_NAME(N'dbo.' + p.name, 'OBJECT', 'EXECUTE') , 0) AS PuedeEjecutarEsteLogin
FROM sys.procedures p JOIN sys.sql_modules m ON m.object_id = p.object_id WHERE p.name IN (N'sp_vx_minado_accion', N'sp_vx_minado_revisar', N'sp_vx_minado_indexar');
SELECT 'EXECUTE de app_demo_user en sp_vx_minado_accion' AS Que,
       CASE WHEN EXISTS (SELECT 1 FROM sys.database_permissions dp WHERE dp.major_id = OBJECT_ID(N'dbo.sp_vx_minado_accion') AND dp.permission_name = 'EXECUTE'
                         AND dp.state IN ('G','W') AND dp.grantee_principal_id = DATABASE_PRINCIPAL_ID(N'app_demo_user')) THEN 'SI' ELSE 'NO (dar GRANT EXECUTE; no se da a tablas)' END AS Resultado;
SQL
Q -d $DB -i "$WRK/control.sql"
echo "== $(date -u +%FT%TZ) fin. Log: $LOG"
