#!/bin/bash
# 43_contadores_iniciales.sh  (V043 · ciclo 1 de los CEROS EN MARCHA del lote A). Corre EN ESTE PC desde Git Bash sobre VERTEX_PRUEBA. Escribe datos: lo corre el usuario tras el «si» (NO lo corre el agente 09).
# Hueco: los 5 CEROS en marcha (010, 033, 053, 056, 060) no tienen fila en dbo.ContadoresCicloMotor (solo la crean las intervenciones de los apagados) -> sin HORAS_CICLO ni horas_acumuladas.
# 0) guarda: MODO_DEMO_SIN_SELLO = 1, y existen el procedimiento y las pruebas QA (si falta algo se detiene ANTES de escribir)
# B) instala sp_vx_contador_ciclo_inicial (sin cambios de esquema; si ya existiera guarda su definicion previa)  C) pruebas tests/V043_contador_ciclo_inicial_pruebas_qa.sql del agente QA
# D) transaccion con guarda: llama al procedimiento SOLO para los CEROS del lote A sin contador activo; aborta si alguno de ellos no es de los 5 en marcha, si no se crean exactamente los esperados o si cambia un contador existente
# E) recalcula (misma llamada del paso D del guion 42) y muestra por CERO: ciclo_numero, inicio_ciclo, horas_acumuladas, HORAS_CICLO vigente y HORAS_EQUIPO_AGREGADO.
# Reversa (solo VERTEX_PRUEBA): los contadores creados llevan motivo_inicio 'Ciclo inicial: puesta en servicio (siembra 1b2, lote A)' y reiniciado_por NULL; para quitarlos hay que borrar esas 5 filas
#   (y sus ResultadosIndividuales HORAS_CICLO) con autorizacion del usuario. El procedimiento nuevo se retira con DROP PROCEDURE dbo.sp_vx_contador_ciclo_inicial.
# Re-ejecutable: sin CEROS sin contador no crea nada (el procedimiento es idempotente).
# Uso: bash database/scripts/minado_1b2_loteA/43_contadores_iniciales.sh
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd); SRC="$AQUI/../.."; D="${TEMP:-/tmp}/vx_s43"; WRK=$D/work; DB=VERTEX_PRUEBA
mkdir -p "$WRK"; exec > >(tee -a "$D/aplicar_V043_$(date -u +%Y%m%d_%H%M%S).log") 2>&1
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
echo "-- 0) guardas"
MODO=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT ISNULL((SELECT valor FROM dbo.ConfiguracionSistema WHERE clave = 'MODO_DEMO_SIN_SELLO'), N'?')" | tr -d '[:space:]')
[ "$MODO" = "1" ] || { echo "ERROR: MODO_DEMO_SIN_SELLO = '$MODO' (se esperaba 1). No se aplica nada: nada debe bloquear el minado."; exit 1; }
T="$SRC/tests/V043_contador_ciclo_inicial_pruebas_qa.sql"
[ -f "$T" ] || { echo "ERROR: falta $T (lo escribe el agente QA). No se aplica nada."; exit 1; }
N=R__sp_vx_contador_ciclo_inicial; F="$SRC/procedures/$N.sql"
[ -f "$F" ] || { echo "ERROR: falta $F"; exit 1; }
echo "-- B) procedimiento"
P="$D/previo_sp_vx_contador_ciclo_inicial.sql"
sqlcmd -S localhost -E -C -b -f 65001 -I -d $DB -y 0 -Q "SET NOCOUNT ON; SELECT ISNULL(OBJECT_DEFINITION(OBJECT_ID(N'dbo.sp_vx_contador_ciclo_inicial')), N'')" < /dev/null | tail -n +3 | sed -E '0,/^CREATE +PROCEDURE/s//CREATE OR ALTER PROCEDURE/' > "$P"
if [ -s "$P" ] && grep -q "PROCEDURE" "$P"; then echo "   respaldo de la definicion previa: $P"; else echo "   no existia: es nueva (reversa = DROP PROCEDURE)"; fi
if head -c2 "$F" | grep -q $'\xff\xfe'; then iconv -f UTF-16 -t UTF-8 "$F" > "$WRK/sp.sql"; else cp "$F" "$WRK/sp.sql"; fi
sed -i '1s/^\xEF\xBB\xBF//; s/\r$//' "$WRK/sp.sql"
Q -d $DB -i "$WRK/sp.sql" > /dev/null || { echo "ERROR instalando $N"; exit 1; }; echo "   ok $N"
echo "-- C) pruebas V043 del agente QA"
sed "1s/^\xEF\xBB\xBF//; s/\r$//" "$T" > "$WRK/qa.sql"; Q -d $DB -i "$WRK/qa.sql"
echo "-- D) contadores iniciales de los CEROS del lote A sin contador activo (transaccion con guarda)"
cat > "$WRK/crear.sql" <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @A0 DATETIME2(0), @A1 DATETIME2(0);
SELECT @A0 = CAST(inicio_real AS DATETIME2(0)), @A1 = CAST(fin_real AS DATETIME2(0)) FROM dbo.ProduccionLotes WHERE codigo = 'L2-2607-01' AND estado = 'TERMINADO';
IF @A0 IS NULL OR @A1 IS NULL THROW 50404, N'No esta el lote A (L2-2607-01 TERMINADO con inicio y fin reales).', 1;
DECLARE @admin UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @admin IS NULL THROW 50404, N'Falta el administrador.', 1;
CREATE TABLE #marcha (cod VARCHAR(30) COLLATE DATABASE_DEFAULT PRIMARY KEY);
INSERT #marcha (cod) VALUES ('CERO-060'), ('CERO-010'), ('CERO-053'), ('CERO-033'), ('CERO-056');
CREATE TABLE #todos (cod VARCHAR(30) COLLATE DATABASE_DEFAULT PRIMARY KEY);
INSERT #todos (cod) VALUES ('CERO-060'), ('CERO-010'), ('CERO-053'), ('CERO-033'), ('CERO-056'), ('CERO-058'), ('CERO-039'), ('CERO-029'), ('CERO-069'), ('CERO-021');
-- CEROS del lote A sin contador activo
SELECT t.cod, e.equipo_id INTO #faltan FROM #todos t JOIN dbo.Equipos e ON e.codigo = t.cod
WHERE NOT EXISTS (SELECT 1 FROM dbo.ContadoresCicloMotor k WHERE k.equipo_id = e.equipo_id AND k.activo = 1);
DECLARE @previos INT = (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor k JOIN dbo.Equipos e ON e.equipo_id = k.equipo_id JOIN #todos t ON t.cod = e.codigo);
-- GUARDA 1: solo pueden faltar CEROS de los 5 en marcha
DECLARE @raros NVARCHAR(MAX) = (SELECT STRING_AGG(f.cod, ', ') FROM #faltan f WHERE NOT EXISTS (SELECT 1 FROM #marcha m WHERE m.cod = f.cod));
IF @raros IS NOT NULL THROW 50900, N'GUARDA: hay CEROS sin contador activo que no son de los 5 en marcha; no se escribe nada. Revisar a mano.', 1;
DECLARE @n INT = (SELECT COUNT(*) FROM #faltan);
IF @n = 0 BEGIN PRINT N'Los 10 CEROS ya tienen contador activo: no hay nada que crear.'; RETURN; END
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @eq UNIQUEIDENTIFIER;
    -- [Opus 10/12] la fila que devuelve el procedimiento se guarda aqui (WITH RESULT SETS NONE daba error 11535)
    DECLARE @sal TABLE (contador_id UNIQUEIDENTIFIER, equipo_id UNIQUEIDENTIFIER, motor_id UNIQUEIDENTIFIER, ciclo_numero INT, inicio_ciclo DATETIME2(7),
                        horas_acumuladas DECIMAL(18, 6), motivo_inicio NVARCHAR(400), activo BIT, creado INT);
    DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT equipo_id FROM #faltan ORDER BY cod;
    OPEN c; FETCH c INTO @eq;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        INSERT @sal EXEC dbo.sp_vx_contador_ciclo_inicial @equipo_id = @eq, @registrado_por = @admin,
             @motivo = N'Ciclo inicial: puesta en servicio (siembra 1b2, lote A)', @origen = 'MINADO';
        FETCH c INTO @eq;
    END
    CLOSE c; DEALLOCATE c;
    -- GUARDA 2: se crearon exactamente los esperados (1 por CERO sin contador) y ningun contador existente cambio
    DECLARE @creados INT = (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor k JOIN #faltan f ON f.equipo_id = k.equipo_id WHERE k.activo = 1 AND k.ciclo_numero = 1 AND k.reiniciado_por IS NULL);
    DECLARE @despues INT = (SELECT COUNT(*) FROM dbo.ContadoresCicloMotor k JOIN dbo.Equipos e ON e.equipo_id = k.equipo_id JOIN #todos t ON t.cod = e.codigo);
    IF @creados <> @n OR @despues <> @previos + @n THROW 50901, N'GUARDA: los contadores creados no coinciden con los esperados; ROLLBACK.', 1;
    COMMIT TRANSACTION;
    PRINT CONCAT(N'Contadores iniciales creados: ', @n);
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH
SQL
Q -d $DB -i "$WRK/crear.sql"
echo "-- E) recalcular resultados individuales de los 10 CEROS del lote A (misma llamada que el paso D del guion 42) y mostrar horas"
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
SELECT e.codigo, k.ciclo_numero, k.inicio_ciclo, k.horas_acumuladas, r.valor AS horas_ciclo_vigente, q.valor AS horas_equipo_agregado,
       CASE WHEN e.codigo IN ('CERO-060','CERO-010','CERO-053','CERO-033','CERO-056') AND (r.valor IS NULL OR r.valor NOT BETWEEN 473.7 AND 474.0) THEN 'REVISAR: fuera de 473,7-474,0 h' ELSE 'ok' END AS control
FROM dbo.Equipos e
LEFT JOIN dbo.ContadoresCicloMotor k ON k.equipo_id = e.equipo_id AND k.activo = 1
LEFT JOIN dbo.ResultadosIndividuales r ON r.entidad_tipo = 'MOTOR' AND r.motor_id = k.motor_id AND r.tipo_resultado = 'HORAS_CICLO' AND r.is_current = 1
LEFT JOIN dbo.ResultadosIndividuales q ON q.entidad_tipo = 'EQUIPO' AND q.equipo_id = e.equipo_id AND q.tipo_resultado = 'HORAS_EQUIPO_AGREGADO' AND q.is_current = 1
WHERE e.codigo IN ('CERO-060','CERO-010','CERO-053','CERO-033','CERO-056','CERO-058','CERO-039','CERO-029','CERO-069','CERO-021') ORDER BY e.codigo;
SQL
Q -d $DB -i "$WRK/recalc.sql"
echo "== fin V043"
