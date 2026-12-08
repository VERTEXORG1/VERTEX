#!/bin/bash
# minado_S3_bloque2.sh  (F07 / S3 / bloque 2: calendario de lineas y programa de julio)
# Corre EN EL SERVIDOR (bash + sqlcmd) sobre VERTEX_PRUEBA, despues del bloque 1. Solo procedimientos sp_vx_*.
# Rotacion (2 lineas apagadas por programa, 15 dias cada par, hacia atras desde «L3/L5 apagadas desde el 22/11»):
#   L2/L4 apagadas 01/07-10/07, L3/L5 10/07-25/07, L1/L6 25/07-09/08. Fechas a las 00:00 de Colombia (05:00 UTC).
# Programa de julio (5 variables) cargado el 26/06 por el director de produccion, lotes de 72 h en las ventanas activas,
# capacidades por linea y formato, y 1 edicion reautenticada (sp_vx_programa_modificar) el 15/07.
# Uso: copiar este archivo y verificar_S3_bloque2.sql a /root/s3b1 ; sed -i 's/\r$//' ; nohup bash minado_S3_bloque2.sh > nohup_b2.log 2>&1 &
# Idempotente: cada paso comprueba si ya esta hecho.
set -u
D=/root/s3b1; DB=VERTEX_PRUEBA
LOG=$D/minado_b2_$(date -u +%Y%m%d_%H%M%S).log; ln -sf $LOG $D/ultimo_b2.log
exec > >(tee -a $LOG) 2>&1
P=$(cat /root/.vertex-sql-sa)
Q(){ /opt/mssql-tools18/bin/sqlcmd -C -S 127.0.0.1 -U sa -P "$P" -b -f 65001 -I -W "$@" < /dev/null; }
echo "== $(date -u +%FT%TZ) inicio minado S3 bloque 2 sobre $DB"

R=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT CAST((SELECT COUNT(*) FROM dbo.Equipos WHERE codigo='CERO-070') AS VARCHAR(2))" | tr -d '[:space:]')
[ "$R" != "1" ] && { echo "ABORTA: falta el bloque 1 (CERO-070)."; exit 2; }

cat > $D/minado_b2.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
DECLARE @dp UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'director.produccion1');
IF @dp IS NULL THROW 50404, N'Falta director.produccion1 (bloque 1).', 1;
DECLARE @mot NVARCHAR(300) = N'Rotacion de lineas por programa (minado S3)';
DECLARE @j1 DATETIME2(0) = '2026-07-01T05:00:00', @j10 DATETIME2(0) = '2026-07-10T05:00:00',
        @j25 DATETIME2(0) = '2026-07-25T05:00:00', @a9 DATETIME2(0) = '2026-08-09T05:00:00', @a1 DATETIME2(0) = '2026-08-01T05:00:00';
DECLARE @lid UNIQUEIDENTIFIER, @n INT;

-- Paso 1. Calendario de lineas (origen MINADO)
IF NOT EXISTS (SELECT 1 FROM dbo.CalendarioLineas WHERE origen = 'MINADO')
BEGIN
    SET @n = 1;
    WHILE @n <= 6
    BEGIN
        SET @lid = (SELECT linea_id FROM dbo.Lineas WHERE numero = @n);
        IF @n IN (2, 4)
        BEGIN
            EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @j1, @estado = 'APAGADA_PROGRAMA', @motivo = @mot, @origen = 'MINADO';
            EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @j10, @estado = 'ACTIVA', @motivo = @mot, @origen = 'MINADO';
        END
        ELSE
        BEGIN
            EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @j1, @estado = 'ACTIVA', @motivo = @mot, @origen = 'MINADO';
            IF @n IN (3, 5)
                EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @j10, @hasta = @j25, @estado = 'APAGADA_PROGRAMA', @motivo = @mot, @origen = 'MINADO';
            ELSE
                EXEC dbo.sp_vx_calendario_lineas_guardar @actor_id = @dp, @linea_id = @lid, @desde = @j25, @hasta = @a9, @estado = 'APAGADA_PROGRAMA', @motivo = @mot, @origen = 'MINADO';
        END
        SET @n += 1;
    END
END
PRINT 'calendario listo';

-- Paso 2. Capacidad por linea y formato (L1-L2 60x60, L3-L4 45x45, L5-L6 30x60), vigente desde 01/07
DECLARE @fmt NVARCHAR(30), @pz DECIMAL(7, 2), @ins DATETIME2(3) = '2026-06-20T15:00:00';
SET @n = 1;
WHILE @n <= 6
BEGIN
    SET @lid = (SELECT linea_id FROM dbo.Lineas WHERE numero = @n);
    SET @fmt = CASE WHEN @n <= 2 THEN N'60x60' WHEN @n <= 4 THEN N'45x45' ELSE N'30x60' END;
    SET @pz  = CASE WHEN @n <= 2 THEN 12 WHEN @n <= 4 THEN 18 ELSE 20 END;
    IF NOT EXISTS (SELECT 1 FROM dbo.CapacidadLineaFormato WHERE linea_id = @lid)
        EXEC dbo.sp_vx_capacidad_linea_formato_guardar @actor_id = @dp, @linea_id = @lid, @piezas_min = @pz, @formato = @fmt,
             @vigente_desde = '2026-07-01', @instante = @ins;
    SET @n += 1;
END
PRINT 'capacidades listas';

-- Paso 3. Programa de julio: lotes de 72 h (6 h de cambio entre lotes) en las ventanas ACTIVA de julio
IF NOT EXISTS (SELECT 1 FROM dbo.ProgramasMensuales WHERE mes = '2026-07-01')
BEGIN
    CREATE TABLE #v (linea INT, ini DATETIME2(0), fin DATETIME2(0));
    INSERT #v VALUES (1, @j1, @j25), (6, @j1, @j25), (2, @j10, @a1), (4, @j10, @a1),
                     (3, @j1, @j10), (5, @j1, @j10), (3, @j25, @a1), (5, @j25, @a1);
    CREATE TABLE #l (linea INT, ini DATETIME2(0), fin DATETIME2(0), k INT);
    DECLARE @ln INT, @vi DATETIME2(0), @vf DATETIME2(0), @li DATETIME2(0), @lf DATETIME2(0), @k INT = 0;
    DECLARE cv CURSOR LOCAL FAST_FORWARD FOR SELECT linea, ini, fin FROM #v ORDER BY linea, ini;
    OPEN cv; FETCH cv INTO @ln, @vi, @vf;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @li = DATEADD(HOUR, 6, @vi);                       -- 06:00 de Colombia
        WHILE DATEDIFF(HOUR, @li, DATEADD(HOUR, -2, @vf)) >= 24
        BEGIN
            SET @lf = DATEADD(HOUR, 72, @li);
            IF @lf > DATEADD(HOUR, -2, @vf) SET @lf = DATEADD(HOUR, -2, @vf);
            SET @k += 1;
            INSERT #l VALUES (@ln, @li, @lf, @k);
            SET @li = DATEADD(HOUR, 6, @lf);
        END
        FETCH cv INTO @ln, @vi, @vf;
    END
    CLOSE cv; DEALLOCATE cv;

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
                     * CASE WHEN l.linea <= 2 THEN 12 * 0.36 WHEN l.linea <= 4 THEN 18 * 0.2025 ELSE 20 * 0.18 END * 60 * 0.85 / 1.10, 0) AS INT) AS m2) x   -- / (1 + umbral): la duracion estimada cabe en la ventana
        ORDER BY l.linea, l.ini
        FOR JSON PATH);
    EXEC dbo.sp_vx_produccion_programa_cargar @actor_id = @dp, @filas = @filas, @confirmar = 1, @mes = '2026-07-01',
         @fecha_lanzamiento = '2026-06-26', @turnos_dia = 3, @horas_turno = 8, @rendimiento_pct = 85.00,
         @instante = '2026-06-26T17:00:00';
END
PRINT 'programa de julio listo';

-- Paso 4. Una edicion reautenticada del programa (15/07): el cliente reduce 10 % el primer lote de L1 que empieza despues del 16/07
DECLARE @pid INT = (SELECT programa_id FROM dbo.ProgramasMensuales WHERE mes = '2026-07-01');
IF NOT EXISTS (SELECT 1 FROM dbo.ProgramaMensualHistorial WHERE programa_id = @pid)
BEGIN
    DECLARE @cod VARCHAR(20), @m2 DECIMAL(14, 2), @stk DECIMAL(14, 2);
    SELECT TOP 1 @cod = codigo, @m2 = m2_programados, @stk = m2_stock FROM dbo.ProduccionLotes
    WHERE programa_id = @pid AND linea = 1 AND inicio_prog > '2026-07-16' ORDER BY inicio_prog;
    DECLARE @m2n DECIMAL(14, 2) = ROUND(@m2 * 0.90, 0);
    DECLARE @nec DECIMAL(14, 2) = @m2n - @stk;   -- necesidad + stock = programados
    DECLARE @cambios NVARCHAR(MAX) = (SELECT @cod AS codigo, @m2n AS m2_programados, @nec AS m2_necesidad FOR JSON PATH);
    EXEC dbo.sp_vx_programa_modificar @actor_id = @dp, @programa_id = @pid,
         @motivo = N'El cliente reduce el pedido: -10 % de m2 en el lote (minado S3)', @cambios = @cambios,
         @instante = '2026-07-15T15:00:00';
END
PRINT 'edicion del programa lista';
SQL

echo "== $(date -u +%FT%TZ) minado SQL"
Q -d $DB -h -1 -s"|" -i $D/minado_b2.sql | grep -v -E '^\s*$' | grep -E "listo|listas|Msg|Level|error|Error"
RC=${PIPESTATUS[0]}
echo "== $(date -u +%FT%TZ) fin minado RC=$RC"
[ "$RC" != "0" ] && { echo "FALLO en el minado (ver arriba)"; exit 1; }

# Sin verificacion aqui: verificar_S3_bloque2.sql lo corre otro agente, no el minero (regla de separacion, 08/12).
echo "== $(date -u +%FT%TZ) fin (la verificacion se corre aparte)"
