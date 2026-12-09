#!/bin/bash
# minado_S3_bloque4.sh  (F07 / S3 / bloque 4: interrupciones, bajones, huerfanas, paros, sedimentacion, indicios y A/B/C de julio 2026)
# Corre EN EL SERVIDOR (bash + sqlcmd) sobre VERTEX_PRUEBA, despues del bloque 3 (que siembra las senales en las lecturas).
# Solo procedimientos sp_vx_* (decision: sin parches en la base):
#   DERIVAR (lo que haria el backend cada 5 min, con fechas pasadas):
#     sp_vx_interrupciones_revisar (julio) -> sp_vx_cambios_estado_detectar -> sp_vx_paros_revisar dia a dia (@instante = fin del dia)
#   RESOLVER (lo que haria una persona en la Bandeja; supuesto de demo, ~70 % resuelto):
#     huerfanas (10, por orden de inicio): 1-5 ASOCIAR al CERO «Disponible» que se conecto (mismo emparejamiento que el bloque 3),
#       6 CAUSA PRUEBA_PENDIENTE, 7 DESCARTAR, 8-10 sin resolver.
#     interrupciones: ENERGIA_PLANTA -> CORTE_ENERGIA / RED_EXTERNA; ENERGIA_CAJA -> CORTE_ENERGIA / GUARDAMOTOR_CAJA (BROWNOUT: INTERNA),
#       la ultima sin resolver; FALLA_NODO -> SIN_CONEXION / INTERNA; RED_LOCAL -> SIN_SENAL_WIFI / WIFI_PLANTA; SIN_DATOS sin resolver.
#     bajones: BAJON_TENSION, todos menos el ultimo.
#     paros: los enlazados a POSIBLE_SEDIMENTACION: 1-2 SEDIMENTACION, 3 FALLA_MECANICA (apaga «revisar antes de usar»), 4 sin anotar;
#       los de sugerida FALLA_ELECTRICA: 1-3 SOSPECHA_DEFECTO con desenlace A, B y C, el resto FALLA_ELECTRICA;
#       el resto con sugerencia: ~60 % CONFIRMAR con la sugerida, ~3 % DESCARTAR (nota), los demas PROPUESTOS.
#       clasificado_en = fin (o inicio) + 2-21 h (retroactivo, @instante).
# Idempotente: los procedimientos de revision no duplican y las resoluciones solo actuan sobre lo pendiente.
# Uso:  mkdir -p /root/s3b4 ; copiar ; sed -i 's/\r$//' * ; nohup bash minado_S3_bloque4.sh > nohup_b4.log 2>&1 &
#       IDEMP=1 bash minado_S3_bloque4.sh  (corre dos veces y compara conteos)
# El verificador (verificar_S3_bloque4.sql) lo escribe y corre otro agente, no el minero.
set -u
D=/root/s3b4; DB=VERTEX_PRUEBA; mkdir -p $D
LOG=$D/minado_b4_$(date -u +%Y%m%d_%H%M%S).log; ln -sf $LOG $D/ultimo_b4.log
exec > >(tee -a $LOG) 2>&1
P=$(cat /root/.vertex-sql-sa)
Q(){ /opt/mssql-tools18/bin/sqlcmd -C -S 127.0.0.1 -U sa -P "$P" -b -f 65001 -I -W "$@" < /dev/null; }
echo "== $(date -u +%FT%TZ) inicio minado S3 bloque 4 sobre $DB"

cat > $D/cuenta.sql <<'SQL'
SET NOCOUNT ON;
SELECT 'interrupciones=' + CAST((SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed) AS VARCHAR(9))
     + ' (resueltas ' + CAST((SELECT COUNT(*) FROM dbo.InterrupcionesEnergiaRed WHERE resuelto_en IS NOT NULL) AS VARCHAR(9)) + ')'
     + ' bajones=' + CAST((SELECT COUNT(*) FROM dbo.EventosTension) AS VARCHAR(9))
     + ' (resueltos ' + CAST((SELECT COUNT(*) FROM dbo.EventosTension WHERE resuelto_en IS NOT NULL) AS VARCHAR(9)) + ')'
     + ' paros=' + CAST((SELECT COUNT(*) FROM dbo.Paros) AS VARCHAR(9))
     + ' (confirmados ' + CAST((SELECT COUNT(*) FROM dbo.Paros WHERE estado = 'CONFIRMADO') AS VARCHAR(9))
     + ', descartados ' + CAST((SELECT COUNT(*) FROM dbo.Paros WHERE estado = 'DESCARTADO') AS VARCHAR(9)) + ')'
     + ' cambios=' + CAST((SELECT COUNT(*) FROM dbo.CambiosEstado) AS VARCHAR(9))
     + ' huerfanas_pend=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE estado = 'HUERFANA' AND resuelto_en IS NULL) AS VARCHAR(9))
     + ' asociadas=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE estado = 'ASOCIADA_A_MANO') AS VARCHAR(9))
     + ' descartadas=' + CAST((SELECT COUNT(*) FROM dbo.SesionesMarcha WHERE estado = 'DESCARTADA') AS VARCHAR(9));
SELECT 'interrupciones por clase: ' + ISNULL(STRING_AGG(clase + '=' + CAST(n AS VARCHAR(5)), ' '), '-') FROM (SELECT clase, COUNT(*) n FROM dbo.InterrupcionesEnergiaRed GROUP BY clase) q;
SELECT 'bajones por alcance: ' + ISNULL(STRING_AGG(alcance + '=' + CAST(n AS VARCHAR(5)), ' '), '-') FROM (SELECT alcance, COUNT(*) n FROM dbo.EventosTension GROUP BY alcance) q;
SELECT 'cambios por tipo: ' + ISNULL(STRING_AGG(t + '=' + CAST(n AS VARCHAR(5)), ' '), '-')
FROM (SELECT ISNULL(v.codigo, c.tipo) AS t, COUNT(*) n FROM dbo.CambiosEstado c LEFT JOIN dbo.CatalogosValores v ON v.valor_id = c.advertencia_valor_id GROUP BY ISNULL(v.codigo, c.tipo)) q;
SELECT 'paros por sugerida: ' + ISNULL(STRING_AGG(s + '=' + CAST(n AS VARCHAR(5)), ' '), '-')
FROM (SELECT ISNULL(cp.codigo, '(ninguna)') AS s, COUNT(*) n FROM dbo.Paros p LEFT JOIN dbo.CausasParo cp ON cp.causa_id = p.causa_sugerida_id GROUP BY ISNULL(cp.codigo, '(ninguna)')) q;
SELECT 'desenlaces A/B/C: ' + ISNULL(STRING_AGG(desenlace_defecto + '=' + CAST(n AS VARCHAR(5)), ' '), '-') FROM (SELECT desenlace_defecto, COUNT(*) n FROM dbo.Paros WHERE desenlace_defecto IS NOT NULL GROUP BY desenlace_defecto) q;
SELECT 'revisar_antes_uso=' + CAST((SELECT COUNT(*) FROM dbo.Equipos WHERE revisar_antes_uso = 1) AS VARCHAR(9));
SQL

R=$(Q -d $DB -h -1 -Q "SET NOCOUNT ON; SELECT CAST((SELECT COUNT(*) FROM dbo.LecturasInversor5min WHERE instante > '2026-07-31T05:00:00') AS VARCHAR(9)) + '|' + CAST((SELECT COUNT(*) FROM dbo.Usuarios WHERE username = 'admin') AS VARCHAR(2))" | tr -d '[:space:]')
LEC=${R%%|*}; ADM=${R##*|}
{ [ "$LEC" -gt 0 ] && [ "$ADM" = "1" ]; } || { echo "ABORTA: falta el bloque 3 (lecturas del 31/07=$LEC) o el admin ($ADM)."; exit 2; }

cat > $D/derivar_b4.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @ini DATETIME2(0) = '2026-07-01T05:00:00', @fin DATETIME2(0) = '2026-08-01T05:00:00', @pn INT;
-- 1) interrupciones de energia / red y bajones de tension de todo julio
EXEC dbo.sp_vx_interrupciones_revisar @desde = @ini, @hasta = @fin, @planta_nuevas = @pn OUTPUT, @silencioso = 1;
PRINT 'interrupciones revisadas; cortes de planta nuevos=' + CAST(ISNULL(@pn, 0) AS VARCHAR(5));
-- 2) cambios de estado (sin datos / sonda) al ultimo instante con datos
EXEC dbo.sp_vx_cambios_estado_detectar;
PRINT 'cambios de estado detectados';
SQL

cat > $D/paros_dia_b4.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @d DATETIME2(0) = '$(T0)', @h DATETIME2(0) = '$(T1)';
EXEC dbo.sp_vx_paros_revisar @desde = @d, @hasta = @h, @instante = @h;
SQL

cat > $D/resolver_b4.sql <<'SQL'
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
DECLARE @seed INT = 20260701;
DECLARE @a UNIQUEIDENTIFIER = (SELECT usuario_id FROM dbo.Usuarios WHERE username = 'admin');
DECLARE @c_corte SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'CORTE_ENERGIA'),
        @c_sincon SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SIN_CONEXION'),
        @c_wifi SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SIN_SENAL_WIFI'),
        @c_bajon SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'BAJON_TENSION'),
        @c_prueba SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'PRUEBA_PENDIENTE'),
        @c_sedim SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SEDIMENTACION'),
        @c_mec SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'FALLA_MECANICA'),
        @c_elec SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'FALLA_ELECTRICA'),
        @c_defecto SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SOSPECHA_DEFECTO');
IF @a IS NULL OR @c_corte IS NULL OR @c_sincon IS NULL OR @c_wifi IS NULL OR @c_bajon IS NULL OR @c_prueba IS NULL OR @c_sedim IS NULL
   OR @c_mec IS NULL OR @c_elec IS NULL OR @c_defecto IS NULL
    THROW 50001, N'Falta el admin o una causa del catalogo (CORTE_ENERGIA, SIN_CONEXION, SIN_SENAL_WIFI, BAJON_TENSION, PRUEBA_PENDIENTE, SEDIMENTACION, FALLA_MECANICA, FALLA_ELECTRICA, SOSPECHA_DEFECTO).', 1;
DECLARE @id BIGINT, @n INT, @k INT, @cz SMALLINT, @cs VARCHAR(16), @cero VARCHAR(30), @ins DATETIME2(3), @des CHAR(1), @nota NVARCHAR(500);

-- A) Huerfanas. Emparejamiento toma -> CERO disponible igual al del bloque 3 (orden H(toma,90) y codigo del CERO).
;WITH tv AS (SELECT t.toma_num, ROW_NUMBER() OVER (ORDER BY H(t.toma_num, 90)) AS n
             FROM dbo.Tomas t JOIN dbo.CajasInversores c ON c.caja_id = t.caja_id
             JOIN dbo.TomaInversorHistorial h ON h.toma_id = t.toma_id AND h.hasta IS NULL AND h.equipo_id IS NULL
             JOIN dbo.Inversores i ON i.inversor_id = h.inversor_id
             WHERE EXISTS (SELECT 1 FROM dbo.AsignacionNodoCaja a WHERE a.caja_id = c.caja_id AND a.hasta IS NULL)),
      cv AS (SELECT e.codigo, ROW_NUMBER() OVER (ORDER BY e.codigo) AS n FROM dbo.EquiposCero e
             WHERE e.activo = 1 AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h WHERE h.equipo_id = e.equipo_id AND h.hasta IS NULL))
SELECT tv.toma_num, cv.codigo AS cero INTO #par FROM tv JOIN cv ON cv.n = tv.n WHERE tv.n <= 10;
SELECT s.sesion_id, s.estado, s.resuelto_en, p.cero, ROW_NUMBER() OVER (ORDER BY s.inicio, s.toma_num) AS k
INTO #hu FROM dbo.SesionesMarcha s JOIN #par p ON p.toma_num = s.toma_num
WHERE s.inicio >= '2026-07-01T05:00:00' AND s.inicio < '2026-08-01T05:00:00';
SET @n = (SELECT COUNT(*) FROM #hu); PRINT 'sesiones en tomas sin CERO=' + CAST(@n AS VARCHAR(5));
DECLARE ch CURSOR LOCAL FAST_FORWARD FOR SELECT sesion_id, k, cero FROM #hu WHERE estado = 'HUERFANA' AND resuelto_en IS NULL AND k <= 7 ORDER BY k;
OPEN ch; FETCH ch INTO @id, @k, @cero; SET @n = 0;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF @k <= 5
        EXEC dbo.sp_vx_sesion_resolver @sesion_id = @id, @accion = 'ASOCIAR', @usuario_id = @a, @equipo_codigo = @cero,
             @nota = N'Minado S3 bloque 4: CERO disponible conectado sin registrar la toma (supuesto de demo).';
    ELSE IF @k = 6
        EXEC dbo.sp_vx_sesion_resolver @sesion_id = @id, @accion = 'CAUSA', @usuario_id = @a, @causa_id = @c_prueba,
             @nota = N'Minado S3 bloque 4: prueba de un CERO en banco (supuesto de demo).';
    ELSE
        EXEC dbo.sp_vx_sesion_resolver @sesion_id = @id, @accion = 'DESCARTAR', @usuario_id = @a,
             @nota = N'Minado S3 bloque 4: lectura de prueba del electricista, no es marcha de produccion.';
    SET @n += 1; FETCH ch INTO @id, @k, @cero;
END
CLOSE ch; DEALLOCATE ch;
PRINT 'huerfanas resueltas ahora=' + CAST(@n AS VARCHAR(5));

-- B) Interrupciones (la ultima ENERGIA_CAJA y las SIN_DATOS quedan pendientes)
DECLARE @ult_caja BIGINT = (SELECT TOP (1) interrupcion_id FROM dbo.InterrupcionesEnergiaRed WHERE clase = 'ENERGIA_CAJA' ORDER BY inicio DESC);
DECLARE ci CURSOR LOCAL FAST_FORWARD FOR
    SELECT interrupcion_id,
           CASE clase WHEN 'ENERGIA_PLANTA' THEN @c_corte WHEN 'ENERGIA_CAJA' THEN @c_corte WHEN 'FALLA_NODO' THEN @c_sincon WHEN 'RED_LOCAL' THEN @c_wifi END,
           CASE WHEN clase = 'ENERGIA_PLANTA' THEN 'RED_EXTERNA' WHEN clase = 'ENERGIA_CAJA' AND causa_reinicio = 9 THEN 'INTERNA'
                WHEN clase = 'ENERGIA_CAJA' THEN 'GUARDAMOTOR_CAJA' WHEN clase = 'FALLA_NODO' THEN 'INTERNA' WHEN clase = 'RED_LOCAL' THEN 'WIFI_PLANTA' END
    FROM dbo.InterrupcionesEnergiaRed
    WHERE resuelto_en IS NULL AND clase IN ('ENERGIA_PLANTA', 'ENERGIA_CAJA', 'FALLA_NODO', 'RED_LOCAL') AND interrupcion_id <> ISNULL(@ult_caja, -1)
    ORDER BY inicio;
OPEN ci; FETCH ci INTO @id, @cz, @cs; SET @n = 0;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_interrupcion_resolver @tipo = 'INTERRUPCION', @id = @id, @causa_id = @cz, @usuario_id = @a, @causa = @cs,
         @nota = N'Minado S3 bloque 4: causa anotada en la Bandeja (supuesto de demo).';
    SET @n += 1; FETCH ci INTO @id, @cz, @cs;
END
CLOSE ci; DEALLOCATE ci;
PRINT 'interrupciones resueltas ahora=' + CAST(@n AS VARCHAR(5));

-- C) Bajones (todos menos el ultimo)
DECLARE @ult_baj BIGINT = (SELECT TOP (1) evento_id FROM dbo.EventosTension ORDER BY inicio DESC);
DECLARE cb CURSOR LOCAL FAST_FORWARD FOR SELECT evento_id FROM dbo.EventosTension WHERE resuelto_en IS NULL AND evento_id <> ISNULL(@ult_baj, -1) ORDER BY inicio;
OPEN cb; FETCH cb INTO @id; SET @n = 0;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC dbo.sp_vx_interrupcion_resolver @tipo = 'TENSION', @id = @id, @causa_id = @c_bajon, @usuario_id = @a,
         @nota = N'Minado S3 bloque 4: bajon de la red de la planta (supuesto de demo).';
    SET @n += 1; FETCH cb INTO @id;
END
CLOSE cb; DEALLOCATE cb;
PRINT 'bajones resueltos ahora=' + CAST(@n AS VARCHAR(5));

-- D) Paros
DECLARE @a_sed SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'ADVERTENCIA' AND codigo = 'POSIBLE_SEDIMENTACION');
SELECT p.paro_id, p.estado, p.causa_sugerida_id, p.inicio, p.fin,
       CASE WHEN EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.advertencia_valor_id = @a_sed AND (c.paro_id = p.paro_id OR c.cambio_id = p.cambio_id)) THEN 'SED'
            WHEN p.causa_sugerida_id = @c_elec THEN 'ELE' ELSE 'OTR' END AS grupo,
       CAST(HASHBYTES('SHA2_256', CONCAT(@seed, '|', CONVERT(VARCHAR(19), p.inicio, 126), '|', COALESCE(CAST(p.toma_id AS VARCHAR(36)), CAST(p.caja_id AS VARCHAR(36)), ''), '|', p.alcance)) AS INT) & 0x7FFFFFFF AS hh
INTO #pa FROM dbo.Paros p;
SELECT paro_id, estado, causa_sugerida_id, inicio, fin, grupo, hh, ROW_NUMBER() OVER (PARTITION BY grupo ORDER BY inicio, hh) AS k INTO #pk FROM #pa;
DECLARE cp CURSOR LOCAL FAST_FORWARD FOR SELECT paro_id, grupo, k, causa_sugerida_id, hh, DATEADD(HOUR, 2 + hh % 20, COALESCE(fin, inicio)) FROM #pk WHERE estado = 'PROPUESTO' ORDER BY inicio, paro_id;
DECLARE @g CHAR(3), @sug SMALLINT, @hh INT, @acc VARCHAR(10);
OPEN cp; FETCH cp INTO @id, @g, @k, @sug, @hh, @ins; SET @n = 0;
WHILE @@FETCH_STATUS = 0
BEGIN
    SELECT @acc = NULL, @cz = NULL, @des = NULL, @nota = NULL;
    IF @g = 'SED'
        SELECT @acc = CASE WHEN @k <= 3 THEN 'CONFIRMAR' END, @cz = CASE WHEN @k <= 2 THEN @c_sedim WHEN @k = 3 THEN @c_mec END,
               @nota = CASE WHEN @k <= 2 THEN N'Se encontro sedimento en el tanque al revisar (supuesto de demo).' ELSE N'Rodamiento de la bomba duro; no era sedimento (supuesto de demo).' END;
    ELSE IF @g = 'ELE'
        SELECT @acc = 'CONFIRMAR', @cz = CASE WHEN @k <= 3 THEN @c_defecto ELSE @c_elec END, @des = CASE @k WHEN 1 THEN 'A' WHEN 2 THEN 'B' WHEN 3 THEN 'C' END,
               @nota = CASE WHEN @k <= 3 THEN N'Sospecha de defecto tras la falla del inversor (supuesto de demo).' END;
    ELSE IF @sug IS NOT NULL AND @hh % 100 < 60
        SELECT @acc = 'CONFIRMAR', @cz = @sug;
    ELSE IF @hh % 100 >= 97
        SELECT @acc = 'DESCARTAR', @nota = N'Minado S3 bloque 4: paro de prueba del operario, no corresponde a la produccion.';
    IF @acc IS NOT NULL
    BEGIN
        EXEC dbo.sp_vx_paro_clasificar @actor_id = @a, @paro_id = @id, @accion = @acc, @causa_id = @cz, @nota = @nota, @desenlace_defecto = @des, @instante = @ins;
        SET @n += 1;
    END
    FETCH cp INTO @id, @g, @k, @sug, @hh, @ins;
END
CLOSE cp; DEALLOCATE cp;
PRINT 'paros clasificados ahora=' + CAST(@n AS VARCHAR(6));
SQL
perl /root/s3b3/h.pl < $D/resolver_b4.sql > $D/resolver_b4.x.sql
# Las huerfanas se resuelven ANTES de proponer paros: una sesion asociada a mano pasa a ser del CERO y sus paros
# deben salir en la misma corrida (si no, la segunda corrida los crea y falla la idempotencia).
sed -n '1,/^-- A)/{/^-- A)/!p}' $D/resolver_b4.x.sql > $D/res_cab.sql
{ cat $D/res_cab.sql; sed -n '/^-- A)/,/^-- B)/{/^-- B)/!p}' $D/resolver_b4.x.sql; } > $D/resolver_hu.sql
{ cat $D/res_cab.sql; sed -n '/^-- B)/,$p' $D/resolver_b4.x.sql; } > $D/resolver_resto.sql

corre(){
  echo "== $(date -u +%FT%TZ) derivar (interrupciones, bajones, cambios de estado)"
  Q -d $DB -h -1 -i $D/derivar_b4.sql | grep -v -E '^\s*$' | cut -c1-200
  [ "${PIPESTATUS[0]}" != "0" ] && { echo "FALLO al derivar"; exit 1; }
  echo "== $(date -u +%FT%TZ) resolver huerfanas (Bandeja)"
  Q -d $DB -h -1 -i $D/resolver_hu.sql > $D/resolver_hu.out 2>&1; rc=$?
  grep -E "ahora=|sin CERO=|Msg |Error" $D/resolver_hu.out | cut -c1-200
  [ "$rc" != "0" ] && { echo "FALLO huerfanas"; tail -8 $D/resolver_hu.out; exit 1; }
  echo "== $(date -u +%FT%TZ) paros y advertencias dia a dia"
  d=2026-07-01
  while [ "$d" != "2026-08-01" ]; do
    n=$(date -u -d "$d + 1 day" +%F)
    Q -d $DB -h -1 -s"|" -v T0="${d}T05:00:00" T1="${n}T05:00:00" -i $D/paros_dia_b4.sql > $D/paros_$d.out 2>&1
    rc=$?; [ "$rc" != "0" ] && { echo "FALLO paros $d"; tail -5 $D/paros_$d.out; exit 1; }
    echo "$d $(sed -n 1p $D/paros_$d.out | tr -s ' ')"
    d=$n
  done
  echo "== $(date -u +%FT%TZ) resolver interrupciones, bajones y paros (Bandeja)"
  Q -d $DB -h -1 -i $D/resolver_resto.sql > $D/resolver.out 2>&1; rc=$?
  grep -E "ahora=|sin CERO=|Msg |Error" $D/resolver.out | cut -c1-200
  [ "$rc" != "0" ] && { echo "FALLO al resolver"; tail -8 $D/resolver.out; exit 1; }
}
corre
echo "-- conteos"; Q -d $DB -h -1 -i $D/cuenta.sql | grep -v -E '^\s*$'
if [ "${IDEMP:-0}" = "1" ]; then
  A=$(Q -d $DB -h -1 -i $D/cuenta.sql | sed -n 1p)
  echo "== idempotencia: segunda corrida completa"
  corre > $D/idemp.out 2>&1
  B=$(Q -d $DB -h -1 -i $D/cuenta.sql | sed -n 1p)
  [ "$A" = "$B" ] && echo "OK idempotencia: $B" || echo "FALLO idempotencia: antes [$A] despues [$B]"
fi
echo "== $(date -u +%FT%TZ) fin minado bloque 4 (la verificacion se corre aparte)"
