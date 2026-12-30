SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__bandeja.detectar_paros_y_advertencias.sql  (F07, esquema v2; version de R__sp_vx_paros_revisar.sql)
-- ESCRITA, SIN APLICAR. Revision automatica de paros y advertencias (el backend cada 5 min y el minado con fechas pasadas). MISMA LOGICA que la vieja:
--   1) cierra paros abiertos de un CERO cuando empieza su siguiente sesion; 2) propone paros de equipo desde sesiones ASIGNADA / ASOCIADA_A_MANO (>= PARO_MIN_MIN),
--   con causa sugerida y puntaje (LINEA_APAGADA_PROGRAMA 95, CORTE_ENERGIA 90, ORDEN_MANTENIMIENTO 85, VIBRACION_OBJETO_ESFUERZO 70, SIN_SENAL_WIFI 70,
--   SOSPECHA_DEFECTO 65, STANDBY_PRODUCCION 60, FALLA_ELECTRICA 55; el sistema nunca confirma); 3) paros de CAJA o PLANTA desde las interrupciones de energia;
--   4) advertencias en la Bandeja (bandeja.AvisosBandeja tipo ADVERTENCIA): POSIBLE_SEDIMENTACION (+ refuerzos y marca revisar_antes_uso), RECALENTAMIENTO,
--   SOBRECORRIENTE, PICO_VOLTAJE. Una corrida a la vez (sp_getapplock). Idempotente. Modo demo: cada sistema se evalua solo hasta su corte.
-- CAMBIOS v2 (V053): ids guid -> numeros (equipo_num, inversor_num, caja_num, sistema_id, planta_num); dbo.Paros -> bandeja.Paros (alcance PUNTO -> INVERSOR, LINEA -> SISTEMA,
--   detiene_linea -> detiene_sistema, intervencion_id -> intervencion_num); InterrupcionesEnergiaRed -> red.EventosRed (tipo ENERGIA; PK evento_red_id, que sigue
--   siendo Paros.interrupcion_id); EventosInversor/EventosPostura -> bandeja.EventosInversor (tipo ARRANQUE / SOBRECARGA / POSTURA); CatalogosValores -> sistema.Catalogos (catalogo_id);
--   parametros -> sistema.Parametros (GLOBAL por clave; SEDIM_PICO_FACTOR por EQUIPO, INVERSOR, MODELO_INVERSOR y GLOBAL con ambito_id = el numero en texto);
--   umbrales -> red.Umbrales (INVERSOR, luego MODELO) y, si no hay fila, el general en red.Variables.ajustes (UMBRAL_MAX y HABILITADO, JSON);
--   corte de demo (dbo.fn_vx_corte_lineas) -> #corte por sistema con MODO_DEMO_SIN_SELLO de sistema.Parametros; Equipos.revisar_cambio_id ya no existe (solo revisar_antes_uso y revisar_desde).
--   Tablas del DIA 3 (nombre destino de ESQUEMA_67_TABLAS.md; columnas SUPUESTAS = las viejas, a confirmar): produccion.CalendarioSistemas (sistema_id, estado, desde, hasta)
--   y mantenimiento.Intervenciones (intervencion_num, equipo_num, clase, estado, retirado_en, fecha_inicio, fecha_fin).
-- FIRMA: igual (@desde, @hasta, @instante). Salida: mismas columnas; en el 2.o resultado equipo_id -> equipo_num, caja_id -> caja_num, intervencion_id -> intervencion_num.
-- Audita PARO_REVISAR (AUTOMATICO) en seguridad.Auditoria si hizo algo. REVERSA: DROP PROCEDURE bandeja.detectar_paros_y_advertencias;
-- ============================================================
CREATE OR ALTER PROCEDURE bandeja.detectar_paros_y_advertencias
    @desde     DATETIME2(0) = NULL,
    @hasta     DATETIME2(0) = NULL,
    @instante  DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @r INT;
    EXEC @r = sp_getapplock @Resource = 'vx_paros_revisar', @LockMode = 'Exclusive', @LockOwner = 'Session', @LockTimeout = 0;
    IF @r < 0
    BEGIN
        SELECT 0 AS paros_nuevos, 0 AS paros_cerrados, 0 AS paros_interrupcion, 0 AS advertencias_nuevas,
               0 AS refuerzos_actualizados, 0 AS marcas_revisar, CAST(1 AS BIT) AS ocupado;
        RETURN;
    END

    DECLARE @paros_nuevos INT = 0, @paros_cerrados INT = 0, @paros_int INT = 0, @adv_nuevas INT = 0, @refuerzos INT = 0, @marcas INT = 0;

    BEGIN TRY
        DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
        DECLARE @contexto VARCHAR(20) = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
        IF @hasta IS NULL SET @hasta = CAST(@ahora AS DATETIME2(0));

        -- Parametros GLOBAL vigentes ahora (sistema.Parametros)
        DECLARE @p TABLE (clave VARCHAR(80) PRIMARY KEY, valor NVARCHAR(400));
        INSERT INTO @p (clave, valor)
        SELECT z.clave, z.valor FROM (SELECT q.clave, q.valor, ROW_NUMBER() OVER (PARTITION BY q.clave ORDER BY q.vigente_desde DESC) AS rn
                                      FROM sistema.Parametros q WHERE q.ambito = 'GLOBAL' AND q.vigente_desde <= @ahora AND (q.vigente_hasta IS NULL OR q.vigente_hasta > @ahora)) z
        WHERE z.rn = 1;

        DECLARE @ventana_h INT = ISNULL(TRY_CAST((SELECT valor FROM @p WHERE clave = 'PAROS_VENTANA_H') AS INT), 48);
        IF @desde IS NULL SET @desde = DATEADD(HOUR, -@ventana_h, @hasta);
        DECLARE @min_paro INT = ISNULL(TRY_CAST((SELECT valor FROM @p WHERE clave = 'PARO_MIN_MIN') AS INT), 15);
        DECLARE @reemp_min INT = ISNULL(TRY_CAST((SELECT valor FROM @p WHERE clave = 'PARO_REEMPLAZO_MIN') AS INT), 30);
        DECLARE @sobre_min INT = ISNULL(TRY_CAST((SELECT valor FROM @p WHERE clave = 'SOBRECARGA_PREVIA_MIN') AS INT), 30);
        DECLARE @hist_dias INT = ISNULL(TRY_CAST((SELECT valor FROM @p WHERE clave = 'SEDIM_HISTORIA_DIAS') AS INT), 30);
        DECLARE @muestras INT = ISNULL(TRY_CAST((SELECT valor FROM @p WHERE clave = 'SEDIM_MUESTRAS_MIN') AS INT), 3);
        DECLARE @sed_min INT = ISNULL(TRY_CAST((SELECT valor FROM @p WHERE clave = 'SEDIM_DESCONEXION_MIN') AS INT), 30);
        DECLARE @sed_max INT = ISNULL(TRY_CAST((SELECT valor FROM @p WHERE clave = 'SEDIM_DESCONEXION_MAX') AS INT), 40);
        DECLARE @tol_min INT = ISNULL(TRY_CAST((SELECT valor FROM @p WHERE clave = 'INTERVALO_REGISTRO_MIN') AS INT), 5);
        DECLARE @demo BIT = CASE WHEN EXISTS (SELECT 1 FROM @p WHERE clave = 'MODO_DEMO_SIN_SELLO' AND valor = N'1') THEN 1 ELSE 0 END;
        DECLARE @tope DATETIME2(0) = '9999-12-31';

        -- Causas por codigo (solo activas)
        DECLARE @c_apagada SMALLINT = (SELECT causa_id FROM bandeja.CausasParo WHERE codigo = 'LINEA_APAGADA_PROGRAMA' AND activo = 1);
        DECLARE @c_corte SMALLINT = (SELECT causa_id FROM bandeja.CausasParo WHERE codigo = 'CORTE_ENERGIA' AND activo = 1);
        DECLARE @c_orden SMALLINT = (SELECT causa_id FROM bandeja.CausasParo WHERE codigo = 'ORDEN_MANTENIMIENTO' AND activo = 1);
        DECLARE @c_vibr SMALLINT = (SELECT causa_id FROM bandeja.CausasParo WHERE codigo = 'VIBRACION_OBJETO_ESFUERZO' AND activo = 1);
        DECLARE @c_wifi SMALLINT = (SELECT causa_id FROM bandeja.CausasParo WHERE codigo = 'SIN_SENAL_WIFI' AND activo = 1);
        DECLARE @c_defecto SMALLINT = (SELECT causa_id FROM bandeja.CausasParo WHERE codigo = 'SOSPECHA_DEFECTO' AND activo = 1);
        DECLARE @c_standby SMALLINT = (SELECT causa_id FROM bandeja.CausasParo WHERE codigo = 'STANDBY_PRODUCCION' AND activo = 1);
        DECLARE @c_felec SMALLINT = (SELECT causa_id FROM bandeja.CausasParo WHERE codigo = 'FALLA_ELECTRICA' AND activo = 1);

        -- Valores del catalogo ADVERTENCIA (catalogo_id = advertencia_valor_id)
        DECLARE @a_sed SMALLINT = (SELECT catalogo_id FROM sistema.Catalogos WHERE catalogo = 'ADVERTENCIA' AND codigo = 'POSIBLE_SEDIMENTACION');
        DECLARE @a_volt SMALLINT = (SELECT catalogo_id FROM sistema.Catalogos WHERE catalogo = 'ADVERTENCIA' AND codigo = 'PICO_VOLTAJE');
        DECLARE @a_calor SMALLINT = (SELECT catalogo_id FROM sistema.Catalogos WHERE catalogo = 'ADVERTENCIA' AND codigo = 'RECALENTAMIENTO');
        DECLARE @a_corr SMALLINT = (SELECT catalogo_id FROM sistema.Catalogos WHERE catalogo = 'ADVERTENCIA' AND codigo = 'SOBRECORRIENTE');
        DECLARE @planta_unica TINYINT = (SELECT CASE WHEN COUNT(*) = 1 THEN MIN(planta_num) END FROM planta.Plantas WHERE activa = 1);

        BEGIN TRANSACTION;
        -- Corte por sistema (modo demo = 1: ultima lectura minada del sistema; modo 0: '9999-12-31' = sin recorte)
        CREATE TABLE #corte (sistema_id SMALLINT NOT NULL PRIMARY KEY, corte DATETIME2(0) NOT NULL);
        IF @demo = 1
            INSERT INTO #corte (sistema_id, corte)
            SELECT s.sistema_id, CAST(ISNULL(m.corte, '0001-01-01') AS DATETIME2(0))
            FROM planta.Sistemas s
            OUTER APPLY (SELECT MAX(z.i) AS corte
                         FROM (SELECT MAX(li.instante) AS i
                               FROM red.LecturasInversor5Min li
                               JOIN red.Inversores iv ON iv.inversor_num = li.inversor_num
                               JOIN red.Cajas c ON c.caja_num = iv.caja_num
                               WHERE c.sistema_id = s.sistema_id
                               UNION ALL
                               SELECT MAX(n.instante)
                               FROM red.LecturasNodo5Min n
                               JOIN red.Cajas c ON c.caja_num = n.caja_num
                               WHERE c.sistema_id = s.sistema_id) z) m;
        ELSE
            INSERT INTO #corte (sistema_id, corte) SELECT s.sistema_id, CAST('9999-12-31' AS DATETIME2(0)) FROM planta.Sistemas s;

        -- ---------- 1) cerrar paros abiertos de equipo ----------
        UPDATE p
        SET fin = x.sig
        FROM bandeja.Paros p
        CROSS APPLY (SELECT MIN(s.inicio) AS sig FROM bandeja.SesionesMarcha s
                     WHERE s.equipo_num = p.equipo_num AND s.inicio > p.inicio AND s.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO')) x
        WHERE p.alcance = 'EQUIPO' AND p.fin IS NULL AND x.sig IS NOT NULL AND x.sig <= @hasta;
        SET @paros_cerrados = @@ROWCOUNT;

        -- ---------- 2) paros de equipo desde sesiones ----------
        CREATE TABLE #s (
            sesion_id BIGINT PRIMARY KEY, equipo_num SMALLINT, inversor_num SMALLINT, caja_num SMALLINT, sistema_id SMALLINT, planta_num TINYINT,
            ini DATETIME2(0), nxt DATETIME2(0), fin_motivo VARCHAR(12), rol_cero VARCHAR(9),
            conectado BIT, linea_activa BIT, apagada BIT, interr_id BIGINT, interr_clase VARCHAR(14), interv_num INT,
            reemplazo BIT, sobrecarga BIT, causa_id SMALLINT NULL, puntaje TINYINT NULL, hl DATETIME2(0) NULL
        );
        INSERT INTO #s (sesion_id, equipo_num, inversor_num, caja_num, sistema_id, planta_num, ini, nxt, fin_motivo, rol_cero, hl)
        SELECT s.sesion_id, s.equipo_num, s.inversor_num, cj.caja_num, ISNULL(cj.sistema_id, eq.sistema_id), ISNULL(sc.planta_num, @planta_unica),
               CAST(s.fin AS DATETIME2(0)), CAST(n.sig AS DATETIME2(0)), s.fin_motivo, s.rol_cero, h.hl
        FROM bandeja.SesionesMarcha s
        JOIN planta.Equipos eq ON eq.equipo_num = s.equipo_num
        LEFT JOIN red.Inversores iv ON iv.inversor_num = s.inversor_num
        LEFT JOIN red.Cajas cj ON cj.caja_num = iv.caja_num
        LEFT JOIN planta.Sistemas ss ON ss.sistema_id = ISNULL(cj.sistema_id, eq.sistema_id)
        LEFT JOIN planta.Secciones sc ON sc.seccion_id = ss.seccion_id
        OUTER APPLY (SELECT TOP (1) k.corte FROM #corte k WHERE k.sistema_id = ISNULL(cj.sistema_id, eq.sistema_id)) kc
        CROSS APPLY (SELECT CASE WHEN kc.corte < @hasta THEN kc.corte ELSE @hasta END AS hl) h
        CROSS APPLY (SELECT MIN(s2.inicio) AS sig FROM bandeja.SesionesMarcha s2
                     WHERE s2.equipo_num = s.equipo_num AND s2.inicio > s.fin AND s2.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO')) n
        WHERE s.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO') AND s.fin IS NOT NULL AND s.fin >= @desde AND s.fin < h.hl
          AND DATEDIFF(MINUTE, s.fin, ISNULL(n.sig, h.hl)) >= @min_paro
          AND (n.sig IS NULL OR n.sig <= h.hl)
          AND NOT EXISTS (SELECT 1 FROM bandeja.Paros p WHERE p.sesion_id = s.sesion_id);

        UPDATE x
        SET conectado = CASE WHEN EXISTS (SELECT 1 FROM red.LecturasInversor5Min li
                                          WHERE li.equipo_num = x.equipo_num AND li.instante >= x.ini AND li.instante < ISNULL(x.nxt, x.hl)) THEN 1 ELSE 0 END,
            apagada = CASE WHEN EXISTS (SELECT 1 FROM produccion.CalendarioSistemas c WHERE c.sistema_id = x.sistema_id AND c.estado = 'APAGADA_PROGRAMA'
                                        AND c.desde <= x.ini AND (c.hasta IS NULL OR c.hasta > x.ini)) THEN 1 ELSE 0 END,
            linea_activa = CASE WHEN EXISTS (SELECT 1 FROM produccion.CalendarioSistemas c WHERE c.sistema_id = x.sistema_id AND c.estado IN ('APAGADA_PROGRAMA', 'PARO_PROGRAMADO')
                                             AND c.desde <= x.ini AND (c.hasta IS NULL OR c.hasta > x.ini)) THEN 0 ELSE 1 END,
            reemplazo = CASE WHEN EXISTS (SELECT 1 FROM bandeja.SesionesMarcha s3 WHERE s3.inversor_num = x.inversor_num AND ISNULL(s3.equipo_num, -1) <> x.equipo_num
                                          AND s3.inicio >= x.ini AND s3.inicio <= DATEADD(MINUTE, @reemp_min, x.ini)) THEN 1 ELSE 0 END,
            sobrecarga = CASE WHEN EXISTS (SELECT 1 FROM bandeja.EventosInversor ev WHERE ev.equipo_num = x.equipo_num AND ev.tipo = 'SOBRECARGA'
                                           AND ev.instante >= DATEADD(MINUTE, -@sobre_min, x.ini) AND ev.instante <= x.ini) THEN 1 ELSE 0 END
        FROM #s x;

        -- interrupcion que cubre el paro (la de energia primero) y orden de mantenimiento preventiva abierta
        UPDATE x
        SET interr_id = i.evento_red_id, interr_clase = i.clase
        FROM #s x
        CROSS APPLY (SELECT TOP (1) it.evento_red_id, it.clase FROM red.EventosRed it
                     WHERE it.tipo = 'ENERGIA' AND it.inicio <= ISNULL(x.nxt, x.hl) AND ISNULL(it.fin, @tope) >= x.ini
                       AND ((it.alcance = 'PLANTA' AND it.planta_num = x.planta_num) OR (it.alcance = 'SISTEMA' AND it.sistema_id = x.sistema_id)
                            OR (it.alcance IN ('CAJA', 'NODO') AND it.caja_num = x.caja_num))
                     ORDER BY CASE WHEN it.clase LIKE 'ENERGIA%' THEN 0 ELSE 1 END, it.inicio) i;
        UPDATE x
        SET interv_num = im.intervencion_num
        FROM #s x
        CROSS APPLY (SELECT TOP (1) m.intervencion_num FROM mantenimiento.Intervenciones m
                     WHERE m.equipo_num = x.equipo_num AND m.clase = 'PREVENTIVO' AND m.estado <> 'ANULADA'
                       AND ISNULL(m.retirado_en, m.fecha_inicio) <= ISNULL(x.nxt, x.hl) AND ISNULL(m.fecha_fin, @tope) >= x.ini
                     ORDER BY m.fecha_inicio) im;

        UPDATE #s
        SET causa_id = CASE
                WHEN apagada = 1 THEN @c_apagada
                WHEN fin_motivo = 'CORTE' OR interr_clase LIKE 'ENERGIA%' THEN @c_corte
                WHEN interv_num IS NOT NULL THEN @c_orden
                WHEN sobrecarga = 1 THEN @c_vibr
                WHEN fin_motivo = 'SIN_SENAL' OR interr_clase LIKE 'RED%' THEN @c_wifi
                WHEN fin_motivo = 'DESCONEXION' AND reemplazo = 1 THEN @c_defecto
                WHEN conectado = 1 AND linea_activa = 1 AND ISNULL(fin_motivo, 'PARADA') = 'PARADA' THEN @c_standby
                WHEN fin_motivo = 'FALLA' THEN @c_felec END,
            puntaje = CASE
                WHEN apagada = 1 THEN 95
                WHEN fin_motivo = 'CORTE' OR interr_clase LIKE 'ENERGIA%' THEN 90
                WHEN interv_num IS NOT NULL THEN 85
                WHEN sobrecarga = 1 THEN 70
                WHEN fin_motivo = 'SIN_SENAL' OR interr_clase LIKE 'RED%' THEN 70
                WHEN fin_motivo = 'DESCONEXION' AND reemplazo = 1 THEN 65
                WHEN conectado = 1 AND linea_activa = 1 AND ISNULL(fin_motivo, 'PARADA') = 'PARADA' THEN 60
                WHEN fin_motivo = 'FALLA' THEN 55 END;

        CREATE TABLE #pn (paro_id BIGINT, sesion_id BIGINT);
        INSERT INTO bandeja.Paros (alcance, planta_num, sistema_id, caja_num, inversor_num, equipo_num, inicio, fin, conectado, rol_cero, detiene_sistema,
                              estado, causa_sugerida_id, puntaje_firma, sesion_id, interrupcion_id, intervencion_num, origen)
        OUTPUT inserted.paro_id, inserted.sesion_id INTO #pn (paro_id, sesion_id)
        SELECT 'EQUIPO', x.planta_num, x.sistema_id, x.caja_num, x.inversor_num, x.equipo_num, x.ini, x.nxt, x.conectado, x.rol_cero,
               CASE WHEN x.rol_cero = 'PRINCIPAL' AND x.linea_activa = 1 THEN 1 ELSE 0 END,
               'PROPUESTO', x.causa_id, CASE WHEN x.causa_id IS NULL THEN NULL ELSE x.puntaje END, x.sesion_id, x.interr_id, x.interv_num, 'SISTEMA'
        FROM #s x;
        SET @paros_nuevos = @@ROWCOUNT;

        UPDATE s SET paro_id = n.paro_id FROM bandeja.SesionesMarcha s JOIN #pn n ON n.sesion_id = s.sesion_id WHERE s.paro_id IS NULL;

        -- ---------- 3) paros de caja o planta desde las interrupciones (red.EventosRed tipo ENERGIA) ----------
        INSERT INTO bandeja.Paros (alcance, planta_num, sistema_id, caja_num, inicio, fin, conectado, detiene_sistema, estado, causa_sugerida_id, puntaje_firma,
                              interrupcion_id, origen)
        OUTPUT inserted.paro_id, CAST(NULL AS BIGINT) INTO #pn (paro_id, sesion_id)
        SELECT CASE i.clase WHEN 'ENERGIA_CAJA' THEN 'CAJA' ELSE 'PLANTA' END, i.planta_num,
               CASE i.clase WHEN 'ENERGIA_CAJA' THEN i.sistema_id END, CASE i.clase WHEN 'ENERGIA_CAJA' THEN i.caja_num END,
               CAST(i.inicio AS DATETIME2(0)), CAST(i.fin AS DATETIME2(0)), 0, CASE WHEN i.inversores_en_marcha > 0 THEN 1 ELSE 0 END, 'PROPUESTO',
               CASE WHEN i.clase LIKE 'ENERGIA%' THEN @c_corte ELSE @c_wifi END, CASE WHEN i.clase LIKE 'ENERGIA%' THEN 90 ELSE 70 END,
               i.evento_red_id, 'SISTEMA'
        FROM red.EventosRed i
        WHERE i.tipo = 'ENERGIA' AND i.clase IN ('ENERGIA_CAJA', 'ENERGIA_PLANTA', 'RED_TOTAL') AND i.inicio >= @desde AND i.inicio < @hasta
          AND NOT (i.clase = 'ENERGIA_CAJA' AND i.caja_num IS NULL)
          AND NOT EXISTS (SELECT 1 FROM bandeja.Paros p WHERE p.interrupcion_id = i.evento_red_id AND p.alcance IN ('CAJA', 'SISTEMA', 'PLANTA'));
        SET @paros_int = @@ROWCOUNT;

        UPDATE p SET fin = CAST(i.fin AS DATETIME2(0))
        FROM bandeja.Paros p JOIN red.EventosRed i ON i.evento_red_id = p.interrupcion_id
        WHERE p.alcance IN ('CAJA', 'SISTEMA', 'PLANTA') AND p.fin IS NULL AND i.fin IS NOT NULL AND i.fin >= p.inicio;
        SET @paros_cerrados += @@ROWCOUNT;

        -- ---------- 4) advertencias ----------
        CREATE TABLE #adv (equipo_num SMALLINT, inversor_num SMALLINT, instante DATETIME2(3), valor_id SMALLINT, evento_id BIGINT,
                           detalle NVARCHAR(600), prioridad VARCHAR(6));

        -- 4a) posible sedimentacion: arranque con pico >= factor x pico tipico del CERO
        INSERT INTO #adv (equipo_num, inversor_num, instante, valor_id, evento_id, detalle, prioridad)
        SELECT q.equipo_num, q.inversor_num, q.instante, @a_sed, q.evento_id,
               CONCAT(N'Posible sedimentacion: pico de arranque de ', CAST(q.pico / 100.0 AS DECIMAL(9, 2)), N' A, ',
                      CAST(q.pico / NULLIF(q.base, 0) AS DECIMAL(9, 2)), N' veces su pico tipico (factor ', CAST(q.factor AS DECIMAL(6, 2)), N').'), 'ALTA'
        FROM (
            SELECT ev.equipo_num, ev.inversor_num, ev.instante, ev.evento_id, CAST(ev.valor_despues AS FLOAT) AS pico, b.base, f.factor,
                   ROW_NUMBER() OVER (PARTITION BY ev.equipo_num ORDER BY ev.instante) AS rn
            FROM bandeja.EventosInversor ev
            LEFT JOIN red.Inversores iv ON iv.inversor_num = ev.inversor_num
            CROSS APPLY (SELECT AVG(CAST(s.arranque_pico_ca AS FLOAT)) AS base, COUNT(*) AS n
                         FROM bandeja.SesionesMarcha s
                         WHERE s.equipo_num = ev.equipo_num AND s.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO') AND s.arranque_pico_ca IS NOT NULL
                           AND s.inicio < ev.instante AND s.inicio >= DATEADD(DAY, -@hist_dias, ev.instante)) b
            CROSS APPLY (SELECT TRY_CAST(COALESCE(
                            (SELECT TOP (1) ph.valor FROM sistema.Parametros ph WHERE ph.clave = 'SEDIM_PICO_FACTOR' AND ph.ambito = 'EQUIPO'
                                AND ph.ambito_id = CAST(ev.equipo_num AS VARCHAR(40)) AND ph.vigente_desde <= ev.instante
                                AND (ph.vigente_hasta IS NULL OR ph.vigente_hasta > ev.instante) ORDER BY ph.vigente_desde DESC),
                            (SELECT TOP (1) ph.valor FROM sistema.Parametros ph WHERE ph.clave = 'SEDIM_PICO_FACTOR' AND ph.ambito = 'INVERSOR'
                                AND ph.ambito_id = CAST(ev.inversor_num AS VARCHAR(40)) AND ph.vigente_desde <= ev.instante
                                AND (ph.vigente_hasta IS NULL OR ph.vigente_hasta > ev.instante) ORDER BY ph.vigente_desde DESC),
                            (SELECT TOP (1) ph.valor FROM sistema.Parametros ph WHERE ph.clave = 'SEDIM_PICO_FACTOR' AND ph.ambito = 'MODELO_INVERSOR'
                                AND ph.ambito_id = CAST(iv.modelo_inversor_id AS VARCHAR(40)) AND ph.vigente_desde <= ev.instante
                                AND (ph.vigente_hasta IS NULL OR ph.vigente_hasta > ev.instante) ORDER BY ph.vigente_desde DESC),
                            (SELECT TOP (1) ph.valor FROM sistema.Parametros ph WHERE ph.clave = 'SEDIM_PICO_FACTOR' AND ph.ambito = 'GLOBAL'
                                AND ph.vigente_desde <= ev.instante AND (ph.vigente_hasta IS NULL OR ph.vigente_hasta > ev.instante)
                                ORDER BY ph.vigente_desde DESC)) AS FLOAT) AS factor) f
            WHERE ev.tipo = 'ARRANQUE' AND ev.equipo_num IS NOT NULL AND ev.instante >= @desde AND ev.instante < @hasta AND ev.valor_despues IS NOT NULL
              AND b.n >= @muestras AND b.base > 0 AND f.factor > 0 AND ev.valor_despues >= f.factor * b.base
              AND NOT EXISTS (SELECT 1 FROM bandeja.AvisosBandeja c WHERE c.evento_id = ev.evento_id AND c.tipo = 'ADVERTENCIA')
              AND NOT EXISTS (SELECT 1 FROM bandeja.AvisosBandeja c WHERE c.equipo_num = ev.equipo_num AND c.tipo = 'ADVERTENCIA'
                              AND c.advertencia_valor_id = @a_sed AND c.estado <> 'CERRADO')
        ) q
        WHERE q.rn = 1;

        -- 4b) RECALENTAMIENTO, SOBRECORRIENTE y PICO_VOLTAJE: la lectura supera el umbral maximo vigente del inversor
        INSERT INTO #adv (equipo_num, inversor_num, instante, valor_id, evento_id, detalle, prioridad)
        SELECT m.equipo_num, m.inversor_num, m.instante, m.valor_id, NULL,
               CONCAT(m.nombre, N': ', CAST(m.maximo AS DECIMAL(12, 2)), N' ', m.unidad, N' supera el umbral de ', CAST(m.umbral AS DECIMAL(12, 2)), N' ', m.unidad, N'.'),
               m.prioridad
        FROM (
            SELECT v.equipo_num, v.inversor_num, v.instante, v.valor_id, v.nombre, v.unidad, v.maximo, v.umbral, v.prioridad,
                   ROW_NUMBER() OVER (PARTITION BY v.equipo_num, v.valor_id ORDER BY v.instante) AS rn
            FROM (
                SELECT li.equipo_num, li.inversor_num, li.instante, k.valor_id, k.nombre, va.unidad, k.prioridad,
                       CASE k.col WHEN 'T' THEN li.temp_motor_max_dc WHEN 'C' THEN li.corr_max_ca WHEN 'V' THEN li.bus_dc_prom_v END * va.escala AS maximo,
                       u.umbral_max AS umbral
                FROM red.LecturasInversor5Min li
                JOIN red.Inversores iv ON iv.inversor_num = li.inversor_num
                CROSS APPLY (VALUES ('T', @a_calor, N'Temperatura del motor', 'TEMPERATURA_MOT', 'ALTA'),
                                    ('C', @a_corr, N'Corriente del motor', 'CORRIENTE_MOTOR', 'ALTA'),
                                    ('V', @a_volt, N'Voltaje del bus DC', 'BUS_DC', 'NORMAL')) k (col, valor_id, nombre, codigo, prioridad)
                JOIN red.Variables va ON va.codigo = k.codigo
                OUTER APPLY (SELECT TOP (1) uu.umbral_num, uu.umbral_max, uu.habilitado FROM red.Umbrales uu
                             WHERE uu.variable_num = va.variable_num AND uu.vigente_desde <= li.instante AND (uu.vigente_hasta IS NULL OR uu.vigente_hasta > li.instante)
                               AND ((uu.ambito = 'INVERSOR' AND uu.inversor_num = li.inversor_num) OR (uu.ambito = 'MODELO' AND uu.modelo_inversor_id = iv.modelo_inversor_id))
                             ORDER BY CASE uu.ambito WHEN 'INVERSOR' THEN 0 ELSE 1 END, uu.vigente_desde DESC) uo
                CROSS APPLY (SELECT CASE WHEN uo.umbral_num IS NOT NULL THEN uo.umbral_max ELSE TRY_CAST(JSON_VALUE(va.ajustes, '$.UMBRAL_MAX') AS DECIMAL(18, 6)) END AS umbral_max,
                                    CASE WHEN uo.umbral_num IS NOT NULL THEN uo.habilitado ELSE ISNULL(TRY_CAST(JSON_VALUE(va.ajustes, '$.HABILITADO') AS BIT), 0) END AS habilitado) u
                WHERE li.equipo_num IS NOT NULL AND li.instante >= @desde AND li.instante < @hasta AND k.valor_id IS NOT NULL
                  AND u.habilitado = 1 AND u.umbral_max IS NOT NULL
                  AND CASE k.col WHEN 'T' THEN li.temp_motor_max_dc WHEN 'C' THEN li.corr_max_ca WHEN 'V' THEN li.bus_dc_prom_v END * va.escala > u.umbral_max
            ) v
            WHERE NOT EXISTS (SELECT 1 FROM bandeja.AvisosBandeja c WHERE c.equipo_num = v.equipo_num AND c.tipo = 'ADVERTENCIA'
                              AND c.advertencia_valor_id = v.valor_id AND c.estado <> 'CERRADO')
        ) m
        WHERE m.rn = 1;

        CREATE TABLE #an (cambio_num INT, equipo_num SMALLINT, valor_id SMALLINT, detectado_en DATETIME2(3));
        INSERT INTO bandeja.AvisosBandeja (equipo_num, inversor_num, tipo, detectado_en, prioridad, estado, detalle, advertencia_valor_id, evento_id, refuerzos)
        OUTPUT inserted.cambio_num, inserted.equipo_num, inserted.advertencia_valor_id, inserted.detectado_en INTO #an (cambio_num, equipo_num, valor_id, detectado_en)
        SELECT a.equipo_num, a.inversor_num, 'ADVERTENCIA', a.instante, a.prioridad, 'PENDIENTE', a.detalle, a.valor_id, a.evento_id,
               CASE WHEN a.valor_id = @a_sed THEN 0 END
        FROM #adv a;
        SET @adv_nuevas = @@ROWCOUNT;

        -- Marca "revisar antes de usar" con cada posible sedimentacion
        UPDATE eq
        SET revisar_antes_uso = 1, revisar_desde = CAST(n.detectado_en AS DATETIME2(0))
        FROM planta.Equipos eq JOIN #an n ON n.equipo_num = eq.equipo_num AND n.valor_id = @a_sed
        WHERE eq.revisar_antes_uso = 0;
        SET @marcas = @@ROWCOUNT;

        -- Refuerzos (0-3) de cada posible sedimentacion abierta, recalculados
        UPDATE c
        SET refuerzos = z.r1 + z.r2 + z.r3
        FROM bandeja.AvisosBandeja c
        JOIN bandeja.EventosInversor ev ON ev.evento_id = c.evento_id
        CROSS APPLY (SELECT TOP (1) s.fin, s.fin_motivo FROM bandeja.SesionesMarcha s
                     WHERE s.equipo_num = ev.equipo_num AND s.inicio >= DATEADD(MINUTE, -@tol_min, ev.instante) AND s.inicio <= DATEADD(MINUTE, @tol_min, ev.instante)
                     ORDER BY ABS(DATEDIFF(SECOND, s.inicio, ev.instante))) ss
        CROSS APPLY (SELECT CAST(CASE WHEN ss.fin_motivo = 'DESCONEXION' THEN 1 ELSE 0 END AS INT) AS r1,
                            CAST(CASE WHEN ss.fin IS NOT NULL AND ss.fin >= DATEADD(MINUTE, @sed_min, ev.instante) AND ss.fin <= DATEADD(MINUTE, @sed_max, ev.instante) THEN 1 ELSE 0 END AS INT) AS r2,
                            CAST(CASE WHEN EXISTS (SELECT 1 FROM bandeja.EventosInversor ep WHERE ep.tipo = 'POSTURA' AND ep.equipo_num = c.equipo_num AND ep.postura = 'ACOSTADO'
                                                   AND ep.instante >= ev.instante AND ep.instante <= DATEADD(MINUTE, @sed_max, ISNULL(ss.fin, @hasta))) THEN 1 ELSE 0 END AS INT) AS r3) z
        WHERE c.tipo = 'ADVERTENCIA' AND c.advertencia_valor_id = @a_sed AND c.estado <> 'CERRADO'
          AND ISNULL(c.refuerzos, 255) <> z.r1 + z.r2 + z.r3;
        SET @refuerzos = @@ROWCOUNT;

        -- Enlace de cada advertencia de sedimentacion abierta con el primer paro posterior del CERO
        UPDATE c SET paro_id = p.paro_id
        FROM bandeja.AvisosBandeja c
        CROSS APPLY (SELECT TOP (1) pp.paro_id FROM bandeja.Paros pp
                     WHERE pp.equipo_num = c.equipo_num AND pp.inicio >= CAST(c.detectado_en AS DATETIME2(0))
                       AND pp.inicio <= DATEADD(HOUR, @ventana_h, c.detectado_en) ORDER BY pp.inicio) p
        WHERE c.tipo = 'ADVERTENCIA' AND c.advertencia_valor_id = @a_sed AND c.estado <> 'CERRADO' AND c.paro_id IS NULL;
        UPDATE p SET cambio_num = c.cambio_num
        FROM bandeja.Paros p JOIN bandeja.AvisosBandeja c ON c.paro_id = p.paro_id AND c.tipo = 'ADVERTENCIA'
        WHERE p.cambio_num IS NULL;

        IF @paros_nuevos + @paros_int + @paros_cerrados + @adv_nuevas + @refuerzos > 0
        BEGIN
            DECLARE @resumen NVARCHAR(300) = CONCAT(@paros_nuevos, N' paros de equipo, ', @paros_int, N' de caja o planta, ', @paros_cerrados,
                                                    N' cerrados, ', @adv_nuevas, N' advertencias (', @desde, N' a ', @hasta, N')');
            DECLARE @nuevo NVARCHAR(MAX) = (SELECT @paros_nuevos AS paros_nuevos, @paros_int AS paros_interrupcion, @paros_cerrados AS paros_cerrados,
                                                   @adv_nuevas AS advertencias_nuevas, @refuerzos AS refuerzos_actualizados, @marcas AS marcas_revisar
                                            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
            INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_nuevo, detalle, motivo)
            VALUES (NULL, NULL, 'PARO_REVISAR', 'Paros', NULL, 'EXITO', @contexto, @nuevo, @resumen, @resumen);
        END

        COMMIT TRANSACTION;

        SELECT @paros_nuevos AS paros_nuevos, @paros_cerrados AS paros_cerrados, @paros_int AS paros_interrupcion,
               @adv_nuevas AS advertencias_nuevas, @refuerzos AS refuerzos_actualizados, @marcas AS marcas_revisar, CAST(0 AS BIT) AS ocupado;

        SELECT p.paro_id, p.alcance, p.equipo_num, p.caja_num, p.inicio, p.fin, p.conectado, p.rol_cero, p.detiene_sistema,
               p.causa_sugerida_id, k.codigo AS causa_sugerida, p.puntaje_firma, p.sesion_id, p.interrupcion_id, p.intervencion_num
        FROM #pn n JOIN bandeja.Paros p ON p.paro_id = n.paro_id LEFT JOIN bandeja.CausasParo k ON k.causa_id = p.causa_sugerida_id
        ORDER BY p.inicio;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sp_releaseapplock @Resource = 'vx_paros_revisar', @LockOwner = 'Session';
        THROW;
    END CATCH

    EXEC sp_releaseapplock @Resource = 'vx_paros_revisar', @LockOwner = 'Session';
END
GO
