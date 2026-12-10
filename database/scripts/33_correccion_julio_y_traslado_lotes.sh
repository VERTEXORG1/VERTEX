#!/bin/bash
# 33_correccion_julio_y_traslado_lotes.sh  (F07 / S3 · correccion de los 39 errores ABIERTOS de julio, un solo ciclo, decision del usuario 10/12)
# Solo VERTEX_PRUEBA, en este PC (Git Bash, autenticacion de Windows). Se corre solo con el «si» del usuario. Idempotente.
# Pasos (cada uno en su propia transaccion con guarda final; si la guarda falla: ROLLBACK y THROW, el guion se detiene):
#   0 Reinstala los procedimientos tocados: sp_vx_programa_modificar (limpia fechas vigentes de un lote PROGRAMADO que se reprograma, con bitacora),
#     sp_vx_calendario_lineas_guardar (recorta periodos cerrados) y sp_vx_minado_revisar (PARO_SIN_FIN solo si el equipo volvio a marchar en el mes).
#   1 Traslada a agosto los lotes PROGRAMADO del programa de julio con sp_vx_programa_modificar (historial): cada linea desde el 01/08 06:00 Col
#     (11:00 UTC), encadenados en su orden original (inicio_prog, lote_id), misma duracion programada, sin hueco. Instante del cambio = 01/08 05:00 UTC.
#   2 Paros 232, 241, 242 (PROPUESTO): se confirman con su causa sugerida con sp_vx_paro_clasificar; clasificado_en = inicio + 5 min (dato del paro).
#     Los 5 paros (69, 232, 241, 242, 246) quedan ABIERTOS (equipo fuera de servicio).
#   3 Huerfanas 864, 865, 987: sp_vx_sesion_resolver DESCARTAR, nota «conexion temporal en toma libre».
#   4 Calendario: L1 y L6 ACTIVA del 01/08 05:00 UTC al 09/08 05:00 UTC con sp_vx_calendario_lineas_guardar (origen MINADO).
#   5 sp_vx_minado_revisar de julio y comprobacion: 0 errores ABIERTOS.
# Ninguna hora sale del reloj: todas se derivan de los datos (inicio del paro, 01/08 05:00 UTC). Las bitacoras de Auditoria si llevan la hora real (norma del sistema).
# Uso:  bash database/scripts/33_correccion_julio_y_traslado_lotes.sh        (log y temporales en $TEMP/vx_s33)
set -uo pipefail
DB=VERTEX_PRUEBA
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
BASE="${TEMP:-/tmp}"; command -v cygpath >/dev/null 2>&1 && BASE="$(cygpath -m "$BASE")"
D="$BASE/vx_s33"; mkdir -p "$D"; cd "$D"
LOG=$D/s33_$(date -u +%Y%m%d_%H%M%S).log
exec > >(tee -a "$LOG") 2>&1
# sqlcmd (ODBC) no acepta -i con ruta absoluta de Windows aqui: se trabaja en $D con nombres relativos
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
run(){ # run <archivo.sql>
  Q -d $DB -h -1 -s"|" -i "$1" > "$1.out" 2>&1; rc=$?
  grep -E '^#|Msg |Level ' "$1.out" | cut -c1-300
  [ "$rc" = "0" ] || { echo "FALLO en $1 (rc=$rc)"; tail -8 "$1.out" | cut -c1-300; exit 1; }
}
echo "== $(date -u +%FT%TZ) correccion de julio y traslado de lotes · base $DB"

N=$(Q -d master -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.databases WHERE name = N'$DB'" | tr -d '[:space:]')
[ "$N" = "1" ] || { echo "ERROR: no existe $DB"; exit 1; }
R=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT CAST((SELECT COUNT(*) FROM dbo.ProgramasMensuales WHERE mes = '2026-07-01' AND estado = 'CONFIRMADO') AS VARCHAR(4)) + '|' + CAST((SELECT COUNT(*) FROM dbo.Usuarios WHERE username IN ('admin', 'director.produccion1')) AS VARCHAR(4)) + '|' + CAST((SELECT COUNT(*) FROM dbo.MinadoCorrida WHERE Mes = '2026-07') AS VARCHAR(4)) + '|' + CAST((SELECT COUNT(*) FROM dbo.Paros WHERE paro_id IN (69,232,241,242,246)) AS VARCHAR(4)) + '|' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE sesion_id IN (864,865,987)) AS VARCHAR(4))" | tr -d '[:space:]')
[ "$R" = "1|2|1|5|3" ] || [[ "$R" =~ ^1\|2\|[1-9][0-9]*\|5\|3$ ]] || { echo "ABORTA: faltan el programa de julio, los actores, la corrida de julio, los paros o las sesiones ($R)."; exit 2; }

# ---- 0) Procedimientos ----
echo "-- 0) reinstalando procedimientos"
for f in R__sp_vx_programa_modificar R__sp_vx_calendario_lineas_guardar R__sp_vx_minado_revisar; do
  cp "$RAIZ/procedures/$f.sql" "$D/$f.sql"
  run "$f.sql"
  echo "# $f instalado"
done

# ---- 1) Traslado de lotes ----
cat > p1_traslado.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON; SET QUOTED_IDENTIFIER ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @dp UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1');
DECLARE @pid INT = (SELECT programa_id FROM dbo.ProgramasMensuales WHERE mes = '2026-07-01');
IF @dp IS NULL OR @pid IS NULL THROW 50404, N'Falta el director de produccion o el programa de julio.', 1;
DECLARE @corte DATETIME2(0) = '2026-08-01T05:00:00', @base DATETIME2(0) = '2026-08-01T11:00:00', @tope DATETIME2(0) = '2026-09-01T04:59:59';
CREATE TABLE #m (lote_id INT NOT NULL PRIMARY KEY, codigo VARCHAR(20) NOT NULL, linea TINYINT NOT NULL, ord INT NOT NULL, dur_min INT NOT NULL, ini DATETIME2(0) NULL, fin DATETIME2(0) NULL);
INSERT #m (lote_id, codigo, linea, ord, dur_min)
SELECT l.lote_id, l.codigo, l.linea, ROW_NUMBER() OVER (PARTITION BY l.linea ORDER BY l.inicio_prog, l.lote_id), DATEDIFF(MINUTE, l.inicio_prog, l.fin_prog)
FROM dbo.ProduccionLotes l
WHERE l.programa_id = @pid AND l.estado = 'PROGRAMADO' AND l.inicio_prog < @corte
  AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre k WHERE k.lote_id = l.lote_id);
UPDATE m SET ini = DATEADD(MINUTE, a.acum - m.dur_min, @base), fin = DATEADD(MINUTE, a.acum, @base)
FROM #m m CROSS APPLY (SELECT SUM(x.dur_min) AS acum FROM #m x WHERE x.linea = m.linea AND x.ord <= m.ord) a;
DECLARE @n INT = (SELECT COUNT(*) FROM #m);
IF @n = 0
    PRINT '# traslado: no quedan lotes PROGRAMADO de julio por trasladar (ya estaban en agosto)';
ELSE
BEGIN
    IF EXISTS (SELECT 1 FROM #m WHERE ini IS NULL OR fin IS NULL OR dur_min <= 0) THROW 50006, N'Hora NULL o duracion no valida en el traslado.', 1;
    IF (SELECT MAX(fin) FROM #m) > @tope THROW 50006, N'Un lote trasladado terminaria despues del fin de agosto.', 1;
    DECLARE @cambios NVARCHAR(MAX) = (SELECT codigo, CONVERT(VARCHAR(19), ini, 126) AS inicio, CONVERT(VARCHAR(19), fin, 126) AS fin FROM #m ORDER BY linea, ord FOR JSON PATH);
    DECLARE @motivo NVARCHAR(300) = N'Lotes de julio que no arrancaron: el jefe de produccion los traslada a agosto desde el 01/08 06:00, en su orden.';
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.sp_vx_programa_modificar @actor_id = @dp, @programa_id = @pid, @motivo = @motivo, @cambios = @cambios, @instante = @corte;
        -- Guarda: cada lote quedo exactamente donde se calculo, PROGRAMADO y sin fechas vigentes viejas; ninguno fuera de agosto
        IF EXISTS (SELECT 1 FROM #m m JOIN dbo.ProduccionLotes l ON l.lote_id = m.lote_id
                   WHERE l.inicio_prog <> m.ini OR l.fin_prog <> m.fin OR l.inicio_prog IS NULL OR l.fin_prog IS NULL OR l.estado <> 'PROGRAMADO'
                      OR l.inicio_vigente IS NOT NULL OR l.fin_vigente IS NOT NULL)
            THROW 50006, N'Un lote trasladado no quedo en la fecha calculada.', 1;
        IF EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE programa_id = @pid AND estado = 'PROGRAMADO' AND (inicio_prog < @corte OR inicio_prog > @tope OR fin_prog > @tope))
            THROW 50006, N'Queda un lote PROGRAMADO de julio fuera de agosto.', 1;
        IF (SELECT COUNT(*) FROM dbo.ProgramaMensualHistorial WHERE programa_id = @pid AND lote_id IN (SELECT lote_id FROM #m) AND cambiado_en = @corte) < @n
            THROW 50006, N'Falta historial de algun lote trasladado.', 1;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
    PRINT '# traslado: ' + CAST(@n AS VARCHAR(4)) + ' lotes trasladados a agosto';
END
SELECT '#   L' + CAST(l.linea AS VARCHAR(2)) + ': lotes=' + CAST(COUNT(*) AS VARCHAR(4)) + ' inicio=' + CONVERT(VARCHAR(16), MIN(l.inicio_prog), 120) + ' fin=' + CONVERT(VARCHAR(16), MAX(l.fin_prog), 120) + ' UTC'
FROM dbo.ProduccionLotes l WHERE l.programa_id = @pid AND l.estado = 'PROGRAMADO' AND l.inicio_prog >= @corte GROUP BY l.linea ORDER BY l.linea;
SQL
echo "-- 1) traslado de lotes a agosto"; run p1_traslado.sql

# ---- 2) Paros ----
cat > p2_paros.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON; SET QUOTED_IDENTIFIER ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @a IS NULL THROW 50404, N'Falta el administrador.', 1;
DECLARE @id BIGINT, @cs SMALLINT, @ini DATETIME2(3), @t DATETIME2(3), @n INT = 0;
DECLARE @nota NVARCHAR(500) = N'Equipo fuera de servicio: se confirma la causa sugerida por el sistema.';
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT paro_id, causa_sugerida_id, inicio FROM dbo.Paros WHERE paro_id IN (69, 232, 241, 242, 246) AND estado = 'PROPUESTO' ORDER BY paro_id;
    OPEN c; FETCH NEXT FROM c INTO @id, @cs, @ini;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        IF @cs IS NULL OR @ini IS NULL THROW 50006, N'Paro propuesto sin causa sugerida o sin inicio.', 1;
        SET @t = DATEADD(MINUTE, 5, @ini);
        EXEC dbo.sp_vx_paro_clasificar @actor_id = @a, @paro_id = @id, @accion = 'CONFIRMAR', @causa_id = @cs, @nota = @nota, @instante = @t;
        SET @n += 1;
        FETCH NEXT FROM c INTO @id, @cs, @ini;
    END
    CLOSE c; DEALLOCATE c;
    -- Guarda: los 5 siguen abiertos (sin fin), confirmados, con causa y con hora de clasificacion posterior al inicio
    IF (SELECT COUNT(*) FROM dbo.Paros WHERE paro_id IN (69, 232, 241, 242, 246) AND fin IS NULL AND estado = 'CONFIRMADO' AND causa_id IS NOT NULL
               AND clasificado_en IS NOT NULL AND clasificado_en > inicio) <> 5
        THROW 50006, N'Los 5 paros deben quedar abiertos, confirmados y con causa y hora de clasificacion.', 1;
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH
PRINT '# paros: confirmados ahora=' + CAST(@n AS VARCHAR(3)) + '; los 5 (69, 232, 241, 242, 246) abiertos y CONFIRMADO';
SQL
echo "-- 2) paros"; run p2_paros.sql

# ---- 3) Huerfanas ----
cat > p3_huerfanas.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON; SET QUOTED_IDENTIFIER ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @a IS NULL THROW 50404, N'Falta el administrador.', 1;
DECLARE @id BIGINT, @n INT = 0;
DECLARE @nota NVARCHAR(300) = N'conexi' + NCHAR(243) + N'n temporal en toma libre';
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT sesion_id FROM dbo.SesionesMarcha WHERE sesion_id IN (864, 865, 987) AND estado = 'HUERFANA' ORDER BY sesion_id;
    OPEN c; FETCH NEXT FROM c INTO @id;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        EXEC dbo.sp_vx_sesion_resolver @sesion_id = @id, @accion = 'DESCARTAR', @usuario_id = @a, @nota = @nota;
        SET @n += 1;
        FETCH NEXT FROM c INTO @id;
    END
    CLOSE c; DEALLOCATE c;
    IF (SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE sesion_id IN (864, 865, 987) AND estado = 'DESCARTADA' AND asociada_nota IS NOT NULL) <> 3
        THROW 50006, N'Las 3 sesiones huerfanas deben quedar DESCARTADA con nota.', 1;
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH
PRINT '# huerfanas: descartadas ahora=' + CAST(@n AS VARCHAR(3)) + '; las 3 (864, 865, 987) DESCARTADA';
SQL
echo "-- 3) huerfanas"; run p3_huerfanas.sql

# ---- 4) Calendario L1 y L6 ----
cat > p4_calendario.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON; SET QUOTED_IDENTIFIER ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @dp UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1');
IF @dp IS NULL THROW 50404, N'Falta el director de produccion.', 1;
DECLARE @d DATETIME2(0) = '2026-08-01T05:00:00', @h DATETIME2(0) = '2026-08-09T05:00:00', @tope DATETIME2(0) = '9999-12-31';
DECLARE @lid UNIQUEIDENTIFIER, @cod VARCHAR(30), @n INT = 0;
DECLARE @motivo NVARCHAR(300) = N'Linea abierta desde el 01/08: el calendario del bloque 2 la dejaba apagada hasta el 09/08.';
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT linea_id, codigo FROM dbo.Lineas WHERE codigo IN ('L1', 'L6') ORDER BY codigo;
    OPEN c; FETCH NEXT FROM c INTO @lid, @cod;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        IF EXISTS (SELECT 1 FROM dbo.CalendarioLineas WHERE linea_id = @lid AND estado <> 'ACTIVA' AND desde < @h AND ISNULL(hasta, @tope) > @d)
        BEGIN
            EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @d, @hasta = @h, @estado = 'ACTIVA', @motivo = @motivo, @origen = 'MINADO';
            SET @n += 1;
        END
        IF EXISTS (SELECT 1 FROM dbo.CalendarioLineas WHERE linea_id = @lid AND estado <> 'ACTIVA' AND desde < @h AND ISNULL(hasta, @tope) > @d)
            THROW 50006, N'La linea sigue apagada dentro del 01/08 al 09/08.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas WHERE linea_id = @lid AND estado = 'ACTIVA' AND desde <= @d AND ISNULL(hasta, @tope) >= @h)
            THROW 50006, N'La linea no queda ACTIVA de corrido del 01/08 al 09/08.', 1;
        FETCH NEXT FROM c INTO @lid, @cod;
    END
    CLOSE c; DEALLOCATE c;
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH
PRINT '# calendario: lineas abiertas ahora=' + CAST(@n AS VARCHAR(3)) + '; L1 y L6 ACTIVA del 01/08 al 09/08';
SELECT '#   ' + l.codigo + ' ' + c.estado + ' ' + CONVERT(VARCHAR(16), c.desde, 120) + ' -> ' + ISNULL(CONVERT(VARCHAR(16), c.hasta, 120), 'sin fin')
FROM dbo.CalendarioLineas c JOIN dbo.Lineas l ON l.linea_id = c.linea_id WHERE l.codigo IN ('L1', 'L6') AND ISNULL(c.hasta, @tope) > '2026-07-20' ORDER BY l.codigo, c.desde;
SQL
echo "-- 4) calendario"; run p4_calendario.sql

# ---- 5) Revision de julio ----
echo "-- 5) revision del minado de julio (sp_vx_minado_revisar)"
Q -d $DB -Q "SET NOCOUNT ON; EXEC dbo.sp_vx_minado_revisar @Mes = '2026-07', @Silencioso = 1;" || { echo "FALLO la revision"; exit 1; }
echo "-- errores de julio por estado"
Q -d $DB -Q "SET NOCOUNT ON; SELECT e.Estado, COUNT(*) AS N FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId WHERE c.Mes = '2026-07' GROUP BY e.Estado ORDER BY e.Estado;"
AB=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId WHERE c.Mes = '2026-07' AND e.Estado = 'ABIERTO'" | tr -d '[:space:]')
echo "-- resumen"
Q -d $DB -Q "SET NOCOUNT ON;
SELECT 'lotes de julio trasladados (inicio..fin UTC)' AS Concepto, l.linea AS Linea, COUNT(*) AS Lotes, CONVERT(VARCHAR(16), MIN(l.inicio_prog), 120) AS Inicio, CONVERT(VARCHAR(16), MAX(l.fin_prog), 120) AS Fin
FROM dbo.ProduccionLotes l JOIN dbo.ProgramasMensuales p ON p.programa_id = l.programa_id AND p.mes = '2026-07-01' WHERE l.estado = 'PROGRAMADO' AND l.inicio_prog >= '2026-08-01T05:00:00' GROUP BY l.linea ORDER BY l.linea;
SELECT paro_id, estado, causa_id, CONVERT(VARCHAR(16), inicio, 120) AS inicio, ISNULL(CONVERT(VARCHAR(16), fin, 120), 'abierto') AS fin, CONVERT(VARCHAR(16), clasificado_en, 120) AS clasificado_en FROM dbo.Paros WHERE paro_id IN (69, 232, 241, 242, 246) ORDER BY paro_id;
SELECT sesion_id, toma_num, estado, asociada_nota FROM dbo.SesionesMarcha WHERE sesion_id IN (864, 865, 987) ORDER BY sesion_id;"
if [ "$AB" = "0" ]; then echo "== OK: 0 errores ABIERTOS en julio. Log: $LOG"; else echo "== ATENCION: quedan $AB errores ABIERTOS en julio (ver arriba). Log: $LOG"; Q -d $DB -Q "SET NOCOUNT ON; SELECT e.ErrorId, e.Codigo, LEFT(e.Detalle, 160) AS Detalle FROM dbo.MinadoError e JOIN dbo.MinadoFila f ON f.FilaId = e.FilaId JOIN dbo.MinadoCorrida c ON c.CorridaId = f.CorridaId WHERE c.Mes = '2026-07' AND e.Estado = 'ABIERTO' ORDER BY e.ErrorId;"; exit 3; fi
