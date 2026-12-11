import re, sys, io
def leer(p):
    b = open(p,'rb').read(); bom = b.startswith(b'\xef\xbb\xbf')
    t = b.decode('utf-8-sig'); crlf = t.count('\r\n') > t.count('\n')/2
    return t.replace('\r\n','\n'), bom, crlf
def escribir(p,t,bom,crlf):
    if crlf: t = t.replace('\n','\r\n')
    open(p,'wb').write((b'\xef\xbb\xbf' if bom else b'') + t.encode('utf-8'))
def rx(t, pat, rep, n=1):
    r, k = re.subn(pat, lambda m: m.expand(rep) if '\\' in rep else rep, t, flags=re.S)
    if k != n: sys.exit('ANCLA %r: %d coincidencias (esperaba %d)' % (pat[:60], k, n))
    return r
def st(t, a, b, n=1):
    if t.count(a) != n: sys.exit('TEXTO %r: %d (esperaba %d)' % (a[:60], t.count(a), n))
    return t.replace(a, b)
P = 'procedures/R__%s.sql'
NOTA = "-- [11/12/2026] Modo demo (dbo.fn_vx_modo_demo() = 1): cada linea se evalua solo hasta su corte de linea (dbo.fn_vx_corte_lineas): lo posterior no genera alarmas. Modo 0: sin cambios.\n"
# ---------------- interrupciones_revisar
f = P % 'sp_vx_interrupciones_revisar'; t, bom, crlf = leer(f)
t = st(t, "-- Re-ejecutable. Requiere V020, V022.\n", "-- Re-ejecutable. Requiere V020, V022.\n" + NOTA +
 "--   Hueco abierto de un nodo: se mide hasta el corte de su linea; nodos activos de una caida de planta: solo los de lineas cuyo corte no ha pasado.\n")
t = st(t, "    DECLARE @planta_def UNIQUEIDENTIFIER = (SELECT TOP (1) planta_id FROM dbo.Plantas ORDER BY creado_en, codigo);\n",
 "    DECLARE @planta_def UNIQUEIDENTIFIER = (SELECT TOP (1) planta_id FROM dbo.Plantas ORDER BY creado_en, codigo);\n"
 "    -- Corte por linea (modo demo = 1; con modo 0 todos '9999-12-31' = sin recorte)\n"
 "    CREATE TABLE #corte (linea_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY, corte DATETIME2(0) NOT NULL);\n"
 "    INSERT INTO #corte (linea_id, corte) SELECT linea_id, corte FROM dbo.fn_vx_corte_lineas();\n")
t = rx(t, r"(    DELETE FROM #nw WHERE instante < @ini AND 1 = 1 AND prev_i IS NULL AND 0 = 1;[^\n]*\n)",
 "\\1    -- Corte de cada nodo = el de la linea de su caja vigente (sin caja: sin recorte)\n"
 "    CREATE TABLE #nc (nodo_num SMALLINT NOT NULL PRIMARY KEY, corte DATETIME2(0) NOT NULL);\n"
 "    INSERT INTO #nc (nodo_num, corte)\n"
 "    SELECT w.nodo_num, ISNULL(MAX(k.corte), '9999-12-31')\n"
 "    FROM (SELECT DISTINCT nodo_num FROM #nw) w\n"
 "    LEFT JOIN dbo.Nodos nd ON nd.nodo_num = w.nodo_num\n"
 "    LEFT JOIN dbo.AsignacionNodoCaja a ON a.nodo_id = nd.nodo_id AND a.hasta IS NULL\n"
 "    LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = a.caja_id\n"
 "    LEFT JOIN #corte k ON k.linea_id = cj.linea_id\n"
 "    GROUP BY w.nodo_num;\n")
t = rx(t, r"(FROM \(SELECT nodo_num, MAX\(instante\) AS instante FROM #nw GROUP BY nodo_num\) u)(\s+)WHERE DATEDIFF\(MINUTE, u\.instante, @hasta\) >",
 "\\1\\2JOIN #nc nc ON nc.nodo_num = u.nodo_num\\2WHERE DATEDIFF(MINUTE, u.instante, CASE WHEN nc.corte < @hasta THEN nc.corte ELSE @hasta END) >")
t = st(t, "planta_id UNIQUEIDENTIFIER NOT NULL, PRIMARY KEY (tipo, isla));", "planta_id UNIQUEIDENTIFIER NOT NULL, activos INT NULL, PRIMARY KEY (tipo, isla));")
t = rx(t, r"    GROUP BY i\.tipo, i\.isla\s+HAVING @activos >= 2 AND COUNT\(DISTINCT h\.nodo_num\) \* 100\.0 / @activos >= @pct_total;\n",
 "    GROUP BY i.tipo, i.isla;\n"
 "    -- Nodos activos de cada isla: solo los de lineas cuyo corte no ha pasado (con modo 0 son todos: igual que antes)\n"
 "    UPDATE p SET activos = (SELECT COUNT(DISTINCT w.nodo_num) FROM #nw w JOIN #nc c ON c.nodo_num = w.nodo_num WHERE c.corte >= p.inicio) FROM #pl p;\n"
 "    DELETE FROM #pl WHERE NOT (activos >= 2 AND nodos * 100.0 / NULLIF(activos, 0) >= @pct_total);\n")
escribir(f, t, bom, crlf)
# ---------------- paros_revisar
f = P % 'sp_vx_paros_revisar'; t, bom, crlf = leer(f)
t = st(t, "-- [S2] Los umbrales viven en fn_vx_parametro / fn_vx_umbral; nada de «1..6» ni minutos fijos.\n", "-- [S2] Los umbrales viven en fn_vx_parametro / fn_vx_umbral; nada de «1..6» ni minutos fijos.\n" + NOTA +
 "--   Paso 2: el «hasta» de cada sesion es el corte de su linea (un paro no se abre ni se mide mas alla de la ultima lectura minada de la linea).\n")
t = rx(t, r"(        BEGIN TRANSACTION;\n)(\s*\n\s*-- ---------- 1\) cerrar paros abiertos de equipo)",
 "\\1        -- Corte por linea (modo demo = 1; modo 0: '9999-12-31' = sin recorte)\n"
 "        CREATE TABLE #corte (linea_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY, corte DATETIME2(0) NOT NULL);\n"
 "        INSERT INTO #corte (linea_id, corte) SELECT linea_id, corte FROM dbo.fn_vx_corte_lineas();\n\\2")
t = rx(t, r"causa_id SMALLINT NULL, puntaje TINYINT NULL(\s+)\);", "causa_id SMALLINT NULL, puntaje TINYINT NULL, hl DATETIME2(0) NULL\\1);")
t = rx(t, r"ini, nxt, fin_motivo, rol_cero\)", "ini, nxt, fin_motivo, rol_cero, hl)")
t = rx(t, r"s\.fin_motivo, s\.rol_cero(\s+)FROM dbo\.SesionesMarcha s", "s.fin_motivo, s.rol_cero, h.hl\\1FROM dbo.SesionesMarcha s")
t = rx(t, r"(LEFT JOIN dbo\.CajasInversores cj ON cj\.caja_id = tm\.caja_id)(\s+)(CROSS APPLY \(SELECT MIN\(s2\.inicio\))",
 "\\1\\2OUTER APPLY (SELECT TOP (1) k.corte FROM #corte k WHERE k.linea_id = ISNULL(cj.linea_id, eq.linea_id)) kc\\2CROSS APPLY (SELECT CASE WHEN kc.corte < @hasta THEN kc.corte ELSE @hasta END AS hl) h\\2\\3")
t = st(t, "s.fin < @hasta", "s.fin < h.hl")
t = st(t, "DATEDIFF(MINUTE, s.fin, ISNULL(n.sig, @hasta))", "DATEDIFF(MINUTE, s.fin, ISNULL(n.sig, h.hl))")
t = st(t, "(n.sig IS NULL OR n.sig <= @hasta)", "(n.sig IS NULL OR n.sig <= h.hl)")
k = t.count("ISNULL(x.nxt, @hasta)")
if k < 3: sys.exit('x.nxt: %d' % k)
t = t.replace("ISNULL(x.nxt, @hasta)", "ISNULL(x.nxt, x.hl)")
escribir(f, t, bom, crlf)
# ---------------- cambios_estado_detectar
f = P % 'sp_vx_cambios_estado_detectar'; t, bom, crlf = leer(f)
t = rx(t, r"(\n)(AS\nBEGIN\n    SET NOCOUNT ON;)", "\\1" + NOTA.replace("\\","") + "--   El «ahora» de cada CERO (y su umbral de silencio) se recorta al corte de la linea de su ultima toma.\n\\2")
t = rx(t, r"ult_inv DATETIME2\(3\) NULL, ult_sonda DATETIME2\(3\) NULL\);", "ult_inv DATETIME2(3) NULL, ult_sonda DATETIME2(3) NULL, ahora_l DATETIME2(3) NULL, limite_l DATETIME2(3) NULL);")
t = rx(t, r"(    WHERE h\.toma_num IS NOT NULL OR EXISTS \(SELECT 1 FROM dbo\.Mediciones m2 WHERE m2\.equipo_id = h\.equipo_id\);\n)",
 "\\1\n    -- Corte por linea: el «ahora» de cada CERO no pasa del corte de la linea de su ultima toma (modo 0: igual a @ahora)\n"
 "    UPDATE #v SET ahora_l = @ahora;\n"
 "    IF dbo.fn_vx_modo_demo() = 1\n"
 "        UPDATE v SET ahora_l = CASE WHEN k.corte < @ahora THEN k.corte ELSE @ahora END\n"
 "        FROM #v v JOIN dbo.Tomas tm ON tm.toma_num = v.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id\n"
 "        JOIN dbo.fn_vx_corte_lineas() k ON k.linea_id = cj.linea_id;\n"
 "    UPDATE #v SET limite_l = DATEADD(MINUTE, -@clave, ahora_l);\n")
a = t.index("    -- 2) Cierres"); b = t.index("    -- 4) Reemplazos")
mid = t[a:b]
if mid.count("@limite") < 4: sys.exit('@limite: %d' % mid.count("@limite"))
mid = mid.replace("@limite", "v.limite_l")
mid = st(mid, "cerrado_en = @ahora", "cerrado_en = v.ahora_l")
mid = st(mid, "SELECT v.equipo_id, v.toma_id, x.tipo, @ahora,", "SELECT v.equipo_id, v.toma_id, x.tipo, v.ahora_l,")
t = t[:a] + mid + t[b:]
escribir(f, t, bom, crlf)
# ---------------- minado_revisar
f = P % 'sp_vx_minado_revisar'; t, bom, crlf = leer(f)
t = st(t, "-- Horas en UTC. Devuelve (si @Silencioso = 0) un resumen por codigo.\n", "-- Horas en UTC. Devuelve (si @Silencioso = 0) un resumen por codigo.\n" + NOTA +
 "--   Una interrupcion (o un paro sin toma ni equipo) ABIERTA cuya linea (o toda la planta) aun no llega al fin del mes no es error: INTERRUPCION_FIN_INVALIDO, INTERRUPCION_SIN_RESOLVER y PARO_SIN_FIN la omiten.\n")
t = rx(t, r"(    DECLARE @maxd DATETIME2\(3\) = '9999-12-31';\n)",
 "\\1    -- Corte por linea (modo demo = 1; modo 0: '9999-12-31' y nada se omite). @corte_max = corte de la linea mas avanzada (para lo de alcance planta)\n"
 "    CREATE TABLE #corte (linea_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY, corte DATETIME2(0) NOT NULL);\n"
 "    INSERT INTO #corte (linea_id, corte) SELECT linea_id, corte FROM dbo.fn_vx_corte_lineas();\n"
 "    DECLARE @corte_max DATETIME2(0) = ISNULL((SELECT MAX(corte) FROM #corte), '0001-01-01');\n")
t = st(t, "        WHERE i.fin IS NULL OR i.fin < i.inicio;",
 "        WHERE i.fin < i.inicio\n"
 "           OR (i.fin IS NULL AND NOT (dbo.fn_vx_modo_demo() = 1 AND ISNULL((SELECT k.corte FROM #corte k WHERE k.linea_id = i.linea_id), @corte_max) < @fin));")
t = st(t, "        WHERE i.clase <> 'RED_LOCAL' AND i.resuelto_en IS NULL;",
 "        WHERE i.clase <> 'RED_LOCAL' AND i.resuelto_en IS NULL\n"
 "          AND NOT (i.fin IS NULL AND dbo.fn_vx_modo_demo() = 1 AND ISNULL((SELECT k.corte FROM #corte k WHERE k.linea_id = i.linea_id), @corte_max) < @fin);")
t = st(t, "          AND (p.toma_id IS NULL AND p.equipo_id IS NULL\n",
 "          AND (p.toma_id IS NULL AND p.equipo_id IS NULL\n"
 "               AND NOT (dbo.fn_vx_modo_demo() = 1 AND ISNULL((SELECT k.corte FROM #corte k WHERE k.linea_id = p.linea_id), @corte_max) < @fin)\n")
escribir(f, t, bom, crlf)
print('parches aplicados')
