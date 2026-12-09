#!/bin/bash
# minado_S3_bloque1b.sh · S3 · bloque 1b (tras la V031, dec. 111). Corre EN EL SERVIDOR (bash + sqlcmd) sobre VERTEX_PRUEBA.
# Requisitos: bloque 1 minado y V031 + sus R__ aplicados (no reaplica ningun R__: los de /root/s3b1 son anteriores a la V031).
# Solo procedimientos sp_vx_*; sin INSERT/UPDATE directos. Idempotente: una segunda corrida no cambia nada.
#   1) TramosLinea.activo como el boceto C3: activos L1 20, L2 18, L3 16, L4 20, L5 14, L6 18 (106); inactivos los finales (14).
#   2) Puntos que faltan: el tramo Tnn ocupa la caja Cxx = ceil(nn/2) de su linea (la mas cercana por posicion), punto 3 (nn impar)
#      o 4 (nn par); guardamotor 1,6-2,5 A (motor de traccion 2,5 A). Una caja admite hasta 8 puntos.
#   3) Los 120 inversores de tramo (GA500-LxTnn) en su punto desde 2026-07-01 00:00 UTC, con su equipo MT-nnn y motor M-MT-nnn
#      (TomaInversorHistorial), tambien los de tramos inactivos.
# Uso: mkdir -p /root/s3b1b ; copiar este archivo ; sed -i 's/\r$//' /root/s3b1b/*.sh ; bash /root/s3b1b/minado_S3_bloque1b.sh
set -u
D=/root/s3b1b; DB=VERTEX_PRUEBA; mkdir -p $D
LOG=$D/minado_$(date -u +%Y%m%d_%H%M%S).log; ln -sf $LOG $D/ultimo.log
exec > >(tee -a $LOG) 2>&1
P=$(cat /root/.vertex-sql-sa)
Q(){ /opt/mssql-tools18/bin/sqlcmd -C -S 127.0.0.1 -U sa -P "$P" -b -f 65001 -I -W "$@" < /dev/null; }

cat > $D/minado.sql <<'SQL'
SET NOCOUNT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'ProduccionLoteEquipo') THROW 50000, N'Falta la V031.', 1;
IF (SELECT COUNT(*) FROM dbo.Equipos WHERE codigo LIKE 'MT-%') <> 120 THROW 50000, N'Falta el bloque 1 (120 equipos de tramo).', 1;
DECLARE @a UNIQUEIDENTIFIER = 'A3B10000-0000-4000-8000-000000000001';
DECLARE @d0 DATETIME2(3) = '2026-07-01T00:00:00';
DECLARE @mot NVARCHAR(300) = N'Minado S3 bloque 1b tras la V031 (demo supuesto)';
DECLARE @act TABLE (l INT PRIMARY KEY, n INT);
INSERT @act VALUES (1, 20), (2, 18), (3, 16), (4, 20), (5, 14), (6, 18);

DECLARE @l INT, @t INT, @i INT, @lc VARCHAR(2), @tc VARCHAR(4), @caja VARCHAR(8), @toma TINYINT, @cod VARCHAR(30), @mc VARCHAR(30),
        @serie VARCHAR(50), @on BIT, @cA INT = 0, @cT INT = 0, @cI INT = 0;
DECLARE @r TABLE (caja VARCHAR(8), numero TINYINT, activa BIT, cambio BIT);
SET @l = 1;
WHILE @l <= 6
BEGIN
    SET @lc = 'L' + CAST(@l AS VARCHAR(1)); SET @t = 1;
    WHILE @t <= 20
    BEGIN
        SET @tc = 'T' + RIGHT('00' + CAST(@t AS VARCHAR(2)), 2);
        SET @i = (@l - 1) * 20 + @t;
        SET @cod = 'MT-' + RIGHT('000' + CAST(@i AS VARCHAR(3)), 3); SET @mc = 'M-' + @cod; SET @serie = 'GA500-' + @lc + @tc;
        SET @caja = @lc + '-C' + RIGHT('00' + CAST((@t + 1) / 2 AS VARCHAR(2)), 2);
        SET @toma = CASE WHEN @t % 2 = 1 THEN 3 ELSE 4 END;
        -- 1) activo
        SET @on = CASE WHEN @t <= (SELECT n FROM @act WHERE l = @l) THEN 1 ELSE 0 END;
        IF EXISTS (SELECT 1 FROM dbo.TramosLinea tl JOIN dbo.Lineas li ON li.linea_id = tl.linea_id WHERE li.codigo = @lc AND tl.codigo = @tc AND tl.activo <> @on)
        BEGIN
            EXEC dbo.sp_vx_tramo_guardar @actor_id = @a, @linea_codigo = @lc, @codigo = @tc, @activo = @on, @motivo = @mot;
            SET @cA += 1;
        END
        -- 2) punto de la caja
        IF NOT EXISTS (SELECT 1 FROM dbo.Tomas tm JOIN dbo.CajasInversores c ON c.caja_id = tm.caja_id WHERE c.codigo = @caja AND tm.numero = @toma AND tm.activa = 1)
        BEGIN
            INSERT @r EXEC dbo.sp_vx_toma_configurar @actor_id = @a, @caja_codigo = @caja, @accion = 'AGREGAR', @numero = @toma, @motivo = @mot,
                @guardamotor = N'Guardamotor 1,6-2,5 A';
            SET @cT += 1;
        END
        -- 3) inversor de tramo en su punto desde julio
        IF NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h JOIN dbo.Inversores v ON v.inversor_id = h.inversor_id WHERE v.serie = @serie AND h.hasta IS NULL)
        BEGIN
            EXEC dbo.sp_vx_inversor_asignar_toma @actor_id = @a, @serie = @serie, @caja_codigo = @caja, @toma_numero = @toma, @cero_codigo = @cod,
                @motor_codigo = @mc, @motivo = @mot, @silencioso = 1, @desde = @d0;
            SET @cI += 1;
        END
        SET @t += 1;
    END
    SET @l += 1;
END
PRINT 'listos: tramos cambiados ' + CAST(@cA AS VARCHAR(5)) + ' · puntos nuevos ' + CAST(@cT AS VARCHAR(5)) + ' · inversores asignados ' + CAST(@cI AS VARCHAR(5));
SELECT 'resumen', (SELECT SUM(CAST(activo AS INT)) FROM dbo.TramosLinea) AS tramos_activos,
       (SELECT COUNT(*) FROM dbo.Tomas WHERE activa = 1) AS puntos,
       (SELECT COUNT(*) FROM dbo.TomaInversorHistorial WHERE hasta IS NULL) AS tih_vigentes,
       (SELECT COUNT(*) FROM dbo.TomaInversorHistorial h JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id WHERE h.hasta IS NULL AND e.codigo LIKE 'MT-%') AS tih_tramo,
       (SELECT MAX(c) FROM (SELECT COUNT(*) c FROM dbo.Tomas WHERE activa = 1 GROUP BY caja_id) x) AS max_puntos_caja;
SQL
Q -d $DB -h -1 -s"|" -i $D/minado.sql | grep -v -E '^\s*$' | grep -E "listos|resumen|Msg|Level|error|Error"
echo "rc=${PIPESTATUS[0]}"
