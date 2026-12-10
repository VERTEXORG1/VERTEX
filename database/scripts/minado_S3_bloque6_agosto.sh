#!/bin/bash
# minado_S3_bloque6_agosto.sh  (F07 / S3 / bloque 6, version LOCAL y solo de AGOSTO 2026: lotes, tramos, m2 por calidad, cierres con kWh, sello lote x equipo,
#                               programa de agosto y lecturas de contadores)
# Version de minado_S3_bloque6.sh (servidor, julio + agosto) para correr EN ESTE PC (Git Bash + sqlcmd con autenticacion de Windows) sobre VERTEX_PRUEBA local.
# REQUISITOS (se comprueban al inicio; si falta uno, ABORTA sin escribir): el guion 33 ya corrio (31-32 lotes de julio trasladados a agosto con
#   sp_vx_programa_modificar, calendario de L1 y L6 abierto desde el 01/08), bloques 1-4 (programa de julio, lecturas de 5 min hasta agosto) y V030-V032.
# Solo procedimientos sp_vx_* (sin INSERT/UPDATE/DELETE directos), sin compilar meses, sin reversa ni compresion:
#   sp_vx_produccion_programa_cargar (programa de AGOSTO), sp_vx_produccion_lote_accion (INICIAR, DETENER con m2, REANUDAR),
#   sp_vx_produccion_horas_confirmar, sp_vx_lotes_vencer, sp_vx_produccion_lote_cerrar (con @fin_real), sp_vx_produccion_m2_guardar,
#   sp_vx_lote_siguiente_elegir (modo SIGUE, origen MINADO), sp_vx_medidor_lectura_registrar (contadores, fuente MINADO). Actor: director.produccion1 y admin.
# Mes de Colombia: el dia D va de D 05:00 UTC a D+1 05:00 UTC. Semilla 20260701 (SHA2-256). Todo con @instante simulado: ninguna hora sale del reloj;
# si una hora queda NULL el guion lanza THROW (50003/50004/50005) y la guarda final de cada linea deshace la linea completa (50006).
# MODELO (por linea, lote a lote en orden de inicio programado; los lotes trasladados de julio van primero porque su inicio_prog es anterior):
#  - Inicio: INICIAR a la hora vigente del lote (o 10 min despues del cierre anterior) + 0-45 min; si el anterior se cerro con SIGUE, el lote ya arranco
#    en ese instante (cierre encadenado; SIGUE solo si el siguiente esta a <= 12 h del fin programado, ~70 %; el traslado no deja hueco entre lotes).
#  - ~25 % de los lotes largos (>= 60 h) se DETIENEN a las ~28-34 h y se REANUDAN 4-8 h despues (solo si caben en agosto).
#  - Fin real = fin vigente + (-8 h ... +5 h), sin pasar de 1 h antes del fin del mes; si pasa del fin vigente se sella el VENCIDO a los 10 min del fin vigente.
#    Cierre: m2 total = programados x (0,88 ... 1,01); segunda 7 %, rotura 4 %, tercera 1,5 % en 1 de cada 3 lotes; censados = digitados x (0,985 ... 1,014).
#  - Lote que no cabe en agosto (fin real > 1 h antes del fin del mes): NO se fuerza; queda EN_PROCESO («# ARRASTRADO») y la pasada de septiembre lo cierra primero.
#  - Programa de agosto (si no existe): 5 variables (lanzamiento 27/07), lotes de 72 h con 6 h de cambio en las 6 lineas, cada linea desde 6 h despues
#    del ultimo lote trasladado de julio (o 01/08 06:00 Col si no tiene) hasta el fin del mes; ~60 lotes en total con los trasladados.
#  - Contadores: LecturasMedidorEnergia fuente MINADO, semanales de agosto (dias 1-7, 8-14, 15-21, 22-28 y el resto), 6 medidores de linea y el de planta.
# (sqlcmd local no admite valores con «:» en -v: el fin del mes se calcula dentro del T-SQL a partir de MES.)
# Idempotente: cada lote se retoma por su estado; el programa de agosto y cada contador solo se crean si faltan.
# Uso:  bash database/scripts/minado_S3_bloque6_agosto.sh      (IDEMP=1: corre dos veces y compara conteos).  Log y temporales en $TEMP/vx_b6ago
# El verificador lo escribe y corre otro agente, no el minero.
set -u
DB=VERTEX_PRUEBA
BASE="${TEMP:-/tmp}"; command -v cygpath >/dev/null 2>&1 && BASE="$(cygpath -m "$BASE")"
D="$BASE/vx_b6ago"; mkdir -p "$D"; cd "$D"
LOG=$D/minado_b6ago_$(date -u +%Y%m%d_%H%M%S).log
exec > >(tee -a $LOG) 2>&1
# sqlcmd (ODBC) no acepta -i con ruta absoluta de Windows aqui: se trabaja en $D con nombres relativos
Q(){ sqlcmd -S localhost -E -C -b -f 65001 -I -W "$@" < /dev/null; }
echo "== $(date -u +%FT%TZ) inicio minado S3 bloque 6 (agosto, local) sobre $DB"

R=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT CAST((SELECT COUNT(*) FROM dbo.ProgramasMensuales WHERE mes = '2026-07-01') AS VARCHAR(4))
 + '|' + CAST((SELECT COUNT(*) FROM dbo.Usuarios WHERE username IN ('admin', 'director.produccion1')) AS VARCHAR(4))
 + '|' + CAST((SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > '2026-08-31T05:00:00' AND instante <= '2026-09-01T05:00:00') AS VARCHAR(9))
 + '|' + CAST((SELECT COUNT(*) FROM dbo.MedidoresEnergia) AS VARCHAR(4)) + '|' + CAST(ISNULL(OBJECT_ID('dbo.ProduccionLoteEquipo'), 0) AS VARCHAR(20))
 + '|' + CAST((SELECT COUNT(*) FROM dbo.ProduccionLotes l JOIN dbo.ProgramasMensuales p ON p.programa_id = l.programa_id AND p.mes = '2026-07-01' WHERE l.estado = 'PROGRAMADO' AND l.inicio_prog < '2026-08-01T05:00:00') AS VARCHAR(4))
 + '|' + CAST((SELECT COUNT(*) FROM dbo.ProduccionLotes l JOIN dbo.ProgramasMensuales p ON p.programa_id = l.programa_id AND p.mes = '2026-07-01' WHERE l.inicio_prog >= '2026-08-01T05:00:00') AS VARCHAR(4))
 + '|' + CAST((SELECT COUNT(*) FROM dbo.ProgramasMensuales WHERE mes = '2026-08-01') AS VARCHAR(4))
 + '|' + CAST((SELECT COUNT(*) FROM dbo.CalendarioLineas c JOIN dbo.Lineas ln ON ln.linea_id = c.linea_id WHERE ln.codigo IN ('L1', 'L6') AND c.estado <> 'ACTIVA' AND c.desde < '2026-09-01T05:00:00' AND ISNULL(c.hasta, '9999-12-31') > '2026-08-01T05:00:00') AS VARCHAR(4))" | tr -d '[:space:]')
IFS='|' read -r PJ US LAG NMED PLE PEND MOV PAGO CALAP <<< "$R"
{ [ "$PJ" = "1" ] && [ "$US" = "2" ] && [ "${LAG:-0}" -gt 0 ] && [ "$NMED" = "7" ] && [ "$PLE" != "0" ]; } || { echo "ABORTA: faltan el programa de julio ($PJ), los actores ($US), las lecturas de agosto ($LAG), los 7 medidores ($NMED) o la V031 (sello=$PLE)."; exit 2; }
[ "${PEND:-1}" = "0" ] || { echo "ABORTA: quedan $PEND lotes PROGRAMADO de julio sin trasladar a agosto (corre antes el guion 33)."; exit 2; }
{ [ "${MOV:-0}" -gt 0 ] || [ "${PAGO:-0}" = "1" ]; } || { echo "ABORTA: no hay lotes trasladados de julio ni programa de agosto (corre antes el guion 33)."; exit 2; }
[ "${CALAP:-1}" = "0" ] || { echo "ABORTA: L1 o L6 siguen apagadas en el calendario dentro de agosto (guion 33, paso 4)."; exit 2; }
echo "-- requisitos ok: lotes de julio trasladados a agosto=$MOV, programa de agosto existente=$PAGO"

# Expansor de sorteos H(a, b) (igual al de los bloques 3 y agosto)
cat > h.pl <<'PL'
while (<>) { s/(?<![A-Za-z0-9_.])H\(([^()]*)\)/hx($1)/ge; print; }
sub hx { my $a = shift; $a =~ s/\s*,\s*/,'|',/g; return "(CAST(HASHBYTES('SHA2_256',CONCAT(\@seed,'|',$a)) AS INT)&0x7FFFFFFF)"; }
PL

cat > cuenta.sql <<'SQL'
SET NOCOUNT ON;
SELECT 'lotes por estado: ' + ISNULL(STRING_AGG(estado + '=' + CAST(n AS VARCHAR(6)), ' '), '-') FROM (SELECT estado, COUNT(*) n FROM dbo.ProduccionLotes GROUP BY estado) q;
SELECT 'cierres=' + CAST((SELECT COUNT(*) FROM dbo.ProduccionLoteCierre) AS VARCHAR(6))
     + ' tramos=' + CAST((SELECT COUNT(*) FROM dbo.ProduccionTramos) AS VARCHAR(6))
     + ' sellados=' + CAST((SELECT COUNT(*) FROM dbo.ProduccionTramos WHERE sellado_en IS NOT NULL) AS VARCHAR(6))
     + ' con_m2=' + CAST((SELECT COUNT(*) FROM dbo.ProduccionTramoM2) AS VARCHAR(6))
     + ' tercera=' + CAST((SELECT COUNT(*) FROM dbo.ProduccionTramoM2 WHERE m2_tercera IS NOT NULL) AS VARCHAR(6))
     + ' vencidos=' + CAST((SELECT COUNT(*) FROM dbo.ProduccionLotes WHERE fin_abierto_en IS NOT NULL) AS VARCHAR(6))
     + ' fechas=' + CAST((SELECT COUNT(*) FROM dbo.ProduccionLoteFechas) AS VARCHAR(6));
SELECT 'sello lote x equipo: filas=' + CAST((SELECT COUNT(*) FROM dbo.ProduccionLoteEquipo) AS VARCHAR(8)) + ' lotes=' + CAST((SELECT COUNT(DISTINCT lote_id) FROM dbo.ProduccionLoteEquipo) AS VARCHAR(6))
     + ' meses=' + CAST((SELECT COUNT(DISTINCT mes) FROM dbo.ProduccionLoteEquipo) AS VARCHAR(6)) + ' kwh=' + CAST((SELECT CAST(ISNULL(SUM(kwh), 0) AS BIGINT) FROM dbo.ProduccionLoteEquipo) AS VARCHAR(14));
SELECT 'lotes por mes de programa: ' + ISNULL(STRING_AGG(CONVERT(VARCHAR(7), mes, 126) + '=' + CAST(n AS VARCHAR(6)), ' '), '-') FROM (SELECT p.mes, COUNT(*) n FROM dbo.ProduccionLotes l JOIN dbo.ProgramasMensuales p ON p.programa_id = l.programa_id GROUP BY p.mes) q;
SELECT 'contadores: lecturas=' + CAST((SELECT COUNT(*) FROM dbo.LecturasMedidorEnergia) AS VARCHAR(6)) + ' MINADO=' + CAST((SELECT COUNT(*) FROM dbo.LecturasMedidorEnergia WHERE fuente = 'MINADO') AS VARCHAR(6))
     + ' kwh=' + CAST((SELECT CAST(ISNULL(SUM(kwh), 0) AS BIGINT) FROM dbo.LecturasMedidorEnergia) AS VARCHAR(14));
SQL

# ---- Programa de agosto (solo si no existe) ----
cat > prog_ago.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @dp UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1');
IF @dp IS NULL THROW 50404, N'Falta director.produccion1 (bloque 1).', 1;
IF EXISTS (SELECT 1 FROM dbo.ProgramasMensuales WHERE mes = '2026-08-01') BEGIN PRINT '# programa de agosto ya existia'; RETURN; END
DECLARE @a1 DATETIME2(0) = '2026-08-01T05:00:00', @s1 DATETIME2(0) = '2026-09-01T05:00:00';
CREATE TABLE #l (linea INT, ini DATETIME2(0), fin DATETIME2(0), k INT);
DECLARE @ln INT = 1, @li DATETIME2(0), @lf DATETIME2(0), @k INT = 1;
WHILE @ln <= 6
BEGIN
    -- Cada linea arranca 6 h despues del ultimo lote trasladado de julio (ya PROGRAMADO en agosto); sin trasladados, 06:00 de Colombia
    SET @li = ISNULL((SELECT DATEADD(HOUR, 6, MAX(x.fin_prog)) FROM dbo.ProduccionLotes x
                      WHERE x.linea = @ln AND x.estado = 'PROGRAMADO' AND x.inicio_prog >= @a1
                        AND x.programa_id IN (SELECT programa_id FROM dbo.ProgramasMensuales WHERE mes < '2026-08-01')), DATEADD(HOUR, 6, @a1));
    WHILE DATEDIFF(HOUR, @li, DATEADD(HOUR, -2, @s1)) >= 24
    BEGIN
        SET @lf = DATEADD(HOUR, 72, @li);
        IF @lf > DATEADD(HOUR, -2, @s1) SET @lf = DATEADD(HOUR, -2, @s1);
        SET @k += 1;
        INSERT #l VALUES (@ln, @li, @lf, @k);
        SET @li = DATEADD(HOUR, 6, @lf);
    END
    SET @ln += 1;
END
DECLARE @filas NVARCHAR(MAX) = (
    SELECT ROW_NUMBER() OVER (ORDER BY l.linea, l.ini) AS fila,
           CASE l.k % 4 WHEN 0 THEN N'Diamante' WHEN 1 THEN N'Granito' WHEN 2 THEN N'Marmol' ELSE N'Pizarra' END AS producto,
           CASE WHEN l.linea <= 2 THEN N'60x60' WHEN l.linea <= 4 THEN N'45x45' ELSE N'30x60' END AS formato,
           CAST(l.linea AS NVARCHAR(2)) AS linea,
           FORMAT(DATEADD(HOUR, -5, l.ini), 'dd/MM/yyyy HH:mm') AS inicio,
           FORMAT(DATEADD(HOUR, -5, l.fin), 'dd/MM/yyyy HH:mm') AS fin,
           CAST(x.m2 AS NVARCHAR(20)) AS m2,
           CAST(CAST(ROUND(x.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_necesidad,
           CAST(x.m2 - CAST(ROUND(x.m2 * 0.95, 0) AS INT) AS NVARCHAR(20)) AS m2_stock,
           N'10' AS umbral_pct
    FROM #l l
    CROSS APPLY (SELECT CAST(ROUND(DATEDIFF(HOUR, l.ini, l.fin)
                 * CASE WHEN l.linea <= 2 THEN 12 * 0.36 WHEN l.linea <= 4 THEN 18 * 0.2025 ELSE 20 * 0.18 END * 60 * 0.85 / 1.10, 0) AS INT) AS m2) x
    ORDER BY l.linea, l.ini
    FOR JSON PATH);
EXEC dbo.sp_vx_produccion_programa_cargar @actor_id = @dp, @filas = @filas, @confirmar = 1, @mes = '2026-08-01',
     @fecha_lanzamiento = '2026-07-27', @turnos_dia = 3, @horas_turno = 8, @rendimiento_pct = 85.00, @instante = '2026-07-27T17:00:00';
DECLARE @nl INT = (SELECT COUNT(*) FROM #l);
PRINT '# programa de agosto cargado: ' + CAST(@nl AS VARCHAR(5)) + ' lotes';
SQL

# ---- Lotes de una linea y un mes ($(LINEA), $(MES) = primer dia, $(MESFIN) = fin del mes en UTC) ----
cat > lote_linea.src.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
DECLARE @lin INT = $(LINEA), @mes DATE = '$(MES)';
DECLARE @mesfin DATETIME2(0) = DATEADD(HOUR, 5, CAST(DATEADD(MONTH, 1, @mes) AS DATETIME2(0)));
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1');
DECLARE @pid INT = (SELECT programa_id FROM dbo.ProgramasMensuales WHERE mes = @mes);
IF @a IS NULL OR @pid IS NULL THROW 50404, N'Falta el director de produccion o el programa del mes.', 1;
-- [revision del orquestador 09/12] Toda la linea-mes va en UNA transaccion: si algo falla (o una hora cae fuera del mes) se deshace entera.
BEGIN TRAN;
CREATE TABLE #lt (n INT IDENTITY(1, 1) PRIMARY KEY, lote_id INT NOT NULL, codigo VARCHAR(20) NOT NULL, inicio_prog DATETIME2(0) NOT NULL, fin_prog DATETIME2(0) NOT NULL);
INSERT #lt (lote_id, codigo, inicio_prog, fin_prog) SELECT lote_id, codigo, inicio_prog, fin_prog FROM dbo.ProduccionLotes WHERE linea = @lin AND (programa_id = @pid OR (programa_id IN (SELECT programa_id FROM dbo.ProgramasMensuales WHERE mes < @mes) AND estado IN ('PROGRAMADO', 'EN_PROCESO', 'DETENIDO'))) ORDER BY inicio_prog, lote_id;
DECLARE @max INT = (SELECT COUNT(*) FROM #lt), @n INT = 1, @cerrados INT = 0, @venc INT = 0, @pausas INT = 0, @sigue INT = 0;
DECLARE @prev_fin DATETIME2(3) = (SELECT MAX(fin_real) FROM dbo.ProduccionLotes WHERE linea = @lin AND estado = 'TERMINADO' AND (programa_id <> @pid OR programa_id IS NULL));
DECLARE @sello TABLE (confirmadas INT, sellados INT, ocupado BIT);
DECLARE @lid INT, @cod VARCHAR(20), @ipg DATETIME2(0), @fpg DATETIME2(0), @estado VARCHAR(12), @ivig DATETIME2(3), @fvig DATETIME2(3), @ireal DATETIME2(3),
        @m2p DECIMAL(14, 2), @dur DECIMAL(7, 2), @hh INT, @t0 DATETIME2(3), @tp DATETIME2(3), @trp DATETIME2(3), @fin DATETIME2(3), @ahora DATETIME2(3), @nt INT,
        @tot DECIMAL(14, 2), @terc DECIMAL(14, 2), @seg DECIMAL(14, 2), @prim DECIMAL(14, 2), @rot DECIMAL(14, 2), @f DECIMAL(5, 3),
        @p1 DECIMAL(14, 2), @s1 DECIMAL(14, 2), @r1 DECIMAL(14, 2), @t1 DECIMAL(14, 2), @ult_ini DATETIME2(3), @tid INT, @ult_clic DATETIME2(3),
        @sigue_ok BIT, @sig_ipg DATETIME2(0), @pausa BIT, @ci DATETIME2(3), @mes5 DATETIME2(3) = DATEADD(HOUR, 5, CAST(@mes AS DATETIME2(0))), @arr INT = 0;
WHILE @n <= @max
BEGIN
    SELECT @lid = lote_id, @cod = codigo, @ipg = inicio_prog, @fpg = fin_prog FROM #lt WHERE n = @n;
    IF EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre WHERE lote_id = @lid)
    BEGIN
        SELECT @prev_fin = ISNULL(fin_real, @prev_fin) FROM dbo.ProduccionLotes WHERE lote_id = @lid;
        SET @cerrados += 1; SET @n += 1; CONTINUE;
    END
    SELECT @estado = estado, @ivig = ISNULL(inicio_vigente, inicio_prog), @ireal = inicio_real, @m2p = m2_programados, @dur = ISNULL(duracion_estimada_h, DATEDIFF(HOUR, inicio_prog, fin_prog))
    FROM dbo.ProduccionLotes WHERE lote_id = @lid;
    IF @estado IN ('CANCELADO') BEGIN SET @n += 1; CONTINUE; END
    SET @hh = H(@cod, 1);
    SET @pausa = CASE WHEN @hh % 4 = 0 AND @dur >= 60 THEN 1 ELSE 0 END;

    -- 1) Inicio (si no lo dejo ya el cierre encadenado del lote anterior)
    IF @estado = 'PROGRAMADO'
    BEGIN
        SET @t0 = DATEADD(MINUTE, H(@cod, 2) % 46, CASE WHEN @prev_fin IS NOT NULL AND DATEADD(MINUTE, 10, @prev_fin) > @ivig THEN DATEADD(MINUTE, 10, @prev_fin) ELSE @ivig END);
        EXEC dbo.sp_vx_produccion_lote_accion @actor_id = @a, @lote_id = @lid, @accion = 'INICIAR', @nota = N'Inicio del lote segun programa (minado S3 produccion).', @instante = @t0;
        SET @ci = DATEADD(MINUTE, 20, @t0); DELETE @sello; INSERT @sello EXEC dbo.sp_vx_produccion_horas_confirmar @instante = @ci;
        SELECT @estado = estado, @ireal = inicio_real FROM dbo.ProduccionLotes WHERE lote_id = @lid;
    END

    -- m2 del lote (determinista): total, calidades y parte del tramo 1 si hay pausa
    SET @tot = ROUND(@m2p * (0.88 + ((@hh / 13) % 14) / 100.0), 2);
    SET @terc = CASE WHEN @hh % 3 = 0 THEN ROUND(@tot * 0.015, 2) END;
    SET @seg = ROUND(@tot * 0.07, 2);
    SET @prim = ROUND(@tot - @seg - ISNULL(@terc, 0), 2);
    SET @rot = ROUND(@tot * 0.04, 2);
    SET @f = 0.35 + ((@hh / 19) % 20) / 100.0;
    SET @p1 = ROUND(@prim * @f, 2); SET @s1 = ROUND(@seg * @f, 2); SET @r1 = ROUND(@rot * @f, 2); SET @t1 = CASE WHEN @terc IS NOT NULL THEN ROUND(@terc * @f, 2) END;

    -- 2) Pausa y reanudacion (lotes largos, ~25 %)
    SELECT @nt = COUNT(*) FROM dbo.ProduccionTramos WHERE lote_id = @lid;
    IF @pausa = 1 AND @estado = 'EN_PROCESO' AND @nt = 1
    BEGIN
        SELECT @ireal = ISNULL(@ireal, (SELECT inicio_real FROM dbo.ProduccionTramos WHERE lote_id = @lid AND numero = 1));
        IF @ireal IS NULL THROW 50003, N'El lote no tiene hora real de inicio para programar la pausa.', 1;
        SET @tp = DATEADD(MINUTE, ((@hh / 7) % 7) * 60 + (@hh / 3) % 60, DATEADD(HOUR, 28, @ireal));
        IF @tp IS NOT NULL AND DATEADD(HOUR, 12, @tp) < @mesfin   -- la pausa y su reanudacion caben en el mes; si no, el lote sigue sin pausa
        BEGIN
            EXEC dbo.sp_vx_produccion_lote_accion @actor_id = @a, @lote_id = @lid, @accion = 'DETENER', @nota = N'Parada del lote para cambio de esmalte y limpieza (minado S3).',
                 @m2_primera = @p1, @m2_segunda = @s1, @m2_rotura = @r1, @m2_tercera = @t1, @instante = @tp;
            SET @ci = DATEADD(MINUTE, 20, @tp); DELETE @sello; INSERT @sello EXEC dbo.sp_vx_produccion_horas_confirmar @instante = @ci;
            SET @estado = 'DETENIDO'; SET @pausas += 1;
        END
    END
    IF @estado = 'DETENIDO'
    BEGIN
        SELECT TOP (1) @ult_clic = cierre_clic FROM dbo.ProduccionTramos WHERE lote_id = @lid ORDER BY numero DESC;
        IF @ult_clic IS NULL THROW 50005, N'Tramo detenido sin hora de cierre: no se reanuda con la hora del servidor.', 1;
        SET @trp = DATEADD(MINUTE, 240 + (@hh / 11) % 5 * 60 + (@hh / 5) % 60, @ult_clic);
        EXEC dbo.sp_vx_produccion_lote_accion @actor_id = @a, @lote_id = @lid, @accion = 'REANUDAR', @nota = N'Se reanuda el lote tras la parada (minado S3).', @instante = @trp;
        SET @ci = DATEADD(MINUTE, 20, @trp); DELETE @sello; INSERT @sello EXEC dbo.sp_vx_produccion_horas_confirmar @instante = @ci;
        SET @estado = 'EN_PROCESO';
    END

    -- 3) Cierre con hora real (+ vencido, m2 del ultimo tramo, sello lote x equipo dentro de lote_cerrar)
    IF @estado = 'EN_PROCESO'
    BEGIN
        SELECT @fvig = COALESCE(fin_vigente, fin_prog), @ireal = inicio_real FROM dbo.ProduccionLotes WHERE lote_id = @lid;
        SELECT TOP (1) @tid = tramo_id, @ult_ini = inicio_real FROM dbo.ProduccionTramos WHERE lote_id = @lid ORDER BY numero DESC;
        SET @fin = DATEADD(MINUTE, ((@hh / 17) % 14 - 8) * 60 + (@hh / 5) % 60, @fvig);
        IF @fin < DATEADD(HOUR, 6, @ult_ini) SET @fin = DATEADD(HOUR, 6, @ult_ini);
        IF @fin < DATEADD(HOUR, 1 + @hh % 20, @mes5) SET @fin = DATEADD(HOUR, 1 + @hh % 20, @mes5);   -- lote arrastrado del mes anterior: cierra dentro de este mes
        IF @ult_ini IS NULL OR @ult_ini > DATEADD(HOUR, 12, @mesfin) THROW 50004, N'Tramo abierto sin hora real valida.', 1;
        IF @fin > DATEADD(HOUR, -1, @mesfin)
        BEGIN   -- no cabe en el mes: sigue EN_PROCESO y cruza al mes siguiente (empalme); las lineas no avanzan mas en este mes
            PRINT '# ARRASTRADO ' + @cod + ' queda ' + @estado + ' al cierre del mes (fin real estimado ' + CONVERT(VARCHAR(16), @fin, 126) + ')';
            SET @arr += 1; SET @n = @max + 1; CONTINUE;
        END
        SET @ahora = DATEADD(MINUTE, 5, @fin);
        IF @fin > @fvig AND EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = @lid AND fin_abierto_en IS NULL)
        BEGIN
            DECLARE @iv DATETIME2(3) = DATEADD(MINUTE, 10, @fvig);
            EXEC dbo.sp_vx_lotes_vencer @instante = @iv;
            SET @venc += 1;
        END
        DECLARE @cp DECIMAL(12, 2) = ROUND(@prim * (0.985 + (@hh % 30) / 1000.0), 2), @cs DECIMAL(12, 2) = ROUND(@seg * (0.985 + (@hh % 30) / 1000.0), 2),
                @cr DECIMAL(12, 2) = ROUND(@rot * (0.985 + (@hh % 30) / 1000.0), 2), @ct DECIMAL(12, 2) = CASE WHEN @terc IS NOT NULL THEN ROUND(@terc * (0.985 + (@hh % 30) / 1000.0), 2) END;
        EXEC dbo.sp_vx_produccion_lote_cerrar @actor_id = @a, @lote_id = @lid, @m2_censado_primera = @cp, @m2_censado_segunda = @cs, @m2_censado_rotura = @cr, @m2_censado_tercera = @ct,
             @nota = N'Cierre del lote con m2 censados (minado S3 produccion).', @m2_digitado_primera = @prim, @m2_digitado_segunda = @seg, @m2_digitado_rotura = @rot, @m2_digitado_tercera = @terc,
             @instante = @ahora, @fin_real = @fin;
        -- m2 del ultimo tramo: lo digitado menos lo anotado en el tramo 1 (si hubo pausa)
        IF NOT EXISTS (SELECT 1 FROM dbo.ProduccionTramoM2 WHERE tramo_id = @tid)
        BEGIN
            DECLARE @np DECIMAL(14, 2) = CASE WHEN @nt >= 2 OR EXISTS (SELECT 1 FROM dbo.ProduccionTramos WHERE lote_id = @lid AND tramo_id <> @tid) THEN @p1 ELSE 0 END,
                    @ns DECIMAL(14, 2) = CASE WHEN @nt >= 2 OR EXISTS (SELECT 1 FROM dbo.ProduccionTramos WHERE lote_id = @lid AND tramo_id <> @tid) THEN @s1 ELSE 0 END,
                    @nr DECIMAL(14, 2) = CASE WHEN @nt >= 2 OR EXISTS (SELECT 1 FROM dbo.ProduccionTramos WHERE lote_id = @lid AND tramo_id <> @tid) THEN @r1 ELSE 0 END,
                    @nq DECIMAL(14, 2) = CASE WHEN @terc IS NULL THEN NULL WHEN EXISTS (SELECT 1 FROM dbo.ProduccionTramos WHERE lote_id = @lid AND tramo_id <> @tid) THEN @t1 ELSE 0 END;
            DECLARE @gp DECIMAL(12, 2) = @prim - @np, @gs DECIMAL(12, 2) = @seg - @ns, @gr DECIMAL(12, 2) = @rot - @nr, @gt DECIMAL(12, 2) = CASE WHEN @terc IS NULL THEN NULL ELSE @terc - @nq END;
            EXEC dbo.sp_vx_produccion_m2_guardar @actor_id = @a, @tramo_id = @tid, @m2_primera = @gp, @m2_segunda = @gs, @m2_rotura = @gr,
                 @nota = N'm2 del ultimo tramo al cerrar el lote (minado S3).', @m2_tercera = @gt;
        END
        SET @prev_fin = @fin; SET @cerrados += 1;

        -- 4) Cierre encadenado: el siguiente lote del programa arranca en ese mismo instante (solo dentro de la misma ventana, ~70 %)
        SET @sig_ipg = (SELECT inicio_prog FROM #lt WHERE n = @n + 1);
        SET @sigue_ok = CASE WHEN @sig_ipg IS NOT NULL AND DATEDIFF(HOUR, @fpg, @sig_ipg) <= 12 AND (@hh / 3) % 10 < 7 THEN 1 ELSE 0 END;
        IF @sigue_ok = 1 AND EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE lote_id = (SELECT lote_id FROM #lt WHERE n = @n + 1) AND estado = 'PROGRAMADO')
        BEGIN
            EXEC dbo.sp_vx_lote_siguiente_elegir @actor_id = @a, @lote_cerrado_id = @lid, @modo = 'SIGUE', @motivo = N'Sigue el lote del programa (minado S3).',
                 @instante = @ahora, @origen = 'MINADO';
            SET @sigue += 1;
            SET @ci = DATEADD(MINUTE, 20, @ahora); DELETE @sello; INSERT @sello EXEC dbo.sp_vx_produccion_horas_confirmar @instante = @ci;
        END
    END
    SET @n += 1;
END
-- Guarda: ninguna hora de la linea puede quedar despues del fin del mes (ni la hora real del servidor). Si pasa, se deshace todo.
IF EXISTS (SELECT 1 FROM dbo.ProduccionTramos t JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id WHERE l.linea = @lin
             AND (t.inicio_clic >= @mesfin OR t.cierre_clic >= @mesfin OR t.sellado_en >= @mesfin OR t.inicio_real >= @mesfin OR t.fin_real >= @mesfin))
   OR EXISTS (SELECT 1 FROM dbo.ProduccionLoteFechas f JOIN dbo.ProduccionLotes l ON l.lote_id = f.lote_id WHERE l.linea = @lin AND (f.cambiado_en >= @mesfin OR f.despues >= @mesfin AND f.campo IN ('FIN_ABIERTO', 'FIN_REAL', 'INICIO_REAL')))
   OR EXISTS (SELECT 1 FROM dbo.ProduccionLoteCierre c JOIN dbo.ProduccionLotes l ON l.lote_id = c.lote_id WHERE l.linea = @lin AND c.cerrado_en >= @mesfin)
   OR EXISTS (SELECT 1 FROM dbo.ProduccionLoteEquipo e JOIN dbo.ProduccionLotes l ON l.lote_id = e.lote_id WHERE l.linea = @lin AND e.sellado_en >= @mesfin)
   OR EXISTS (SELECT 1 FROM dbo.ProduccionLotes WHERE linea = @lin AND (fin_abierto_en >= @mesfin OR fin_real >= @mesfin))
   -- horas NULL o antes del mes en los lotes de agosto (inicio_prog >= 01/08 05:00 UTC): se deshace todo
   OR EXISTS (SELECT 1 FROM dbo.ProduccionTramos t JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id
              WHERE l.linea = @lin AND l.inicio_prog >= @mes5 AND (t.inicio_real IS NULL OR t.inicio_real < @mes5 OR t.inicio_clic < @mes5))
   OR EXISTS (SELECT 1 FROM dbo.ProduccionLotes l WHERE l.linea = @lin AND l.inicio_prog >= @mes5 AND l.estado = 'TERMINADO'
              AND (l.inicio_real IS NULL OR l.fin_real IS NULL OR l.inicio_real < @mes5 OR l.fin_real < @mes5))
BEGIN
    ROLLBACK;
    THROW 50006, N'Hora fuera del mes en la linea: se deshizo la linea completa.', 1;
END
COMMIT;
PRINT '# linea ' + CAST(@lin AS VARCHAR(2)) + ' mes ' + CONVERT(VARCHAR(7), @mes, 126) + ': lotes=' + CAST(@max AS VARCHAR(4)) + ' cerrados=' + CAST(@cerrados AS VARCHAR(4))
    + ' pausas_ahora=' + CAST(@pausas AS VARCHAR(4)) + ' vencidos_ahora=' + CAST(@venc AS VARCHAR(4)) + ' sigue_ahora=' + CAST(@sigue AS VARCHAR(4)) + ' arrastrados=' + CAST(@arr AS VARCHAR(4));
SQL
perl h.pl < lote_linea.src.sql > lote_linea.sql

# ---- Contadores semanales (idempotente: solo las lecturas que faltan) ----
cat > contadores.src.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
IF @a IS NULL THROW 50404, N'Falta el administrador.', 1;
-- (solo agosto) kWh de inversores por linea y dia de Colombia (ventana (t0, t1], el dia D = D 05:00 UTC a D+1 05:00 UTC)
CREATE TABLE #dia (linea_id UNIQUEIDENTIFIER NOT NULL, dia DATE NOT NULL, wh BIGINT NOT NULL, PRIMARY KEY (linea_id, dia));
INSERT #dia SELECT c.linea_id, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE), SUM(CAST(l.energia_wh AS BIGINT))
FROM dbo.LecturasInversor5min l JOIN dbo.Tomas t ON t.toma_num = l.toma_num JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
GROUP BY c.linea_id, CAST(DATEADD(SECOND, -1, DATEADD(HOUR, -5, l.instante)) AS DATE);
CREATE TABLE #sem (d DATE NOT NULL PRIMARY KEY, h DATE NOT NULL);
INSERT #sem VALUES ('2026-08-01', '2026-08-08'), ('2026-08-08', '2026-08-15'), ('2026-08-15', '2026-08-22'), ('2026-08-22', '2026-08-29'), ('2026-08-29', '2026-09-01');
IF NOT EXISTS (SELECT 1 FROM #dia WHERE dia >= '2026-08-01') THROW 50002, N'No hay lecturas de agosto para calcular los contadores.', 1;
-- Contador de cada linea = kWh de inversores / cobertura (0,60-0,74 por linea + ruido semanal de +-3 %)
CREATE TABLE #c (medidor_id INT NOT NULL, d DATE NOT NULL, h DATE NOT NULL, kwh DECIMAL(12, 1) NOT NULL, PRIMARY KEY (medidor_id, d));
INSERT #c (medidor_id, d, h, kwh)
SELECT m.medidor_id, s.d, s.h,
       ROUND(ISNULL((SELECT SUM(x.wh) FROM #dia x WHERE x.linea_id = m.linea_id AND x.dia >= s.d AND x.dia < s.h), 0) / 1000.0
             / ((0.60 + (H(m.codigo, 7) % 15) / 100.0) + ((H(m.codigo, s.d) % 61) - 30) / 1000.0), 1)
FROM dbo.MedidoresEnergia m CROSS JOIN #sem s WHERE m.alcance = 'LINEA' AND m.activo = 1;
INSERT #c (medidor_id, d, h, kwh)
SELECT m.medidor_id, s.d, s.h, ROUND((SELECT SUM(c.kwh) FROM #c c WHERE c.d = s.d AND c.medidor_id <> m.medidor_id) * (1.08 + (H(m.codigo, s.d) % 9) / 100.0), 1)
FROM dbo.MedidoresEnergia m CROSS JOIN #sem s WHERE m.alcance = 'PLANTA' AND m.activo = 1;
DECLARE @mid INT, @d DATE, @h DATE, @kwh DECIMAL(12, 1), @n INT = 0;
DECLARE cc CURSOR LOCAL FAST_FORWARD FOR SELECT medidor_id, d, h, kwh FROM #c ORDER BY medidor_id, d;
OPEN cc; FETCH cc INTO @mid, @d, @h, @kwh;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dbo.LecturasMedidorEnergia WHERE medidor_id = @mid AND periodo_desde = @d)
    BEGIN
        EXEC dbo.sp_vx_medidor_lectura_registrar @actor_id = @a, @medidor_id = @mid, @periodo_desde = @d, @periodo_hasta = @h, @kwh = @kwh, @fuente = 'MINADO',
             @motivo = N'Lectura semanal del contador (supuesto de demo, minado S3).';
        SET @n += 1;
    END
    FETCH cc INTO @mid, @d, @h, @kwh;
END
CLOSE cc; DEALLOCATE cc;
PRINT '# lecturas de contadores registradas ahora=' + CAST(@n AS VARCHAR(5));
SQL
perl h.pl < contadores.src.sql > contadores.sql


cat > resumen.sql <<'SQL'
SET NOCOUNT ON;
SELECT 'agosto por linea y estado' AS Concepto, l.linea AS Linea, l.estado AS Estado, COUNT(*) AS Lotes,
       CONVERT(VARCHAR(16), MIN(l.inicio_prog), 120) AS PrimerInicioProg, CONVERT(VARCHAR(16), MAX(l.fin_prog), 120) AS UltimoFinProg
FROM dbo.ProduccionLotes l WHERE l.inicio_prog >= '2026-08-01T05:00:00' GROUP BY l.linea, l.estado ORDER BY l.linea, l.estado;
SELECT 'lotes de agosto por estado' AS Concepto, l.estado AS Estado, COUNT(*) AS Lotes,
       SUM(CASE WHEN p.mes = '2026-07-01' THEN 1 ELSE 0 END) AS TrasladadosDeJulio
FROM dbo.ProduccionLotes l JOIN dbo.ProgramasMensuales p ON p.programa_id = l.programa_id WHERE l.inicio_prog >= '2026-08-01T05:00:00' GROUP BY l.estado ORDER BY l.estado;
SELECT 'contadores agosto' AS Concepto, COUNT(*) AS Lecturas, SUM(CASE WHEN fuente = 'MINADO' THEN 1 ELSE 0 END) AS Minado, CAST(ISNULL(SUM(kwh), 0) AS BIGINT) AS Kwh,
       CONVERT(VARCHAR(10), MIN(periodo_desde), 120) AS Desde, CONVERT(VARCHAR(10), MAX(periodo_hasta), 120) AS Hasta
FROM dbo.LecturasMedidorEnergia WHERE periodo_desde >= '2026-08-01';
SQL

corre(){
  echo "== $(date -u +%FT%TZ) programa de agosto"
  Q -d $DB -h -1 -i prog_ago.sql > prog_ago.out 2>&1; rc=$?
  grep -E '^#|Msg |Level ' prog_ago.out | cut -c1-260
  [ "$rc" != "0" ] && { echo "FALLO al cargar el programa de agosto (rc=$rc)"; tail -5 prog_ago.out | cut -c1-300; exit 1; }
  echo "== $(date -u +%FT%TZ) agosto: lotes por linea"
  for l in 1 2 3 4 5 6; do
    Q -d $DB -h -1 -s"|" -v LINEA=$l MES=2026-08-01 -i lote_linea.sql > ago_$l.out 2>&1; rc=$?
    grep -E '^#|Msg |Level ' ago_$l.out | cut -c1-260
    [ "$rc" != "0" ] && { echo "FALLO agosto linea $l (rc=$rc)"; tail -5 ago_$l.out | cut -c1-300; exit 1; }
  done
  echo "== $(date -u +%FT%TZ) contadores"
  Q -d $DB -h -1 -i contadores.sql > contadores.out 2>&1; rc=$?
  grep -E '^#|Msg |Level ' contadores.out | cut -c1-260
  [ "$rc" != "0" ] && { echo "FALLO en contadores (rc=$rc)"; tail -5 contadores.out | cut -c1-300; exit 1; }
}
corre
echo "-- conteos"; Q -d $DB -h -1 -i cuenta.sql | grep -v -E '^\s*$'
echo "-- resumen de agosto"; Q -d $DB -i resumen.sql
if [ "${IDEMP:-0}" = "1" ]; then
  A=$(Q -d $DB -h -1 -i cuenta.sql | tr '\n' ' ')
  echo "== idempotencia: segunda corrida completa"
  corre > idemp.out 2>&1
  B=$(Q -d $DB -h -1 -i cuenta.sql | tr '\n' ' ')
  [ "$A" = "$B" ] && echo "OK idempotencia" || echo "FALLO idempotencia: antes [$A] despues [$B]"
fi
# [V034, dec. 113] Corte de produccion por mes (sp_vx_produccion_corte_mes): julio y agosto, exacto a las 05:00 UTC del dia 1; agosto con
# @instante = fin de agosto (los lotes arrastrados cuentan hasta el corte). Re-ejecutable; solo si la V034 esta instalada.
if [ "$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.procedures WHERE name = N'sp_vx_produccion_corte_mes'" | tr -d '[:space:]')" = "1" ]; then
  cat > corte_mes.sql <<'SQL'
SET NOCOUNT ON;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-07-01', @instante = '2026-08-01T05:00:00', @devolver = 0;
EXEC dbo.sp_vx_produccion_corte_mes @mes = '2026-08-01', @instante = '2026-09-01T05:00:00', @devolver = 0;
SELECT ln.codigo AS linea, l.codigo AS lote, lm.estado_lote AS estado, lm.desde, lm.hasta, lm.horas, lm.m2, lm.kwh, lm.equipos, lm.costo_energia AS costo
FROM dbo.ProduccionLoteMes lm JOIN dbo.ProduccionLotes l ON l.lote_id = lm.lote_id LEFT JOIN dbo.Lineas ln ON ln.linea_id = l.linea_id
WHERE lm.mes = '2026-08-01' ORDER BY ln.codigo, lm.desde;
SQL
  echo "-- corte de produccion de julio y agosto; resumen del corte de agosto (linea, lote, desde, hasta, m2, kWh, equipos, costo)"
  Q -d $DB -i corte_mes.sql
else
  echo "-- (V034 no instalada: se omite el corte de produccion por mes; corre scripts/34_aplicar_V034.sh)"
fi
echo "== $(date -u +%FT%TZ) fin minado bloque 6 agosto (la verificacion se corre aparte)"
