SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_cambios_estado_detectar.sql
-- [V039] Revisa cada CERO por su SONDA (ultima lectura atribuida: LecturasInversor5min.equipo_num); el listado TomaInversorHistorial ya no decide.
-- (antes, V013: cada toma con CERO vigente) Lo llama el backend cada 5 min
-- y al abrir la lista de la consola. Re-ejecutable: no duplica avisos.
--
-- "Ahora" = la lectura mas reciente de toda la planta (no el reloj).
-- Clave CAMBIO_ESTADO_SIN_DATOS_MIN (30). Senales del CERO de la toma:
--   inversor = cualquier variable salvo TEMPERATURA_MOT y NIVEL_BATERIA
--   sonda    = TEMPERATURA_MOT
--   inversor si, sonda si  -> conectado y trabajando (nada)
--   inversor no, sonda si  -> conectado y apagado (nada, no es alerta)
--   inversor si, sonda no  -> aviso SONDA, prioridad ALTA
--   todo calla             -> aviso SIN_DATOS, prioridad ALTA (si toda la
--                             planta hubiera callado no habria "ahora" mas
--                             reciente: eso es un corte, ver abajo)
-- Cierre: si el CERO vuelve a enviar, el aviso abierto se cierra (SISTEMA).
-- Reemplazo: si otro CERO entro en la toma (consola), el anterior queda
--   REEMPLAZADO / RETIRADO por SISTEMA, sin alerta, y sus avisos abiertos se
--   cierran como RETIRADO (salvo que siga en otra toma).
-- [S2] Cortes: este procedimiento YA NO escribe cortes (V022). Al terminar llama a dbo.sp_vx_interrupciones_revisar, que
--   escribe InterrupcionesEnergiaRed / EventosTension; dbo.CortesEnergia es ahora una vista de las de clase ENERGIA_PLANTA.
--   cortes_nuevos = cortes de planta nuevos de esa revision.
-- [S2] Las senales salen de las dos fuentes: dbo.Mediciones (piloto) y la tabla ancha dbo.LecturasInversor5min (por
--   equipo_num; sonda = ventanas con temp_motor_prom_dc).
-- [V042] Paso 3: no crea avisos (SIN_DATOS ni SONDA) para un CERO cuyo REEMPLAZADO mas reciente tiene detectado_en >= su ultima lectura (ult_lect/ult_inv/ult_sonda).
-- [V040] INCREMENTAL. Marca de agua en ConfiguracionSistema 'DETECTOR_RELEVOS_HASTA' (ISO 126, = "ahora" ya procesado) y margen
--   'DETECTOR_RELEVOS_MARGEN_MIN' (60). Los pasos 1-3 (cierres y avisos) salen del ESTADO ACTUAL de cada CERO (ultima senal vs limite) y se
--   buscan por indice: no dependen de la historia. El paso 4 (relevos) solo acepta la sonda B que aparece DESPUES de (marca - margen); lo anterior
--   ya se proceso (y el NOT EXISTS por detectado_en evita duplicar). La marca avanza en la MISMA transaccion y nunca retrocede.
--   Lecturas tardias: la tabla no tiene fecha de insercion; una lectura que llega con instante anterior a (marca - margen) NO se vuelve a mirar
--   (riesgo documentado): recuperar con @completo = 1. Sin marca (primera vez) recorre todo.
-- Parametros: @completo = 1 ignora la marca (recorrido total, como antes); @hasta limita el "ahora" (guiones de minado dia a dia).
-- Devuelve: referencia, clave_min, nuevos, cerrados, reemplazos, cortes_nuevos, marca_previa, ventana_desde.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_cambios_estado_detectar
    @completo BIT = 0,
    @hasta DATETIME2(3) = NULL
-- [11/12/2026] Modo demo (dbo.fn_vx_modo_demo() = 1): cada linea se evalua solo hasta su corte de linea (dbo.fn_vx_corte_lineas): lo posterior no genera alarmas. Modo 0: sin cambios.
--   El «ahora» de cada CERO (y su umbral de silencio) se recorta al corte de la linea de su ultima toma.
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @clave INT = ISNULL((SELECT TRY_CAST(valor AS INT) FROM dbo.ConfiguracionSistema WHERE clave = 'CAMBIO_ESTADO_SIN_DATOS_MIN'), 30);
    IF @clave IS NULL OR @clave < 1 SET @clave = 30;

    DECLARE @temp UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'TEMPERATURA_MOT');
    DECLARE @bat  UNIQUEIDENTIFIER = (SELECT variable_id FROM dbo.Variables WHERE codigo = 'NIVEL_BATERIA');

    -- "Ahora": ultima lectura de la planta (una busqueda por CERO en IX_Mediciones_Equipo_Tiempo)
    DECLARE @ahora DATETIME2(3) = (
        SELECT MAX(x.t) FROM (
            SELECT MAX(u.event_time) AS t
            FROM dbo.EquiposCero e
            CROSS APPLY (SELECT TOP 1 m.event_time FROM dbo.Mediciones m WHERE m.equipo_id = e.equipo_id ORDER BY m.event_time DESC) u
            UNION ALL
            SELECT MAX(CAST(l.instante AS DATETIME2(3))) FROM dbo.LecturasInversor5min l WHERE l.equipo_num IS NOT NULL) x);
    IF @hasta IS NOT NULL AND @ahora IS NOT NULL AND @hasta < @ahora SET @ahora = @hasta;   -- [V040] tope del "ahora"
    IF @ahora IS NULL
    BEGIN
        SELECT CAST(NULL AS DATETIME2(3)) AS referencia, @clave AS clave_min, 0 AS nuevos, 0 AS cerrados, 0 AS reemplazos, 0 AS cortes_nuevos,
               CAST(NULL AS DATETIME2(3)) AS marca_previa, CAST(NULL AS DATETIME2(3)) AS ventana_desde;
        RETURN;
    END
    DECLARE @limite DATETIME2(3) = DATEADD(MINUTE, -@clave, @ahora);

    -- [V040] Ventana de relevos: (marca - margen) en adelante; NULL = sin limite (completo o primera vez)
    DECLARE @margen INT = ISNULL((SELECT TRY_CAST(valor AS INT) FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_MARGEN_MIN'), 60);
    IF @margen IS NULL OR @margen < 0 SET @margen = 60;
    DECLARE @marca DATETIME2(3) = (SELECT TRY_CONVERT(DATETIME2(3), valor, 126) FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA');
    DECLARE @ini DATETIME2(3) = CASE WHEN ISNULL(@completo, 0) = 1 OR @marca IS NULL THEN NULL ELSE DATEADD(MINUTE, -@margen, @marca) END;

    -- Un solo detector a la vez (temporizador y consola)
    BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @lock INT;
    EXEC @lock = sp_getapplock @Resource = 'vx_cambios_estado', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 20000;
    IF @lock < 0
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50409, N'OCUPADO: otra revision de cambios de estado esta en curso.', 1;
    END

    -- 1) Senales de cada CERO por SONDA [V039]: la toma es donde se leyo su ULTIMA lectura (LecturasInversor5min.equipo_num); el listado
    --    TomaInversorHistorial no decide. Entra todo CERO activo con alguna senal (lectura de la tabla ancha o medicion del piloto).
    CREATE TABLE #v (equipo_id UNIQUEIDENTIFIER PRIMARY KEY, toma_id UNIQUEIDENTIFIER NULL, desde DATETIME2(3), toma_num SMALLINT NULL, ult_lect DATETIME2(3) NULL,
                     ult_inv DATETIME2(3) NULL, ult_sonda DATETIME2(3) NULL, ahora_l DATETIME2(3) NULL, limite_l DATETIME2(3) NULL);
    INSERT INTO #v (equipo_id, toma_id, desde, toma_num, ult_lect, ult_inv, ult_sonda)
    SELECT h.equipo_id, h.toma_id, h.desde, h.toma_num, h.ult_lect,
           (SELECT MAX(x.t) FROM (
                SELECT (SELECT TOP 1 m.event_time FROM dbo.Mediciones m
                         WHERE m.equipo_id = h.equipo_id AND m.event_time <= @ahora
                           AND m.variable_id <> @temp AND (@bat IS NULL OR m.variable_id <> @bat)
                         ORDER BY m.event_time DESC) AS t
                UNION ALL
                SELECT (SELECT MAX(CAST(l.instante AS DATETIME2(3))) FROM dbo.LecturasInversor5min l
                         WHERE l.equipo_num = q.equipo_num AND l.equipo_num IS NOT NULL AND l.instante <= @ahora)) x),
           (SELECT MAX(x.t) FROM (
                SELECT (SELECT TOP 1 m.event_time FROM dbo.Mediciones m
                         WHERE m.equipo_id = h.equipo_id AND m.event_time <= @ahora AND m.variable_id = @temp
                         ORDER BY m.event_time DESC) AS t
                UNION ALL
                SELECT (SELECT MAX(CAST(l.instante AS DATETIME2(3))) FROM dbo.LecturasInversor5min l
                         WHERE l.equipo_num = q.equipo_num AND l.equipo_num IS NOT NULL AND l.instante <= @ahora
                           AND l.temp_motor_prom_dc IS NOT NULL)) x)
    FROM (SELECT e.equipo_id, lt.toma_id, ISNULL(lt.primera, @ahora) AS desde, lt.toma_num, lt.ult_lect
          FROM dbo.EquiposCero e
          OUTER APPLY (SELECT TOP (1) tm.toma_id, l.toma_num, CAST(l.instante AS DATETIME2(3)) AS ult_lect,
                              (SELECT MIN(CAST(p.instante AS DATETIME2(3))) FROM dbo.LecturasInversor5min p WHERE p.equipo_num = l.equipo_num) AS primera
                       FROM dbo.Equipos qq
                       JOIN dbo.LecturasInversor5min l ON l.equipo_num = qq.equipo_num AND l.instante <= @ahora
                       LEFT JOIN dbo.Tomas tm ON tm.toma_num = l.toma_num
                       WHERE qq.equipo_id = e.equipo_id
                       ORDER BY l.instante DESC) lt
          WHERE e.activo = 1) h
    JOIN dbo.Equipos q ON q.equipo_id = h.equipo_id
    WHERE h.toma_num IS NOT NULL OR EXISTS (SELECT 1 FROM dbo.Mediciones m2 WHERE m2.equipo_id = h.equipo_id);

    -- Corte por linea: el «ahora» de cada CERO no pasa del corte de la linea de su ultima toma (modo 0: igual a @ahora)
    UPDATE #v SET ahora_l = @ahora;
    IF dbo.fn_vx_modo_demo() = 1
        UPDATE v SET ahora_l = CASE WHEN k.corte < @ahora THEN k.corte ELSE @ahora END
        FROM #v v JOIN dbo.Tomas tm ON tm.toma_num = v.toma_num JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id
        JOIN dbo.fn_vx_corte_lineas() k ON k.linea_id = cj.linea_id;
    UPDATE #v SET limite_l = DATEADD(MINUTE, -@clave, ahora_l);

    DECLARE @nuevos INT = 0, @cerrados INT = 0, @reemplazos INT = 0, @cortes INT = 0;

    -- 2) Cierres: el CERO volvio a enviar
    UPDATE c SET estado = 'CERRADO', cerrado_por = 'SISTEMA', cerrado_en = v.ahora_l
    FROM dbo.CambiosEstado c
    JOIN #v v ON v.equipo_id = c.equipo_id
    WHERE c.estado <> 'CERRADO'
      AND ((c.tipo = 'SIN_DATOS' AND (v.ult_inv >= v.limite_l OR v.ult_sonda >= v.limite_l))
        OR (c.tipo = 'SONDA' AND v.ult_sonda >= v.limite_l));
    SET @cerrados += @@ROWCOUNT;

    -- 3) Avisos nuevos (uno abierto por CERO y tipo). No se avisa de un CERO recien asignado sin lecturas.
    INSERT INTO dbo.CambiosEstado (equipo_id, toma_id, tipo, detectado_en, ultima_lectura, prioridad, estado, detalle)
    SELECT v.equipo_id, v.toma_id, x.tipo, v.ahora_l, x.ultima, 'ALTA', 'PENDIENTE', x.detalle
    FROM #v v
    CROSS APPLY (
        SELECT 'SIN_DATOS' AS tipo,
               CASE WHEN v.ult_inv IS NULL OR v.ult_sonda > v.ult_inv THEN v.ult_sonda ELSE v.ult_inv END AS ultima,
               N'Dejo de enviar sin reemplazo: no llegan ni el inversor ni la sonda.' AS detalle
        WHERE ISNULL(v.ult_inv, '19000101') < v.limite_l AND ISNULL(v.ult_sonda, '19000101') < v.limite_l
        UNION ALL
        SELECT 'SONDA', v.ult_sonda,
               N'Llega el inversor pero no la temperatura: sonda sin conectar o danada.'
        WHERE v.ult_inv >= v.limite_l AND ISNULL(v.ult_sonda, '19000101') < v.limite_l
    ) x
    WHERE NOT (v.ult_inv IS NULL AND v.ult_sonda IS NULL AND v.desde >= v.limite_l)   -- recien asignado, aun sin lecturas
      AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.equipo_id = v.equipo_id AND c.tipo = x.tipo AND c.estado <> 'CERRADO')
      -- [V042] No se avisa de un CERO ya REEMPLAZADO que no volvio a leerse despues (el paso 4 cerro sus avisos como RETIRADO; sin esto
      --        la siguiente corrida le crearia un SIN_DATOS que nadie cierra). Si vuelve a leerse despues del reemplazo, es un CERO normal.
      AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado rr
                      WHERE rr.equipo_id = v.equipo_id AND rr.tipo = 'REEMPLAZADO'
                        AND rr.detectado_en >= ISNULL(v.ult_lect,  '19000101')
                        AND rr.detectado_en >= ISNULL(v.ult_inv,   '19000101')
                        AND rr.detectado_en >= ISNULL(v.ult_sonda, '19000101'));
    SET @nuevos += @@ROWCOUNT;

    -- 4) Reemplazos por SONDA [V039]: la ultima lectura del CERO A fue en la toma T y despues otra sonda B (otro CERO) aparece leyendo en esa misma
    --    toma T: A queda REEMPLAZADO / RETIRADO. Sin ventanas fijas: la senal es la propia lectura de B. Si A volviera a leerse, deja de ser el ultimo.
    INSERT INTO dbo.CambiosEstado (equipo_id, toma_id, tipo, detectado_en, ultima_lectura, prioridad, estado, motivo,
                                   detalle, clasificado_por, clasificado_en, cerrado_por, cerrado_en, historial_id)
    SELECT a.equipo_id, a.toma_id, 'REEMPLAZADO', b.instante, a.ult_lect,
           'NORMAL', 'CERRADO', 'RETIRADO',
           N'Reemplazado por ' + b.codigo + N' en la toma: queda apagado / retirado.',
           'SISTEMA', b.instante, 'SISTEMA', b.instante, NULL
    FROM #v a
    CROSS APPLY (SELECT TOP 1 CAST(l.instante AS DATETIME2(3)) AS instante, qb.codigo
                 FROM dbo.LecturasInversor5min l
                 JOIN dbo.Equipos qb ON qb.equipo_num = l.equipo_num
                 JOIN dbo.EquiposCero eb ON eb.equipo_id = qb.equipo_id
                 WHERE l.toma_num = a.toma_num AND l.instante > a.ult_lect AND l.instante <= @ahora
                   AND l.equipo_num IS NOT NULL AND qb.equipo_id <> a.equipo_id
                 ORDER BY l.instante) b
    WHERE a.toma_num IS NOT NULL AND a.ult_lect IS NOT NULL
      AND (@ini IS NULL OR b.instante > @ini)   -- [V040] solo relevos que aparecen dentro de la ventana (los anteriores ya se procesaron)
      AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.equipo_id = a.equipo_id AND c.tipo = 'REEMPLAZADO' AND c.detectado_en = b.instante);
    SET @reemplazos = @@ROWCOUNT;

    -- Sus avisos abiertos: retirado por SISTEMA (si no esta vigente en ninguna toma)
    IF @reemplazos > 0
    BEGIN
        UPDATE c SET estado = 'CERRADO', motivo = ISNULL(c.motivo, 'RETIRADO'),
                     clasificado_por = ISNULL(c.clasificado_por, 'SISTEMA'), clasificado_en = ISNULL(c.clasificado_en, r.detectado_en),
                     cerrado_por = 'SISTEMA', cerrado_en = r.detectado_en
        FROM dbo.CambiosEstado c
        CROSS APPLY (SELECT MAX(x.detectado_en) AS detectado_en FROM dbo.CambiosEstado x
                     WHERE x.equipo_id = c.equipo_id AND x.tipo = 'REEMPLAZADO') r
        WHERE c.estado <> 'CERRADO' AND c.tipo <> 'REEMPLAZADO' AND r.detectado_en >= c.detectado_en
          AND NOT EXISTS (SELECT 1 FROM dbo.LecturasInversor5min l JOIN dbo.Equipos q2 ON q2.equipo_num = l.equipo_num
                          WHERE q2.equipo_id = c.equipo_id AND l.instante > r.detectado_en AND l.instante <= @ahora);   -- [V039] por sonda: sigue sin leerse
        SET @cerrados += @@ROWCOUNT;
    END

    -- 5) [S2] Los cortes ya no se escriben aqui: ver dbo.sp_vx_interrupciones_revisar (despues del COMMIT)
    IF EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'CORTES_REVISADO_HASTA')
        UPDATE dbo.ConfiguracionSistema SET valor = CONVERT(NVARCHAR(30), @ahora, 126), actualizado_en = SYSUTCDATETIME()
        WHERE clave = 'CORTES_REVISADO_HASTA';
    ELSE
        INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
        VALUES ('CORTES_REVISADO_HASTA', CONVERT(NVARCHAR(30), @ahora, 126),
                N'Referencia de la ultima revision de cambios de estado (lo escribe sp_vx_cambios_estado_detectar).', 1);

    -- [V040] Marca de agua: misma transaccion que los avisos; solo avanza
    IF @marca IS NULL OR @ahora > @marca
    BEGIN
        IF EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_HASTA')
            UPDATE dbo.ConfiguracionSistema SET valor = CONVERT(NVARCHAR(30), @ahora, 126), actualizado_en = SYSUTCDATETIME()
            WHERE clave = 'DETECTOR_RELEVOS_HASTA';
        ELSE
            INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
            VALUES ('DETECTOR_RELEVOS_HASTA', CONVERT(NVARCHAR(30), @ahora, 126),
                    N'Marca de agua del detector de relevos (V040): ultimo instante ya procesado. Lo escribe sp_vx_cambios_estado_detectar; @completo = 1 la ignora.', 1);
    END

    COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    -- Interrupciones de energia y red y bajones (V022): fuera de la transaccion de los avisos
    EXEC dbo.sp_vx_interrupciones_revisar @planta_nuevas = @cortes OUTPUT, @silencioso = 1;

    SELECT @ahora AS referencia, @clave AS clave_min, @nuevos AS nuevos, @cerrados AS cerrados,
           @reemplazos AS reemplazos, @cortes AS cortes_nuevos, @marca AS marca_previa, @ini AS ventana_desde;
END
GO
