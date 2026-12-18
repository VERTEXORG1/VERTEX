SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__graficas.obtener_series_grafica.sql  (F07, esquema v2; version v2 de dbo.sp_vx_graficas_series, contrato apps/frontend/src/contracts/graficas.ts)
-- Misma firma y mismo resultado largo (t, var_id, valor) que la vieja. @ambito C,K,L,P,T; @objeto = codigo como lo lista sp_vx_graficas_objetos;
--   @variables = ids separados por coma; @desde / @hasta UTC (hasta exclusivo); @agr '5','h','d' (dia Colombia = UTC-5). Errores 50400 / 50404 igual.
-- CAMBIOS v2 (guid -> numero; ningun parametro cambia de tipo):
--   Equipos por equipo_num; CajasInversores -> red.Cajas (caja_num); Lineas -> planta.Sistemas (sistema_id, tipo 'transporte'); TramosLinea -> planta.Tramos;
--   Plantas -> planta.Plantas (planta_num; la planta de un sistema sale de planta.Secciones). Toma -> inversor: LI5.inversor_num -> red.Inversores.caja_num.
--   Nodos / AsignacionNodoCaja ya no existen: el nodo ESP32 ES la caja, red.LecturasNodo5Min trae caja_num. Ventanas perdidas ('perd'): una esperada
--     por caja activa (red.Cajas.activa = 1, instalada_en <= ventana); se pierde la foto historica de reasignaciones nodo<->caja (no existe en v2).
--   EstadoTramos -> planta.BloquesEstado clase 'T'. CambiosEstado: cambio_id -> cambio_num; la caja sale de ce.caja_num (si es NULL, del inversor).
--   Paros: detiene_linea -> detiene_sistema, linea_id -> sistema_id. CatalogosValores -> sistema.Catalogos (valor_id -> catalogo_id).
--   Temporales -> variables de tabla (tempdb Modern_Spanish_CI_AS vs base Latin1_General_CI_AS).
-- DEPENDENCIAS DIA 3 (tablas aun NO creadas; se usa el nombre destino de ESQUEMA_67_TABLAS.md, se resuelven al ejecutar, el procedimiento compila).
--   COLUMNAS SUPUESTAS = las viejas con las llaves guid cambiadas a numero; VERIFICAR cuando existan las migraciones de Produccion / Mantenimiento / Costos:
--   [D3-MANT]  mantenimiento.Intervenciones (intervencion_num, equipo_num, fecha_inicio), mantenimiento.PersonalIntervencion (intervencion_num, horas)  <- IntervencionesMantenimiento.
--   [D3-COST]  energia.CostosUnitarios (planta_num, franja_catalogo_id, cop_kwh, desde, hasta)                                       <- TarifasEnergia (absorbida).
--   [D3-PROD]  produccion.CorridasLote (sistema_id, inicio_real, fin_real, m2_primera, m2_segunda, m2_rotura, kwh)                      <- ProduccionTramos + ProduccionTramoM2.
--              produccion.Lotes (sistema_id, producto_id, formato_id, inicio_real, fin_real, cancelado_en),
--              produccion.CapacidadFormato (sistema_id, formato_id, piezas_min, vigente_desde, vigente_hasta)                           <- CapacidadLineaFormato,
--              produccion.PreciosProducto (planta_num, producto_id, formato_id, calidad_catalogo_id, cop_m2, desde, hasta).
--   [D3-VISTAS] energia.CostoOportunidad (inicio, fin, minutos, cop, sistema_id)  y  mantenimiento.CicloEquipo (equipo_num, horas_ciclo, dias_ciclo).
-- Re-ejecutable (CREATE OR ALTER). Comentarios en ASCII.
-- ============================================================

CREATE OR ALTER PROCEDURE graficas.obtener_series_grafica
    @ambito    CHAR(1),
    @objeto    NVARCHAR(60),
    @variables NVARCHAR(200),
    @desde     DATETIME2(0),
    @hasta     DATETIME2(0),
    @agr       CHAR(1)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    -- ---------- validacion ----------
    IF @ambito IS NULL OR @ambito NOT IN ('C', 'K', 'L', 'P', 'T')
        THROW 50400, N'Ambito invalido.', 1;
    IF @agr IS NULL OR @agr NOT IN ('5', 'h', 'd')
        THROW 50400, N'Agregacion invalida.', 1;
    IF @desde IS NULL OR @hasta IS NULL OR @hasta <= @desde
        THROW 50400, N'Rango invalido.', 1;
    IF @variables IS NULL OR LTRIM(RTRIM(@variables)) = N''
        THROW 50400, N'Indica al menos una variable.', 1;

    -- Catalogo (id, ambitos donde aplica, operacion entre equipos / dentro del intervalo)
    DECLARE @cat TABLE (var_id VARCHAR(8) NOT NULL PRIMARY KEY, amb VARCHAR(5) NOT NULL, op VARCHAR(4) NOT NULL);
    INSERT @cat (var_id, amb, op) VALUES
      ('corr','CKLPT','avg'),('corrp','CKLP','max'),('frec','CKLPT','avg'),('fref','CKLP','avg'),('pot','CKLP','avg'),
      ('volt','CKLP','avg'),('busdc','CKLP','min'),('par','CKLP','avg'),('sobre','CKLP','max'),('tdis','CKLP','max'),
      ('kwh','CKLP','sum'),('marcha','CKLP','sum'),('arr','CKLP','sum'),('anom','CKLP','avg'),('temp','CKLPT','max'),
      ('rssi','CKLP','avg'),('perd','CKLP','sum'),('recon','CKLP','sum'),('cola','CKLP','max'),('mberr','CKLP','sum'),
      ('tnodo','CKLP','avg'),('bat','K','avg'),('vel','T','avg'),('enc','CKLP','sum'),('evt','CKLP','sum'),
      ('cambios','CKLP','sum'),('m2','LP','sum'),('kwhtr','LP','sum'),('kwhm2','LP','avg'),('pzmin','LP','avg'),
      ('cop','CKLP','sum'),('paromin','LP','sum'),('copop','LP','sum'),('precio','LP','avg'),('hmar','C','last'),
      ('hcal','C','last'),('hh','CKLP','sum');

    DECLARE @pedidas TABLE (var_id VARCHAR(8) NOT NULL PRIMARY KEY);
    INSERT @pedidas (var_id)
    SELECT DISTINCT LTRIM(RTRIM(s.value)) FROM STRING_SPLIT(@variables, N',') s WHERE LTRIM(RTRIM(s.value)) <> N'';
    IF NOT EXISTS (SELECT 1 FROM @pedidas)
        THROW 50400, N'Indica al menos una variable.', 1;
    IF EXISTS (SELECT 1 FROM @pedidas p WHERE NOT EXISTS (SELECT 1 FROM @cat c WHERE c.var_id = p.var_id))
        THROW 50400, N'Variable desconocida.', 1;

    DECLARE @vars TABLE (var_id VARCHAR(8) NOT NULL PRIMARY KEY, op VARCHAR(4) NOT NULL);
    INSERT @vars (var_id, op) SELECT c.var_id, c.op FROM @cat c JOIN @pedidas p ON p.var_id = c.var_id WHERE CHARINDEX(@ambito, c.amb) > 0;

    -- ---------- objeto ----------
    DECLARE @eq_num SMALLINT, @caja_num SMALLINT, @sistema_id SMALLINT, @linea_num SMALLINT, @tramo_id SMALLINT, @m_min FLOAT, @planta_num SMALLINT;

    IF @ambito = 'C'
        SELECT @eq_num = e.equipo_num FROM planta.Equipos e WHERE e.codigo = @objeto AND e.codigo LIKE 'CERO-%';
    ELSE IF @ambito = 'K'
        SELECT @caja_num = c.caja_num FROM red.Cajas c WHERE c.codigo = @objeto;
    ELSE IF @ambito = 'L'
        SELECT @sistema_id = l.sistema_id, @linea_num = l.numero FROM planta.Sistemas l
        WHERE l.activo = 1 AND l.tipo = 'transporte' AND (N'L' + NCHAR(237) + N'nea ' + CAST(l.numero AS NVARCHAR(3)) = @objeto OR l.codigo = @objeto);
    ELSE IF @ambito = 'T'
        SELECT @tramo_id = t.tramo_id, @m_min = t.m_min_por_hz FROM planta.Tramos t JOIN planta.Sistemas l ON l.sistema_id = t.sistema_id
        WHERE l.codigo + N'-' + t.codigo = @objeto;
    ELSE
        SELECT @planta_num = p.planta_num FROM planta.Plantas p WHERE p.nombre = @objeto;

    IF (@ambito = 'C' AND @eq_num IS NULL) OR (@ambito = 'K' AND @caja_num IS NULL) OR (@ambito = 'L' AND @sistema_id IS NULL)
       OR (@ambito = 'T' AND @tramo_id IS NULL) OR (@ambito = 'P' AND @planta_num IS NULL)
        THROW 50404, N'El objeto no existe.', 1;

    -- Cajas del ambito (K, L, P); en C y T no se usan para filtrar lecturas
    DECLARE @cajas TABLE (caja_num SMALLINT NOT NULL PRIMARY KEY, sistema_id SMALLINT NULL);
    IF @ambito = 'K'
        INSERT @cajas (caja_num, sistema_id) SELECT c.caja_num, c.sistema_id FROM red.Cajas c WHERE c.caja_num = @caja_num;
    ELSE IF @ambito = 'L'
        INSERT @cajas (caja_num, sistema_id) SELECT c.caja_num, c.sistema_id FROM red.Cajas c WHERE c.sistema_id = @sistema_id;
    ELSE IF @ambito = 'P'
        INSERT @cajas (caja_num, sistema_id)
        SELECT c.caja_num, c.sistema_id FROM red.Cajas c
        JOIN planta.Sistemas l ON l.sistema_id = c.sistema_id JOIN planta.Secciones se ON se.seccion_id = l.seccion_id
        WHERE se.planta_num = @planta_num;

    -- ---------- intervalos ----------
    DECLARE @e DATETIME2(0) = '20000101';
    DECLARE @paso INT = CASE @agr WHEN '5' THEN 5 WHEN 'h' THEN 60 ELSE 1440 END;
    DECLARE @ini0 DATETIME2(0) = CASE @agr
        WHEN 'd' THEN DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, @desde) AS DATE) AS DATETIME2(0)))
        WHEN 'h' THEN DATEADD(HOUR, DATEDIFF(HOUR, @e, @desde), @e)
        ELSE DATEADD(MINUTE, (DATEDIFF(MINUTE, @e, @desde) / 5) * 5, @e) END;
    DECLARE @nint INT = (DATEDIFF(MINUTE, @ini0, @hasta) + @paso - 1) / @paso;
    IF @nint > 20000
        THROW 50400, N'El rango pide demasiados intervalos.', 1;

    DECLARE @int TABLE (t0 DATETIME2(0) NOT NULL PRIMARY KEY, t1 DATETIME2(0) NOT NULL);
    INSERT @int (t0, t1)
    SELECT DATEADD(MINUTE, q.n * @paso, @ini0), DATEADD(MINUTE, (q.n + 1) * @paso, @ini0)
    FROM (SELECT TOP (@nint) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n
          FROM sys.all_columns a CROSS JOIN sys.all_columns b) q;

    DECLARE @res TABLE (t DATETIME2(0) NOT NULL, var_id VARCHAR(8) NOT NULL, valor FLOAT NULL, PRIMARY KEY (t, var_id));

    -- Rango con lecturas (para decidir 0 frente a sin dato en hechos)
    DECLARE @dmin DATETIME2(3) = (SELECT MIN(instante) FROM red.LecturasInversor5Min);
    DECLARE @dmax DATETIME2(3) = (SELECT MAX(instante) FROM red.LecturasInversor5Min);

    -- ---------- lecturas del inversor (LI5) ----------
    DECLARE @li TABLE (
        t DATETIME2(0) NOT NULL, instante DATETIME2(3) NOT NULL, caja_num SMALLINT NOT NULL, planta_num SMALLINT NULL,
        corr FLOAT, corrp FLOAT, frec FLOAT, fref FLOAT, pot FLOAT, volt FLOAT, busdc FLOAT, par FLOAT, sobre FLOAT, tdis FLOAT,
        kwh FLOAT, marcha FLOAT, arr FLOAT, anom FLOAT, temp FLOAT, vel FLOAT, cop FLOAT);

    IF EXISTS (SELECT 1 FROM @vars WHERE var_id IN ('corr','corrp','frec','fref','pot','volt','busdc','par','sobre','tdis','kwh','marcha','arr','anom','temp','vel','cop'))
       OR EXISTS (SELECT 1 FROM @vars WHERE var_id IN ('rssi','recon','cola','mberr','tnodo','bat','perd') AND @ambito = 'C')
    BEGIN
        INSERT @li (t, instante, caja_num, planta_num, corr, corrp, frec, fref, pot, volt, busdc, par, sobre, tdis, kwh, marcha, arr, anom, temp, vel)
        SELECT CASE @agr
                 WHEN 'd' THEN DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, li.instante) AS DATE) AS DATETIME2(0)))
                 WHEN 'h' THEN DATEADD(HOUR, DATEDIFF(HOUR, @e, li.instante), @e)
                 ELSE DATEADD(MINUTE, (DATEDIFF(MINUTE, @e, li.instante) / 5) * 5, @e) END,
               li.instante, cj.caja_num, se.planta_num,
               li.corr_prom_ca / 100.0, li.corr_pico_arranque_ca / 100.0, li.frec_prom_chz / 100.0, li.frec_ref_chz / 100.0,
               li.pot_prom_w / 1000.0, li.volt_sal_prom_dv / 10.0, li.bus_dc_min_v, li.par_prom_dpct / 10.0,
               li.sobrecarga_max_dpct / 10.0, li.t_disipador_max_c, li.energia_wh / 1000.0, li.seg_marcha / 60.0, li.arranques,
               li.anomalia_idx_m / 1000.0, li.temp_motor_max_dc / 10.0,
               CASE WHEN @m_min IS NULL THEN NULL ELSE li.frec_prom_chz / 100.0 * @m_min END
        FROM red.LecturasInversor5Min li
        JOIN red.Inversores iv ON iv.inversor_num = li.inversor_num
        JOIN red.Cajas cj ON cj.caja_num = iv.caja_num
        JOIN planta.Sistemas ln ON ln.sistema_id = cj.sistema_id
        JOIN planta.Secciones se ON se.seccion_id = ln.seccion_id
        WHERE li.instante >= @desde AND li.instante < @hasta
          AND (   (@ambito = 'C' AND li.equipo_num = @eq_num)
               OR (@ambito = 'T' AND li.equipo_num IN (SELECT q.equipo_num FROM planta.Equipos q WHERE q.tramo_id = @tramo_id))
               OR (@ambito IN ('K', 'L', 'P') AND cj.caja_num IN (SELECT caja_num FROM @cajas)))
        OPTION (RECOMPILE);

        -- Costo de energia: kWh x tarifa vigente de la planta (franja UNICA) a la fecha Colombia de la lectura; sin tarifa = NULL
        IF EXISTS (SELECT 1 FROM @vars WHERE var_id = 'cop')
        BEGIN
            DECLARE @franja SMALLINT = (SELECT TOP (1) catalogo_id FROM sistema.Catalogos WHERE catalogo = 'FRANJA_TARIFA' AND codigo = 'UNICA');
            UPDATE l SET cop = l.kwh * tf.cop_kwh
            FROM @li l
            CROSS APPLY (SELECT TOP (1) te.cop_kwh FROM energia.CostosUnitarios te            -- [D3-COST] antes TarifasEnergia
                         WHERE te.planta_num = l.planta_num AND te.franja_catalogo_id = @franja
                           AND te.desde <= CAST(DATEADD(HOUR, -5, l.instante) AS DATE)
                           AND (te.hasta IS NULL OR te.hasta >= CAST(DATEADD(HOUR, -5, l.instante) AS DATE))
                         ORDER BY te.desde DESC) tf;
        END

        INSERT @res (t, var_id, valor)
        SELECT x.t, x.var_id,
               CASE v.op WHEN 'sum' THEN SUM(x.val) WHEN 'avg' THEN AVG(x.val) WHEN 'max' THEN MAX(x.val) WHEN 'min' THEN MIN(x.val) END
        FROM (SELECT l.t, u.var_id, u.val
              FROM @li l
              CROSS APPLY (VALUES ('corr', l.corr), ('corrp', l.corrp), ('frec', l.frec), ('fref', l.fref), ('pot', l.pot), ('volt', l.volt),
                                  ('busdc', l.busdc), ('par', l.par), ('sobre', l.sobre), ('tdis', l.tdis), ('kwh', l.kwh), ('marcha', l.marcha),
                                  ('arr', l.arr), ('anom', l.anom), ('temp', l.temp), ('vel', l.vel), ('cop', l.cop)) u(var_id, val)) x
        JOIN @vars v ON v.var_id = x.var_id
        WHERE x.val IS NOT NULL
        GROUP BY x.t, x.var_id, v.op;
    END

    -- ---------- nodos (LN5): el nodo es la caja ----------
    IF @ambito <> 'T' AND EXISTS (SELECT 1 FROM @vars WHERE var_id IN ('rssi','recon','cola','mberr','tnodo','bat'))
    BEGIN
        DECLARE @ln TABLE (t DATETIME2(0) NOT NULL, rssi FLOAT, recon FLOAT, cola FLOAT, mberr FLOAT, tnodo FLOAT, bat FLOAT);
        INSERT @ln (t, rssi, recon, cola, mberr, tnodo, bat)
        SELECT CASE @agr
                 WHEN 'd' THEN DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, r.instante) AS DATE) AS DATETIME2(0)))
                 WHEN 'h' THEN DATEADD(HOUR, DATEDIFF(HOUR, @e, r.instante), @e)
                 ELSE DATEADD(MINUTE, (DATEDIFF(MINUTE, @e, r.instante) / 5) * 5, @e) END,
               r.rssi_prom_dbm, r.reconexiones, r.cola, r.modbus_errores, r.t_nodo_c, r.bateria_pct
        FROM red.LecturasNodo5Min r
        WHERE r.instante >= @desde AND r.instante < @hasta
          AND (   (@ambito = 'C' AND EXISTS (SELECT 1 FROM @li l WHERE l.instante = r.instante AND l.caja_num = r.caja_num))
               OR (@ambito <> 'C' AND r.caja_num IN (SELECT caja_num FROM @cajas)))
        OPTION (RECOMPILE);

        INSERT @res (t, var_id, valor)
        SELECT x.t, x.var_id,
               CASE v.op WHEN 'sum' THEN SUM(x.val) WHEN 'avg' THEN AVG(x.val) WHEN 'max' THEN MAX(x.val) END
        FROM (SELECT l.t, u.var_id, u.val
              FROM @ln l
              CROSS APPLY (VALUES ('rssi', l.rssi), ('recon', l.recon), ('cola', l.cola), ('mberr', l.mberr), ('tnodo', l.tnodo), ('bat', l.bat)) u(var_id, val)) x
        JOIN @vars v ON v.var_id = x.var_id
        WHERE x.val IS NOT NULL
        GROUP BY x.t, x.var_id, v.op;
    END

    -- Ventanas perdidas: esperadas (1 por caja activa cada 5 min) - recibidas. Solo hasta la ultima ventana recibida de la tabla.
    IF @ambito <> 'T' AND EXISTS (SELECT 1 FROM @vars WHERE var_id = 'perd')
    BEGIN
        DECLARE @lnmax DATETIME2(3) = (SELECT MAX(instante) FROM red.LecturasNodo5Min);
        DECLARE @g0 DATETIME2(0) = DATEADD(MINUTE, ((DATEDIFF(MINUTE, @e, @desde) + 4) / 5) * 5, @e);
        DECLARE @ng INT = CASE WHEN @hasta > @g0 THEN DATEDIFF(MINUTE, @g0, @hasta) / 5 + 1 ELSE 0 END;
        IF @ng > 20000
            THROW 50400, N'El rango pide demasiadas ventanas.', 1;
        DECLARE @grid TABLE (s DATETIME2(0) NOT NULL PRIMARY KEY, t DATETIME2(0) NOT NULL);
        INSERT @grid (s, t)
        SELECT g.s, CASE @agr
                 WHEN 'd' THEN DATEADD(HOUR, 5, CAST(CAST(DATEADD(HOUR, -5, g.s) AS DATE) AS DATETIME2(0)))
                 WHEN 'h' THEN DATEADD(HOUR, DATEDIFF(HOUR, @e, g.s), @e)
                 ELSE DATEADD(MINUTE, (DATEDIFF(MINUTE, @e, g.s) / 5) * 5, @e) END
        FROM (SELECT TOP (@ng) DATEADD(MINUTE, 5 * (ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1), @g0) AS s
              FROM sys.all_columns a CROSS JOIN sys.all_columns b) g
        WHERE g.s >= @desde AND g.s < @hasta AND g.s <= @lnmax;

        INSERT @res (t, var_id, valor)
        SELECT g.t, 'perd', SUM(CASE WHEN r.caja_num IS NULL THEN 1.0 ELSE 0.0 END)
        FROM @grid g
        JOIN red.Cajas a ON a.activa = 1 AND (a.instalada_en IS NULL OR a.instalada_en <= g.s)
        LEFT JOIN red.LecturasNodo5Min r ON r.instante = g.s AND r.caja_num = a.caja_num
        WHERE (   (@ambito = 'C' AND EXISTS (SELECT 1 FROM @li l WHERE l.instante = g.s AND l.caja_num = a.caja_num))
               OR (@ambito <> 'C' AND a.caja_num IN (SELECT caja_num FROM @cajas)))
        GROUP BY g.t
        OPTION (RECOMPILE);
    END

    -- ---------- estados (BloquesEstado clase 'T'): minutos ENCENDIDO / EVENTO ----------
    IF EXISTS (SELECT 1 FROM @vars WHERE var_id IN ('enc', 'evt'))
    BEGIN
        DECLARE @seg TABLE (equipo_num SMALLINT NOT NULL, ini DATETIME2(3) NOT NULL, fin DATETIME2(3) NOT NULL, segmento VARCHAR(20) NOT NULL);
        INSERT @seg (equipo_num, ini, fin, segmento)
        SELECT s.equipo_num, s.inicio, ISNULL(s.fin, @hasta), s.segmento
        FROM planta.BloquesEstado s
        OUTER APPLY (SELECT TOP (1) iv.caja_num
                     FROM red.LecturasInversor5Min li JOIN red.Inversores iv ON iv.inversor_num = li.inversor_num
                     WHERE li.equipo_num = s.equipo_num AND li.instante <= ISNULL(s.fin, @hasta)
                     ORDER BY li.instante DESC) ub
        WHERE s.clase = 'T' AND s.inicio < @hasta AND (s.fin IS NULL OR s.fin > @desde)
          AND (   (@ambito = 'C' AND s.equipo_num = @eq_num)
               OR (@ambito IN ('K', 'L', 'P') AND ub.caja_num IN (SELECT caja_num FROM @cajas)))
        OPTION (RECOMPILE);

        INSERT @res (t, var_id, valor)
        SELECT i.t0, v.var_id,
               CASE WHEN SUM(m.minutos) > 0 THEN SUM(CASE WHEN m.segmento = CASE v.var_id WHEN 'enc' THEN 'ENCENDIDO' ELSE 'EVENTO' END THEN m.minutos ELSE 0 END) END
        FROM @int i
        JOIN (SELECT s.segmento, s.ini, s.fin FROM @seg s) sg ON sg.ini < i.t1 AND sg.fin > i.t0
        CROSS APPLY (SELECT DATEDIFF(SECOND,
                        (SELECT MAX(x) FROM (VALUES (sg.ini), (i.t0), (@desde)) a(x)),
                        (SELECT MIN(x) FROM (VALUES (sg.fin), (i.t1), (@hasta)) b(x))) / 60.0 AS minutos, sg.segmento) m
        CROSS JOIN (SELECT var_id FROM @vars WHERE var_id IN ('enc', 'evt')) v
        WHERE m.minutos > 0
        GROUP BY i.t0, v.var_id;
    END

    -- ---------- cambios de estado (conteo) ----------
    IF EXISTS (SELECT 1 FROM @vars WHERE var_id = 'cambios')
    BEGIN
        INSERT @res (t, var_id, valor)
        SELECT i.t0, 'cambios', COUNT(ce.cambio_num)
        FROM @int i
        JOIN bandeja.AvisosBandeja ce ON ce.detectado_en >= i.t0 AND ce.detectado_en < i.t1 AND ce.detectado_en >= @desde AND ce.detectado_en < @hasta
        LEFT JOIN red.Inversores iv ON iv.inversor_num = ce.inversor_num
        WHERE (@ambito = 'C' AND ce.equipo_num = @eq_num)
           OR (@ambito IN ('K', 'L', 'P') AND ISNULL(ce.caja_num, iv.caja_num) IN (SELECT caja_num FROM @cajas))
        GROUP BY i.t0;
    END

    -- ---------- horas-hombre ----------
    IF EXISTS (SELECT 1 FROM @vars WHERE var_id = 'hh')
    BEGIN
        INSERT @res (t, var_id, valor)
        SELECT i.t0, 'hh', SUM(CAST(ip.horas AS FLOAT))
        FROM @int i
        JOIN mantenimiento.Intervenciones im ON im.fecha_inicio >= i.t0 AND im.fecha_inicio < i.t1 AND im.fecha_inicio >= @desde AND im.fecha_inicio < @hasta      -- [D3-MANT]
        JOIN mantenimiento.PersonalIntervencion ip ON ip.intervencion_num = im.intervencion_num                                                                      -- [D3-MANT]
        OUTER APPLY (SELECT TOP (1) iv.caja_num
                     FROM red.LecturasInversor5Min li JOIN red.Inversores iv ON iv.inversor_num = li.inversor_num
                     WHERE li.equipo_num = im.equipo_num AND li.instante <= im.fecha_inicio
                     ORDER BY li.instante DESC) ub
        WHERE (@ambito = 'C' AND im.equipo_num = @eq_num)
           OR (@ambito IN ('K', 'L') AND ub.caja_num IN (SELECT caja_num FROM @cajas))
           OR (@ambito = 'P' AND (ub.caja_num IN (SELECT caja_num FROM @cajas) OR im.equipo_num IS NULL))
        GROUP BY i.t0;
    END

    -- ---------- paros que detienen el sistema (linea) ----------
    IF EXISTS (SELECT 1 FROM @vars WHERE var_id = 'paromin')
    BEGIN
        INSERT @res (t, var_id, valor)
        SELECT i.t0, 'paromin', SUM(m.minutos)
        FROM @int i
        JOIN bandeja.Paros p ON p.detiene_sistema = 1 AND p.inicio < i.t1 AND ISNULL(p.fin, @hasta) > i.t0
        LEFT JOIN red.Cajas pc ON pc.caja_num = p.caja_num
        CROSS APPLY (SELECT DATEDIFF(SECOND,
                        (SELECT MAX(x) FROM (VALUES (p.inicio), (i.t0), (@desde)) a(x)),
                        (SELECT MIN(x) FROM (VALUES (ISNULL(p.fin, @hasta)), (i.t1), (@hasta)) b(x))) / 60.0 AS minutos) m
        WHERE m.minutos > 0
          AND (@ambito = 'P' OR (@ambito = 'L' AND ISNULL(p.sistema_id, pc.sistema_id) = @sistema_id))
        GROUP BY i.t0;
    END

    IF EXISTS (SELECT 1 FROM @vars WHERE var_id = 'copop')
    BEGIN
        INSERT @res (t, var_id, valor)
        SELECT i.t0, 'copop', SUM(CAST(v.cop AS FLOAT) * m.minutos / NULLIF(CAST(ISNULL(NULLIF(v.minutos, 0), DATEDIFF(SECOND, v.inicio, ISNULL(v.fin, @hasta)) / 60.0) AS FLOAT), 0))
        FROM @int i
        JOIN energia.CostoOportunidad v ON v.inicio < i.t1 AND ISNULL(v.fin, @hasta) > i.t0                                                           -- [D3-VISTAS]
        CROSS APPLY (SELECT DATEDIFF(SECOND,
                        (SELECT MAX(x) FROM (VALUES (v.inicio), (i.t0), (@desde)) a(x)),
                        (SELECT MIN(x) FROM (VALUES (ISNULL(v.fin, @hasta)), (i.t1), (@hasta)) b(x))) / 60.0 AS minutos) m
        WHERE m.minutos > 0 AND (@ambito = 'P' OR (@ambito = 'L' AND v.sistema_id = @sistema_id))
        GROUP BY i.t0;
    END

    -- ---------- produccion: m2 y kWh por tramo, repartidos por tiempo ----------
    IF EXISTS (SELECT 1 FROM @vars WHERE var_id IN ('m2', 'kwhtr', 'kwhm2'))
    BEGIN
        DECLARE @pt TABLE (t DATETIME2(0) NOT NULL, m2 FLOAT NULL, kwhtr FLOAT NULL, kwh_par FLOAT NULL, m2tot_par FLOAT NULL);
        INSERT @pt (t, m2, kwhtr, kwh_par, m2tot_par)
        SELECT i.t0,
               CAST(pt.m2_primera AS FLOAT) * f.fr,
               CAST(pt.kwh AS FLOAT) * f.fr,
               CASE WHEN pt.kwh IS NOT NULL AND pt.m2_primera IS NOT NULL THEN CAST(pt.kwh AS FLOAT) * f.fr END,
               CASE WHEN pt.kwh IS NOT NULL AND pt.m2_primera IS NOT NULL
                    THEN (CAST(pt.m2_primera AS FLOAT) + ISNULL(CAST(pt.m2_segunda AS FLOAT), 0) + ISNULL(CAST(pt.m2_rotura AS FLOAT), 0)) * f.fr END
        FROM @int i
        JOIN produccion.CorridasLote pt ON pt.inicio_real IS NOT NULL AND pt.inicio_real < i.t1 AND ISNULL(pt.fin_real, @hasta) > i.t0                         -- [D3-PROD]
        CROSS APPLY (SELECT DATEDIFF(SECOND,
                        (SELECT MAX(x) FROM (VALUES (pt.inicio_real), (i.t0), (@desde)) a(x)),
                        (SELECT MIN(x) FROM (VALUES (ISNULL(pt.fin_real, @hasta)), (i.t1), (@hasta)) b(x))) AS seg,
                            DATEDIFF(SECOND, pt.inicio_real, ISNULL(pt.fin_real, @hasta)) AS tot) o
        CROSS APPLY (SELECT CAST(o.seg AS FLOAT) / NULLIF(o.tot, 0) AS fr) f
        WHERE o.seg > 0 AND (@ambito = 'P' OR (@ambito = 'L' AND pt.sistema_id = @sistema_id));

        INSERT @res (t, var_id, valor)
        SELECT p.t, v.var_id,
               CASE v.var_id WHEN 'm2' THEN SUM(p.m2) WHEN 'kwhtr' THEN SUM(p.kwhtr) ELSE SUM(p.kwh_par) / NULLIF(SUM(p.m2tot_par), 0) END
        FROM @pt p CROSS JOIN (SELECT var_id FROM @vars WHERE var_id IN ('m2', 'kwhtr', 'kwhm2')) v
        GROUP BY p.t, v.var_id;
    END

    -- ---------- lote en curso: piezas/min y precio de la calidad PRIMERA ----------
    IF EXISTS (SELECT 1 FROM @vars WHERE var_id IN ('pzmin', 'precio'))
    BEGIN
        DECLARE @primera SMALLINT = (SELECT TOP (1) catalogo_id FROM sistema.Catalogos WHERE catalogo = 'CALIDAD_PRODUCTO' AND codigo = 'PRIMERA');
        DECLARE @lt TABLE (t DATETIME2(0) NOT NULL, pzmin FLOAT NULL, precio FLOAT NULL);
        INSERT @lt (t, pzmin, precio)
        SELECT i.t0, CAST(cap.piezas_min AS FLOAT), CAST(pr.cop_m2 AS FLOAT)
        FROM @int i
        JOIN produccion.Lotes pl ON pl.inicio_real IS NOT NULL AND pl.cancelado_en IS NULL                                                            -- [D3-PROD]
                                   AND pl.inicio_real < i.t1 AND ISNULL(pl.fin_real, @hasta) > i.t0
        JOIN planta.Sistemas ln ON ln.sistema_id = pl.sistema_id
        JOIN planta.Secciones se ON se.seccion_id = ln.seccion_id
        OUTER APPLY (SELECT TOP (1) c.piezas_min FROM produccion.CapacidadFormato c                                                                              -- [D3-PROD]
                     WHERE c.sistema_id = pl.sistema_id AND c.formato_id = pl.formato_id
                       AND c.vigente_desde <= CAST(DATEADD(HOUR, -5, i.t0) AS DATE)
                       AND (c.vigente_hasta IS NULL OR c.vigente_hasta >= CAST(DATEADD(HOUR, -5, i.t0) AS DATE))
                     ORDER BY c.vigente_desde DESC) cap
        OUTER APPLY (SELECT TOP (1) p.cop_m2 FROM produccion.PreciosProducto p                                                                                   -- [D3-PROD]
                     WHERE p.producto_id = pl.producto_id AND p.formato_id = pl.formato_id AND p.calidad_catalogo_id = @primera
                       AND p.planta_num = se.planta_num
                       AND p.desde <= CAST(DATEADD(HOUR, -5, i.t0) AS DATE)
                       AND (p.hasta IS NULL OR p.hasta >= CAST(DATEADD(HOUR, -5, i.t0) AS DATE))
                     ORDER BY p.desde DESC) pr
        WHERE (@ambito = 'P' AND se.planta_num = @planta_num) OR (@ambito = 'L' AND pl.sistema_id = @sistema_id);

        INSERT @res (t, var_id, valor)
        SELECT l.t, v.var_id, CASE v.var_id WHEN 'pzmin' THEN AVG(l.pzmin) ELSE AVG(l.precio) END
        FROM @lt l CROSS JOIN (SELECT var_id FROM @vars WHERE var_id IN ('pzmin', 'precio')) v
        GROUP BY l.t, v.var_id
        HAVING (CASE v.var_id WHEN 'pzmin' THEN AVG(l.pzmin) ELSE AVG(l.precio) END) IS NOT NULL;
    END

    -- ---------- ciclo del CERO (valor actual, igual en todo el rango) ----------
    IF @ambito = 'C' AND EXISTS (SELECT 1 FROM @vars WHERE var_id IN ('hmar', 'hcal'))
    BEGIN
        DECLARE @hmar FLOAT, @hcal FLOAT;
        SELECT @hmar = MAX(CAST(horas_ciclo AS FLOAT)), @hcal = MAX(CAST(dias_ciclo AS FLOAT)) * 24.0
        FROM mantenimiento.CicloEquipo WHERE equipo_num = @eq_num;                                                                                          -- [D3-VISTAS]
        INSERT @res (t, var_id, valor)
        SELECT i.t0, v.var_id, CASE v.var_id WHEN 'hmar' THEN @hmar ELSE @hcal END
        FROM @int i CROSS JOIN (SELECT var_id FROM @vars WHERE var_id IN ('hmar', 'hcal')) v
        WHERE CASE v.var_id WHEN 'hmar' THEN @hmar ELSE @hcal END IS NOT NULL;
    END

    -- ---------- ceros de hechos dentro del rango con lecturas ----------
    -- cambios, paromin, copop, hh: sin registros en un intervalo con lecturas = 0; fuera de ese rango = NULL (sin dato)
    INSERT @res (t, var_id, valor)
    SELECT i.t0, v.var_id, 0
    FROM @int i
    CROSS JOIN (SELECT var_id FROM @vars WHERE var_id IN ('cambios', 'paromin', 'copop', 'hh')) v
    WHERE i.t1 > @dmin AND i.t0 <= @dmax
      AND NOT EXISTS (SELECT 1 FROM @res r WHERE r.t = i.t0 AND r.var_id = v.var_id);

    -- ---------- salida ----------
    SELECT i.t0 AS t, v.var_id, r.valor
    FROM @int i
    CROSS JOIN @vars v
    LEFT JOIN @res r ON r.t = i.t0 AND r.var_id = v.var_id
    ORDER BY i.t0, v.var_id;
END
GO
