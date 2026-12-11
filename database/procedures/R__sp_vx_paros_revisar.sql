SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_paros_revisar.sql  (F07 / S2, V023)
-- Revision automatica de paros y advertencias (la corre el backend cada 5 minutos y el minado con fechas pasadas).
--   @desde, @hasta  ventana a revisar (UTC). Sin ellas: de (@hasta - PAROS_VENTANA_H horas) a @hasta.
--   @instante       «ahora» del procedimiento (default ahora); sirve de @hasta cuando no llega.
-- Hace, en orden:
--   1) Cierra los paros abiertos de un CERO cuando empieza su siguiente sesion de marcha (fin = inicio de esa sesion).
--   2) Propone paros de equipo (estado PROPUESTO, origen SISTEMA): del fin de una sesion ASIGNADA o ASOCIADA_A_MANO al inicio
--      de la siguiente (o abierto, sin fin) cuando dura al menos PARO_MIN_MIN minutos. Guarda alcance EQUIPO, toma, caja,
--      linea, rol del CERO al parar, detiene_linea (PRINCIPAL con la linea activa), conectado (el inversor siguio enviando
--      lecturas de 5 min durante el paro: stand-by) y enlaza la sesion (SesionesMarcha.paro_id).
--      Causa sugerida y puntaje (0-100), la primera regla que se cumple:
--        LINEA_APAGADA_PROGRAMA 95 (calendario) · CORTE_ENERGIA 90 (sesion con fin CORTE o interrupcion ENERGIA_* que lo cubre)
--        · ORDEN_MANTENIMIENTO 85 (orden preventiva del CERO que lo cubre) · VIBRACION_OBJETO_ESFUERZO 70 (SOBRECARGA en los
--        SOBRECARGA_PREVIA_MIN minutos previos) · SIN_SENAL_WIFI 70 (fin SIN_SENAL o interrupcion de red) · SOSPECHA_DEFECTO 65
--        (desconexion y otro CERO arranca en la misma toma dentro de PARO_REEMPLAZO_MIN minutos) · STANDBY_PRODUCCION 60
--        (conectado, linea activa, parada normal) · FALLA_ELECTRICA 55 (fin FALLA). Si ninguna aplica: sin sugerencia.
--      El sistema NUNCA confirma: la causa la anota el usuario (sp_vx_paro_clasificar).
--   3) Propone paros de CAJA o PLANTA desde InterrupcionesEnergiaRed (ENERGIA_CAJA, ENERGIA_PLANTA, RED_TOTAL) y cierra los
--      que ya terminaron.
--   4) Advertencias (CambiosEstado tipo ADVERTENCIA, catalogo ADVERTENCIA), una abierta por CERO y tipo; NO son diagnostico:
--        POSIBLE_SEDIMENTACION: un ARRANQUE con pico >= SEDIM_PICO_FACTOR x el pico tipico del CERO (promedio de sus arranques
--          de los ultimos SEDIM_HISTORIA_DIAS dias; hacen falta SEDIM_MUESTRAS_MIN). El factor se busca por EQUIPO, luego
--          INVERSOR, luego MODELO_INVERSOR y luego GLOBAL (ParametrosHistorial / fn_vx_parametro). Sin minutos de reposo previos.
--          `refuerzos` (0-3) suma: desconexion tras el pico, apagado entre SEDIM_DESCONEXION_MIN y SEDIM_DESCONEXION_MAX minutos,
--          y postura ACOSTADO despues; se recalcula en cada corrida. Enciende Equipos.revisar_antes_uso (+ revisar_cambio_id y
--          revisar_desde) si no estaba encendida.
--        RECALENTAMIENTO, SOBRECORRIENTE, PICO_VOLTAJE: la lectura de 5 min supera umbral_max vigente (fn_vx_umbral por inversor,
--          habilitado) de TEMPERATURA_MOT, CORRIENTE_MOTOR o BUS_DC.
--      Cada advertencia abierta de sedimentacion se enlaza con el primer paro del CERO posterior (CambiosEstado.paro_id y
--      Paros.cambio_id).
-- Una corrida a la vez (sp_getapplock); si hay otra en curso, sale con ocupado = 1. Es idempotente: repetirla no duplica.
-- Audita PARO_REVISAR (AUTOMATICO) si hizo algo. Devuelve: 1) paros_nuevos, paros_cerrados, paros_interrupcion,
--   advertencias_nuevas, refuerzos_actualizados, marcas_revisar, ocupado; 2) los paros nuevos de esta corrida.
-- [S2] Los umbrales viven en fn_vx_parametro / fn_vx_umbral; nada de «1..6» ni minutos fijos.
-- [11/12/2026] Modo demo (dbo.fn_vx_modo_demo() = 1): cada linea se evalua solo hasta su corte de linea (dbo.fn_vx_corte_lineas): lo posterior no genera alarmas. Modo 0: sin cambios.
--   Paso 2: el «hasta» de cada sesion es el corte de su linea (un paro no se abre ni se mide mas alla de la ultima lectura minada de la linea).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_paros_revisar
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
        DECLARE @ventana_h INT = ISNULL(TRY_CAST(dbo.fn_vx_parametro('PAROS_VENTANA_H', 'GLOBAL', NULL, @ahora) AS INT), 48);
        IF @desde IS NULL SET @desde = DATEADD(HOUR, -@ventana_h, @hasta);

        DECLARE @min_paro INT = ISNULL(TRY_CAST(dbo.fn_vx_parametro('PARO_MIN_MIN', 'GLOBAL', NULL, @ahora) AS INT), 15);
        DECLARE @reemp_min INT = ISNULL(TRY_CAST(dbo.fn_vx_parametro('PARO_REEMPLAZO_MIN', 'GLOBAL', NULL, @ahora) AS INT), 30);
        DECLARE @sobre_min INT = ISNULL(TRY_CAST(dbo.fn_vx_parametro('SOBRECARGA_PREVIA_MIN', 'GLOBAL', NULL, @ahora) AS INT), 30);
        DECLARE @hist_dias INT = ISNULL(TRY_CAST(dbo.fn_vx_parametro('SEDIM_HISTORIA_DIAS', 'GLOBAL', NULL, @ahora) AS INT), 30);
        DECLARE @muestras INT = ISNULL(TRY_CAST(dbo.fn_vx_parametro('SEDIM_MUESTRAS_MIN', 'GLOBAL', NULL, @ahora) AS INT), 3);
        DECLARE @sed_min INT = ISNULL(TRY_CAST(dbo.fn_vx_parametro('SEDIM_DESCONEXION_MIN', 'GLOBAL', NULL, @ahora) AS INT), 30);
        DECLARE @sed_max INT = ISNULL(TRY_CAST(dbo.fn_vx_parametro('SEDIM_DESCONEXION_MAX', 'GLOBAL', NULL, @ahora) AS INT), 40);
        DECLARE @tol_min INT = ISNULL(TRY_CAST(dbo.fn_vx_parametro('INTERVALO_REGISTRO_MIN', 'GLOBAL', NULL, @ahora) AS INT), 5);
        DECLARE @tope DATETIME2(0) = '9999-12-31';

        -- Causas por codigo (solo activas)
        DECLARE @c_apagada SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'LINEA_APAGADA_PROGRAMA' AND activo = 1);
        DECLARE @c_corte SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'CORTE_ENERGIA' AND activo = 1);
        DECLARE @c_orden SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'ORDEN_MANTENIMIENTO' AND activo = 1);
        DECLARE @c_vibr SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'VIBRACION_OBJETO_ESFUERZO' AND activo = 1);
        DECLARE @c_wifi SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SIN_SENAL_WIFI' AND activo = 1);
        DECLARE @c_defecto SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'SOSPECHA_DEFECTO' AND activo = 1);
        DECLARE @c_standby SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'STANDBY_PRODUCCION' AND activo = 1);
        DECLARE @c_felec SMALLINT = (SELECT causa_id FROM dbo.CausasParo WHERE codigo = 'FALLA_ELECTRICA' AND activo = 1);

        -- Valores del catalogo ADVERTENCIA
        DECLARE @a_sed SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'ADVERTENCIA' AND codigo = 'POSIBLE_SEDIMENTACION');
        DECLARE @a_volt SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'ADVERTENCIA' AND codigo = 'PICO_VOLTAJE');
        DECLARE @a_calor SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'ADVERTENCIA' AND codigo = 'RECALENTAMIENTO');
        DECLARE @a_corr SMALLINT = (SELECT valor_id FROM dbo.CatalogosValores WHERE catalogo = 'ADVERTENCIA' AND codigo = 'SOBRECORRIENTE');

        BEGIN TRANSACTION;
        -- Corte por linea (modo demo = 1; modo 0: '9999-12-31' = sin recorte)
        CREATE TABLE #corte (linea_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY, corte DATETIME2(0) NOT NULL);
        INSERT INTO #corte (linea_id, corte) SELECT linea_id, corte FROM dbo.fn_vx_corte_lineas();

        -- ---------- 1) cerrar paros abiertos de equipo ----------
        UPDATE p
        SET fin = x.sig
        FROM dbo.Paros p
        JOIN dbo.Equipos eq ON eq.equipo_id = p.equipo_id
        CROSS APPLY (SELECT MIN(s.inicio) AS sig FROM dbo.SesionesMarcha s
                     WHERE s.equipo_num = eq.equipo_num AND s.inicio > p.inicio AND s.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO')) x
        WHERE p.alcance = 'EQUIPO' AND p.fin IS NULL AND x.sig IS NOT NULL AND x.sig <= @hasta;
        SET @paros_cerrados = @@ROWCOUNT;

        -- ---------- 2) paros de equipo desde sesiones ----------
        CREATE TABLE #s (
            sesion_id BIGINT PRIMARY KEY, equipo_id UNIQUEIDENTIFIER, equipo_num SMALLINT, toma_num SMALLINT, toma_id UNIQUEIDENTIFIER,
            caja_id UNIQUEIDENTIFIER, linea_id UNIQUEIDENTIFIER, planta_id UNIQUEIDENTIFIER,
            ini DATETIME2(0), nxt DATETIME2(0), fin_motivo VARCHAR(12), rol_cero VARCHAR(9),
            conectado BIT, linea_activa BIT, apagada BIT, interr_id BIGINT, interr_clase VARCHAR(14), interv_id UNIQUEIDENTIFIER,
            reemplazo BIT, sobrecarga BIT, causa_id SMALLINT NULL, puntaje TINYINT NULL, hl DATETIME2(0) NULL
        );
        INSERT INTO #s (sesion_id, equipo_id, equipo_num, toma_num, toma_id, caja_id, linea_id, planta_id, ini, nxt, fin_motivo, rol_cero, hl)
        SELECT s.sesion_id, eq.equipo_id, s.equipo_num, s.toma_num, tm.toma_id, cj.caja_id, ISNULL(cj.linea_id, eq.linea_id), eq.planta_id,
               CAST(s.fin AS DATETIME2(0)), CAST(n.sig AS DATETIME2(0)), s.fin_motivo, s.rol_cero, h.hl
        FROM dbo.SesionesMarcha s
        JOIN dbo.Equipos eq ON eq.equipo_num = s.equipo_num
        LEFT JOIN dbo.Tomas tm ON tm.toma_num = s.toma_num
        LEFT JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
        OUTER APPLY (SELECT TOP (1) k.corte FROM #corte k WHERE k.linea_id = ISNULL(cj.linea_id, eq.linea_id)) kc
        CROSS APPLY (SELECT CASE WHEN kc.corte < @hasta THEN kc.corte ELSE @hasta END AS hl) h
        CROSS APPLY (SELECT MIN(s2.inicio) AS sig FROM dbo.SesionesMarcha s2
                     WHERE s2.equipo_num = s.equipo_num AND s2.inicio > s.fin AND s2.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO')) n
        WHERE s.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO') AND s.fin IS NOT NULL AND s.fin >= @desde AND s.fin < h.hl
          AND DATEDIFF(MINUTE, s.fin, ISNULL(n.sig, h.hl)) >= @min_paro
          AND (n.sig IS NULL OR n.sig <= h.hl)
          AND NOT EXISTS (SELECT 1 FROM dbo.Paros p WHERE p.sesion_id = s.sesion_id);

        UPDATE x
        SET conectado = CASE WHEN EXISTS (SELECT 1 FROM dbo.LecturasInversor5min li
                                          WHERE li.equipo_num = x.equipo_num AND li.instante >= x.ini AND li.instante < ISNULL(x.nxt, x.hl)) THEN 1 ELSE 0 END,
            apagada = CASE WHEN EXISTS (SELECT 1 FROM dbo.CalendarioLineas c WHERE c.linea_id = x.linea_id AND c.estado = 'APAGADA_PROGRAMA'
                                        AND c.desde <= x.ini AND (c.hasta IS NULL OR c.hasta > x.ini)) THEN 1 ELSE 0 END,
            linea_activa = CASE WHEN EXISTS (SELECT 1 FROM dbo.CalendarioLineas c WHERE c.linea_id = x.linea_id AND c.estado IN ('APAGADA_PROGRAMA', 'PARO_PROGRAMADO')
                                             AND c.desde <= x.ini AND (c.hasta IS NULL OR c.hasta > x.ini)) THEN 0 ELSE 1 END,
            reemplazo = CASE WHEN EXISTS (SELECT 1 FROM dbo.SesionesMarcha s3 WHERE s3.toma_num = x.toma_num AND ISNULL(s3.equipo_num, -1) <> x.equipo_num
                                          AND s3.inicio >= x.ini AND s3.inicio <= DATEADD(MINUTE, @reemp_min, x.ini)) THEN 1 ELSE 0 END,
            sobrecarga = CASE WHEN EXISTS (SELECT 1 FROM dbo.EventosInversor ev WHERE ev.equipo_num = x.equipo_num AND ev.tipo = 'SOBRECARGA'
                                           AND ev.instante >= DATEADD(MINUTE, -@sobre_min, x.ini) AND ev.instante <= x.ini) THEN 1 ELSE 0 END
        FROM #s x;

        -- interrupcion que cubre el paro (la mas larga primero) y orden de mantenimiento preventiva abierta
        UPDATE x
        SET interr_id = i.interrupcion_id, interr_clase = i.clase
        FROM #s x
        CROSS APPLY (SELECT TOP (1) it.interrupcion_id, it.clase FROM dbo.InterrupcionesEnergiaRed it
                     WHERE it.inicio <= ISNULL(x.nxt, x.hl) AND ISNULL(it.fin, @tope) >= x.ini
                       AND ((it.alcance = 'PLANTA' AND it.planta_id = x.planta_id) OR (it.alcance = 'LINEA' AND it.linea_id = x.linea_id)
                            OR (it.alcance = 'CAJA' AND it.caja_id = x.caja_id))
                     ORDER BY CASE WHEN it.clase LIKE 'ENERGIA%' THEN 0 ELSE 1 END, it.inicio) i;
        UPDATE x
        SET interv_id = im.intervencion_id
        FROM #s x
        CROSS APPLY (SELECT TOP (1) m.intervencion_id FROM dbo.IntervencionesMantenimiento m
                     WHERE m.equipo_id = x.equipo_id AND m.clase = 'PREVENTIVO' AND m.estado <> 'ANULADA'
                       AND ISNULL(m.retirado_en, m.fecha_inicio) <= ISNULL(x.nxt, x.hl) AND ISNULL(m.fecha_fin, @tope) >= x.ini
                     ORDER BY m.fecha_inicio) im;

        UPDATE #s
        SET causa_id = CASE
                WHEN apagada = 1 THEN @c_apagada
                WHEN fin_motivo = 'CORTE' OR interr_clase LIKE 'ENERGIA%' THEN @c_corte
                WHEN interv_id IS NOT NULL THEN @c_orden
                WHEN sobrecarga = 1 THEN @c_vibr
                WHEN fin_motivo = 'SIN_SENAL' OR interr_clase LIKE 'RED%' THEN @c_wifi
                WHEN fin_motivo = 'DESCONEXION' AND reemplazo = 1 THEN @c_defecto
                WHEN conectado = 1 AND linea_activa = 1 AND ISNULL(fin_motivo, 'PARADA') = 'PARADA' THEN @c_standby
                WHEN fin_motivo = 'FALLA' THEN @c_felec END,
            puntaje = CASE
                WHEN apagada = 1 THEN 95
                WHEN fin_motivo = 'CORTE' OR interr_clase LIKE 'ENERGIA%' THEN 90
                WHEN interv_id IS NOT NULL THEN 85
                WHEN sobrecarga = 1 THEN 70
                WHEN fin_motivo = 'SIN_SENAL' OR interr_clase LIKE 'RED%' THEN 70
                WHEN fin_motivo = 'DESCONEXION' AND reemplazo = 1 THEN 65
                WHEN conectado = 1 AND linea_activa = 1 AND ISNULL(fin_motivo, 'PARADA') = 'PARADA' THEN 60
                WHEN fin_motivo = 'FALLA' THEN 55 END;

        CREATE TABLE #pn (paro_id BIGINT, sesion_id BIGINT);
        INSERT INTO dbo.Paros (alcance, planta_id, linea_id, caja_id, toma_id, equipo_id, inicio, fin, conectado, rol_cero, detiene_linea,
                               estado, causa_sugerida_id, puntaje_firma, sesion_id, interrupcion_id, intervencion_id, origen)
        OUTPUT inserted.paro_id, inserted.sesion_id INTO #pn (paro_id, sesion_id)
        SELECT 'EQUIPO', x.planta_id, x.linea_id, x.caja_id, x.toma_id, x.equipo_id, x.ini, x.nxt, x.conectado, x.rol_cero,
               CASE WHEN x.rol_cero = 'PRINCIPAL' AND x.linea_activa = 1 THEN 1 ELSE 0 END,
               'PROPUESTO', x.causa_id, CASE WHEN x.causa_id IS NULL THEN NULL ELSE x.puntaje END, x.sesion_id, x.interr_id, x.interv_id, 'SISTEMA'
        FROM #s x;
        SET @paros_nuevos = @@ROWCOUNT;

        UPDATE s SET paro_id = n.paro_id FROM dbo.SesionesMarcha s JOIN #pn n ON n.sesion_id = s.sesion_id WHERE s.paro_id IS NULL;

        -- ---------- 3) paros de caja o planta desde interrupciones ----------
        INSERT INTO dbo.Paros (alcance, planta_id, linea_id, caja_id, inicio, fin, conectado, detiene_linea, estado, causa_sugerida_id, puntaje_firma,
                               interrupcion_id, origen)
        OUTPUT inserted.paro_id, CAST(NULL AS BIGINT) INTO #pn (paro_id, sesion_id)
        SELECT CASE i.clase WHEN 'ENERGIA_CAJA' THEN 'CAJA' ELSE 'PLANTA' END, i.planta_id,
               CASE i.clase WHEN 'ENERGIA_CAJA' THEN i.linea_id END, CASE i.clase WHEN 'ENERGIA_CAJA' THEN i.caja_id END,
               CAST(i.inicio AS DATETIME2(0)), CAST(i.fin AS DATETIME2(0)), 0, CASE WHEN i.tomas_en_marcha > 0 THEN 1 ELSE 0 END, 'PROPUESTO',
               CASE WHEN i.clase LIKE 'ENERGIA%' THEN @c_corte ELSE @c_wifi END, CASE WHEN i.clase LIKE 'ENERGIA%' THEN 90 ELSE 70 END,
               i.interrupcion_id, 'SISTEMA'
        FROM dbo.InterrupcionesEnergiaRed i
        WHERE i.clase IN ('ENERGIA_CAJA', 'ENERGIA_PLANTA', 'RED_TOTAL') AND i.inicio >= @desde AND i.inicio < @hasta
          AND NOT (i.clase = 'ENERGIA_CAJA' AND i.caja_id IS NULL)
          AND NOT EXISTS (SELECT 1 FROM dbo.Paros p WHERE p.interrupcion_id = i.interrupcion_id AND p.alcance IN ('CAJA', 'LINEA', 'PLANTA'));
        SET @paros_int = @@ROWCOUNT;

        UPDATE p SET fin = CAST(i.fin AS DATETIME2(0))
        FROM dbo.Paros p JOIN dbo.InterrupcionesEnergiaRed i ON i.interrupcion_id = p.interrupcion_id
        WHERE p.alcance IN ('CAJA', 'LINEA', 'PLANTA') AND p.fin IS NULL AND i.fin IS NOT NULL AND i.fin >= p.inicio;
        SET @paros_cerrados += @@ROWCOUNT;

        -- ---------- 4) advertencias ----------
        CREATE TABLE #adv (equipo_id UNIQUEIDENTIFIER, toma_id UNIQUEIDENTIFIER, instante DATETIME2(3), valor_id SMALLINT, evento_id BIGINT,
                           detalle NVARCHAR(600), prioridad VARCHAR(6));

        -- 4a) posible sedimentacion: arranque con pico >= factor x pico tipico del CERO
        INSERT INTO #adv (equipo_id, toma_id, instante, valor_id, evento_id, detalle, prioridad)
        SELECT q.equipo_id, q.toma_id, q.instante, @a_sed, q.evento_id,
               CONCAT(N'Posible sedimentacion: pico de arranque de ', CAST(q.pico / 100.0 AS DECIMAL(9, 2)), N' A, ',
                      CAST(q.pico / NULLIF(q.base, 0) AS DECIMAL(9, 2)), N' veces su pico tipico (factor ', CAST(q.factor AS DECIMAL(6, 2)), N').'), 'ALTA'
        FROM (
            SELECT eq.equipo_id, tm.toma_id, ev.instante, ev.evento_id, CAST(ev.valor_despues AS FLOAT) AS pico, b.base, f.factor,
                   ROW_NUMBER() OVER (PARTITION BY eq.equipo_id ORDER BY ev.instante) AS rn
            FROM dbo.EventosInversor ev
            JOIN dbo.Equipos eq ON eq.equipo_num = ev.equipo_num
            LEFT JOIN dbo.Tomas tm ON tm.toma_num = ev.toma_num
            LEFT JOIN dbo.Inversores iv ON iv.inversor_num = ev.inversor_num
            CROSS APPLY (SELECT AVG(CAST(s.arranque_pico_ca AS FLOAT)) AS base, COUNT(*) AS n
                         FROM dbo.SesionesMarcha s
                         WHERE s.equipo_num = ev.equipo_num AND s.estado IN ('ASIGNADA', 'ASOCIADA_A_MANO') AND s.arranque_pico_ca IS NOT NULL
                           AND s.inicio < ev.instante AND s.inicio >= DATEADD(DAY, -@hist_dias, ev.instante)) b
            CROSS APPLY (SELECT TRY_CAST(COALESCE(
                            (SELECT TOP (1) ph.valor FROM dbo.ParametrosHistorial ph WHERE ph.clave = 'SEDIM_PICO_FACTOR' AND ph.ambito = 'EQUIPO'
                                AND ph.ambito_id = CAST(eq.equipo_id AS VARCHAR(40)) AND ph.vigente_desde <= ev.instante
                                AND (ph.vigente_hasta IS NULL OR ph.vigente_hasta > ev.instante) ORDER BY ph.vigente_desde DESC),
                            (SELECT TOP (1) ph.valor FROM dbo.ParametrosHistorial ph WHERE ph.clave = 'SEDIM_PICO_FACTOR' AND ph.ambito = 'INVERSOR'
                                AND ph.ambito_id = CAST(iv.inversor_id AS VARCHAR(40)) AND ph.vigente_desde <= ev.instante
                                AND (ph.vigente_hasta IS NULL OR ph.vigente_hasta > ev.instante) ORDER BY ph.vigente_desde DESC),
                            (SELECT TOP (1) ph.valor FROM dbo.ParametrosHistorial ph WHERE ph.clave = 'SEDIM_PICO_FACTOR' AND ph.ambito = 'MODELO_INVERSOR'
                                AND ph.ambito_id = CAST(iv.modelo_inversor_id AS VARCHAR(40)) AND ph.vigente_desde <= ev.instante
                                AND (ph.vigente_hasta IS NULL OR ph.vigente_hasta > ev.instante) ORDER BY ph.vigente_desde DESC),
                            dbo.fn_vx_parametro('SEDIM_PICO_FACTOR', 'GLOBAL', NULL, ev.instante)) AS FLOAT) AS factor) f
            WHERE ev.tipo = 'ARRANQUE' AND ev.instante >= @desde AND ev.instante < @hasta AND ev.valor_despues IS NOT NULL
              AND b.n >= @muestras AND b.base > 0 AND f.factor > 0 AND ev.valor_despues >= f.factor * b.base
              AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.evento_id = ev.evento_id AND c.tipo = 'ADVERTENCIA')
              AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.equipo_id = eq.equipo_id AND c.tipo = 'ADVERTENCIA'
                              AND c.advertencia_valor_id = @a_sed AND c.estado <> 'CERRADO')
        ) q
        WHERE q.rn = 1;

        -- 4b) RECALENTAMIENTO, SOBRECORRIENTE y PICO_VOLTAJE: la lectura supera el umbral maximo vigente del inversor
        INSERT INTO #adv (equipo_id, toma_id, instante, valor_id, evento_id, detalle, prioridad)
        SELECT m.equipo_id, m.toma_id, m.instante, m.valor_id, NULL,
               CONCAT(m.nombre, N': ', CAST(m.maximo AS DECIMAL(12, 2)), N' ', m.unidad, N' supera el umbral de ', CAST(m.umbral AS DECIMAL(12, 2)), N' ', m.unidad, N'.'),
               m.prioridad
        FROM (
            SELECT v.equipo_id, v.toma_id, v.instante, v.valor_id, v.nombre, v.unidad, v.maximo, v.umbral, v.prioridad,
                   ROW_NUMBER() OVER (PARTITION BY v.equipo_id, v.valor_id ORDER BY v.instante) AS rn
            FROM (
                SELECT eq.equipo_id, tm.toma_id, li.instante, k.valor_id, k.nombre, va.unidad, k.prioridad,
                       CASE k.col WHEN 'T' THEN li.temp_motor_max_dc WHEN 'C' THEN li.corr_max_ca WHEN 'V' THEN li.bus_dc_prom_v END * va.escala AS maximo,
                       u.umbral_max AS umbral
                FROM dbo.LecturasInversor5min li
                JOIN dbo.Equipos eq ON eq.equipo_num = li.equipo_num
                LEFT JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num
                JOIN dbo.Inversores iv ON iv.inversor_num = li.inversor_num
                CROSS APPLY (VALUES ('T', @a_calor, N'Temperatura del motor', 'TEMPERATURA_MOT', 'ALTA'),
                                    ('C', @a_corr, N'Corriente del motor', 'CORRIENTE_MOTOR', 'ALTA'),
                                    ('V', @a_volt, N'Voltaje del bus DC', 'BUS_DC', 'NORMAL')) k (col, valor_id, nombre, codigo, prioridad)
                JOIN dbo.Variables va ON va.codigo = k.codigo
                CROSS APPLY dbo.fn_vx_umbral(iv.inversor_id, va.variable_id, li.instante) u
                WHERE li.instante >= @desde AND li.instante < @hasta AND k.valor_id IS NOT NULL
                  AND u.habilitado = 1 AND u.umbral_max IS NOT NULL
                  AND CASE k.col WHEN 'T' THEN li.temp_motor_max_dc WHEN 'C' THEN li.corr_max_ca WHEN 'V' THEN li.bus_dc_prom_v END * va.escala > u.umbral_max
            ) v
            WHERE NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.equipo_id = v.equipo_id AND c.tipo = 'ADVERTENCIA'
                              AND c.advertencia_valor_id = v.valor_id AND c.estado <> 'CERRADO')
        ) m
        WHERE m.rn = 1;

        CREATE TABLE #an (cambio_id UNIQUEIDENTIFIER, equipo_id UNIQUEIDENTIFIER, valor_id SMALLINT, detectado_en DATETIME2(3));
        INSERT INTO dbo.CambiosEstado (equipo_id, toma_id, tipo, detectado_en, prioridad, estado, detalle, advertencia_valor_id, evento_id, refuerzos)
        OUTPUT inserted.cambio_id, inserted.equipo_id, inserted.advertencia_valor_id, inserted.detectado_en INTO #an (cambio_id, equipo_id, valor_id, detectado_en)
        SELECT a.equipo_id, a.toma_id, 'ADVERTENCIA', a.instante, a.prioridad, 'PENDIENTE', a.detalle, a.valor_id, a.evento_id,
               CASE WHEN a.valor_id = @a_sed THEN 0 END
        FROM #adv a;
        SET @adv_nuevas = @@ROWCOUNT;

        -- Marca "revisar antes de usar" con cada posible sedimentacion
        UPDATE eq
        SET revisar_antes_uso = 1, revisar_cambio_id = n.cambio_id, revisar_desde = CAST(n.detectado_en AS DATETIME2(0))
        FROM dbo.Equipos eq JOIN #an n ON n.equipo_id = eq.equipo_id AND n.valor_id = @a_sed
        WHERE eq.revisar_antes_uso = 0;
        SET @marcas = @@ROWCOUNT;

        -- Refuerzos (0-3) de cada posible sedimentacion abierta, recalculados
        UPDATE c
        SET refuerzos = z.r1 + z.r2 + z.r3
        FROM dbo.CambiosEstado c
        JOIN dbo.EventosInversor ev ON ev.evento_id = c.evento_id
        CROSS APPLY (SELECT TOP (1) s.fin, s.fin_motivo FROM dbo.SesionesMarcha s
                     WHERE s.equipo_num = ev.equipo_num AND s.inicio >= DATEADD(MINUTE, -@tol_min, ev.instante) AND s.inicio <= DATEADD(MINUTE, @tol_min, ev.instante)
                     ORDER BY ABS(DATEDIFF(SECOND, s.inicio, ev.instante))) ss
        CROSS APPLY (SELECT CAST(CASE WHEN ss.fin_motivo = 'DESCONEXION' THEN 1 ELSE 0 END AS INT) AS r1,
                            CAST(CASE WHEN ss.fin IS NOT NULL AND ss.fin >= DATEADD(MINUTE, @sed_min, ev.instante) AND ss.fin <= DATEADD(MINUTE, @sed_max, ev.instante) THEN 1 ELSE 0 END AS INT) AS r2,
                            CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.EventosPostura ep WHERE ep.equipo_id = c.equipo_id AND ep.postura = 'ACOSTADO'
                                                   AND ep.inicio >= ev.instante AND ep.inicio <= DATEADD(MINUTE, @sed_max, ISNULL(ss.fin, @hasta))) THEN 1 ELSE 0 END AS INT) AS r3) z
        WHERE c.tipo = 'ADVERTENCIA' AND c.advertencia_valor_id = @a_sed AND c.estado <> 'CERRADO'
          AND ISNULL(c.refuerzos, 255) <> z.r1 + z.r2 + z.r3;
        SET @refuerzos = @@ROWCOUNT;

        -- Enlace de cada advertencia de sedimentacion abierta con el primer paro posterior del CERO
        UPDATE c SET paro_id = p.paro_id
        FROM dbo.CambiosEstado c
        CROSS APPLY (SELECT TOP (1) pp.paro_id FROM dbo.Paros pp
                     WHERE pp.equipo_id = c.equipo_id AND pp.inicio >= CAST(c.detectado_en AS DATETIME2(0))
                       AND pp.inicio <= DATEADD(HOUR, @ventana_h, c.detectado_en) ORDER BY pp.inicio) p
        WHERE c.tipo = 'ADVERTENCIA' AND c.advertencia_valor_id = @a_sed AND c.estado <> 'CERRADO' AND c.paro_id IS NULL;
        UPDATE p SET cambio_id = c.cambio_id
        FROM dbo.Paros p JOIN dbo.CambiosEstado c ON c.paro_id = p.paro_id AND c.tipo = 'ADVERTENCIA'
        WHERE p.cambio_id IS NULL;

        IF @paros_nuevos + @paros_int + @paros_cerrados + @adv_nuevas + @refuerzos > 0
        BEGIN
            DECLARE @resumen NVARCHAR(300) = CONCAT(@paros_nuevos, N' paros de equipo, ', @paros_int, N' de caja o planta, ', @paros_cerrados,
                                                    N' cerrados, ', @adv_nuevas, N' advertencias (', @desde, N' a ', @hasta, N')');
            DECLARE @nuevo NVARCHAR(MAX) = (SELECT @paros_nuevos AS paros_nuevos, @paros_int AS paros_interrupcion, @paros_cerrados AS paros_cerrados,
                                                   @adv_nuevas AS advertencias_nuevas, @refuerzos AS refuerzos_actualizados, @marcas AS marcas_revisar
                                            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
            INSERT INTO dbo.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_nuevo, detalle, motivo)
            VALUES (NULL, NULL, 'PARO_REVISAR', 'Paros', NULL, 'EXITO', @contexto, @nuevo, @resumen, @resumen);
        END

        COMMIT TRANSACTION;

        SELECT @paros_nuevos AS paros_nuevos, @paros_cerrados AS paros_cerrados, @paros_int AS paros_interrupcion,
               @adv_nuevas AS advertencias_nuevas, @refuerzos AS refuerzos_actualizados, @marcas AS marcas_revisar, CAST(0 AS BIT) AS ocupado;

        SELECT p.paro_id, p.alcance, p.equipo_id, p.caja_id, p.inicio, p.fin, p.conectado, p.rol_cero, p.detiene_linea,
               p.causa_sugerida_id, k.codigo AS causa_sugerida, p.puntaje_firma, p.sesion_id, p.interrupcion_id, p.intervencion_id
        FROM #pn n JOIN dbo.Paros p ON p.paro_id = n.paro_id LEFT JOIN dbo.CausasParo k ON k.causa_id = p.causa_sugerida_id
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
