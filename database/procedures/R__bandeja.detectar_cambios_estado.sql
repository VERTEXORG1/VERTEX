SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- CAMBIOS 14/12 rendimiento: el corte por sistema (modo demo) busca la ultima lectura por inversor y por caja con TOP (1) sobre los indices (antes MAX sobre todo el rango, ~1 s); mismo valor.
-- ============================================================
-- R__bandeja.detectar_cambios_estado.sql   (F07, esquema nuevo v2; requiere V051, V052, V053, sistema.Parametros)
-- ESCRITA, SIN APLICAR. Version v2 de dbo.sp_vx_cambios_estado_detectar. Misma logica: revisa cada CERO por su SONDA (ultima lectura atribuida,
-- red.LecturasInversor5Min.equipo_num). Lo llama el backend cada 5 min y al abrir la Bandeja. Re-ejecutable: no duplica avisos.
-- FIRMA: igual (@completo, @hasta). Resultado: referencia, clave_min, nuevos, cerrados, reemplazos, cortes_nuevos, marca_previa, ventana_desde.
-- MEDICIONES ELIMINADA: todas las senales salen de red.LecturasInversor5Min (inversor = ultima ventana del equipo; sonda = ultima ventana con temp_motor_prom_dc).
-- "Ahora" = la lectura mas reciente de la planta. Clave CAMBIO_ESTADO_SIN_DATOS_MIN (30):
--   inversor si, sonda si -> nada | inversor no, sonda si -> CERO parado, nada (sin aviso) | inversor si, sonda no -> aviso SONDA, ALTA
--   todo calla -> aviso SIN_DATOS, ALTA. Cierre: si el CERO vuelve a enviar, el aviso abierto se cierra (SISTEMA).
--   Reemplazo: si otro CERO empieza a leer en el MISMO INVERSOR donde el anterior dio su ultima lectura, el anterior queda REEMPLAZADO / RETIRADO.
-- Los avisos LECT_SIN_IDENT (lecturas sin sonda de un CERO doble, modo AUXILIAR / DESOCUPANDO / OPERACION) NO los crea ni los cierra este procedimiento:
--   los crea la captura y los resuelve bandeja.reatribuir_lecturas_huerfanas (al volver la sonda). Aqui el cierre masivo por reemplazo los excluye (CHECK de resuelto_en).
-- INCREMENTAL (V040): marca de agua DETECTOR_RELEVOS_HASTA y margen DETECTOR_RELEVOS_MARGEN_MIN (60) en sistema.Parametros; @completo = 1 la ignora.
-- Modo demo (parametro MODO_DEMO_SIN_SELLO = 1): cada sistema se evalua solo hasta su corte (ultima lectura de sus inversores o cajas); modo 0: sin recorte.
-- Cambios de esquema: punto -> inversor_num; caja_id -> caja_num (Inversores.caja_num); EquiposCero -> planta.Equipos + planta.TiposEquipo.grupo = 'CERO'; historial_id -> movimiento_num (NULL).
-- Al terminar llama a red.detectar_interrupciones (escribe red.EventosRed).
-- DUDA DE DISENO: las marcas CORTES_REVISADO_HASTA y DETECTOR_RELEVOS_HASTA se escriben con UPDATE directo del valor de la fila abierta de sistema.Parametros
--   (como antes ConfiguracionSistema, sin historial). El trigger TR_v2_Parametros_no_alterar lo permite SOLO en modo demo (dbo.fn_vx_modo_demo() = 1).
--   Recomendacion: antes de pasar a real, sacar las marcas de operacion de sistema.Parametros (tabla/columna de marcas) o exentar las claves solo_lectura de operacion.
-- ============================================================
CREATE OR ALTER PROCEDURE bandeja.detectar_cambios_estado
    @completo BIT = 0,
    @hasta DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    -- Parametros GLOBAL vigentes (una lectura)
    DECLARE @t0 DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @par TABLE (clave VARCHAR(80) NOT NULL PRIMARY KEY, valor NVARCHAR(2000) NULL);
    INSERT INTO @par (clave, valor)
    SELECT p.clave, p.valor FROM sistema.Parametros p
    WHERE p.ambito = 'GLOBAL' AND p.ambito_id IS NULL AND p.vigente_desde <= @t0 AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t0)
      AND p.clave IN ('CAMBIO_ESTADO_SIN_DATOS_MIN', 'DETECTOR_RELEVOS_MARGEN_MIN', 'DETECTOR_RELEVOS_HASTA', 'MODO_DEMO_SIN_SELLO');

    DECLARE @clave INT = ISNULL(TRY_CAST((SELECT valor FROM @par WHERE clave = 'CAMBIO_ESTADO_SIN_DATOS_MIN') AS INT), 30);
    IF @clave IS NULL OR @clave < 1 SET @clave = 30;
    DECLARE @demo BIT = CASE WHEN (SELECT valor FROM @par WHERE clave = 'MODO_DEMO_SIN_SELLO') = N'1' THEN 1 ELSE 0 END;

    -- "Ahora": ultima lectura atribuida de la planta
    DECLARE @ahora DATETIME2(3) = (SELECT MAX(CAST(l.instante AS DATETIME2(3))) FROM red.LecturasInversor5Min l WHERE l.equipo_num IS NOT NULL);
    IF @hasta IS NOT NULL AND @ahora IS NOT NULL AND @hasta < @ahora SET @ahora = @hasta;   -- [V040] tope del "ahora"
    IF @ahora IS NULL
    BEGIN
        SELECT CAST(NULL AS DATETIME2(3)) AS referencia, @clave AS clave_min, 0 AS nuevos, 0 AS cerrados, 0 AS reemplazos, 0 AS cortes_nuevos,
               CAST(NULL AS DATETIME2(3)) AS marca_previa, CAST(NULL AS DATETIME2(3)) AS ventana_desde;
        RETURN;
    END

    -- [V040] Ventana de relevos: (marca - margen) en adelante; NULL = sin limite (completo o primera vez)
    DECLARE @margen INT = ISNULL(TRY_CAST((SELECT valor FROM @par WHERE clave = 'DETECTOR_RELEVOS_MARGEN_MIN') AS INT), 60);
    IF @margen IS NULL OR @margen < 0 SET @margen = 60;
    DECLARE @marca DATETIME2(3) = TRY_CONVERT(DATETIME2(3), (SELECT valor FROM @par WHERE clave = 'DETECTOR_RELEVOS_HASTA'), 126);
    DECLARE @ini DATETIME2(3) = CASE WHEN ISNULL(@completo, 0) = 1 OR @marca IS NULL THEN NULL ELSE DATEADD(MINUTE, -@margen, @marca) END;

    -- Corte por sistema (modo demo): ultima lectura de sus inversores o de sus cajas
    DECLARE @corte TABLE (sistema_id SMALLINT NOT NULL PRIMARY KEY, corte DATETIME2(0) NOT NULL);
    IF @demo = 1
        INSERT INTO @corte (sistema_id, corte)
        SELECT s.sistema_id,
               ISNULL((SELECT MAX(z.i) FROM (SELECT MAX(m.i) AS i      -- ultima lectura por inversor / por caja con busqueda en IX_LectInv5_inversor / IX_LectNodo5_caja_instante
                                             FROM red.Inversores iv
                                             JOIN red.Cajas c ON c.caja_num = iv.caja_num
                                             CROSS APPLY (SELECT TOP (1) li.instante AS i FROM red.LecturasInversor5Min li
                                                          WHERE li.inversor_num = iv.inversor_num ORDER BY li.instante DESC) m
                                             WHERE c.sistema_id = s.sistema_id
                                             UNION ALL
                                             SELECT MAX(m.i)
                                             FROM red.Cajas c
                                             CROSS APPLY (SELECT TOP (1) n.instante AS i FROM red.LecturasNodo5Min n
                                                          WHERE n.caja_num = c.caja_num ORDER BY n.instante DESC) m
                                             WHERE c.sistema_id = s.sistema_id) z), '0001-01-01')
        FROM planta.Sistemas s;

    DECLARE @limite DATETIME2(3) = DATEADD(MINUTE, -@clave, @ahora);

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

    -- 1) Senales de cada CERO por SONDA: el inversor es donde se leyo su ULTIMA lectura (LecturasInversor5min.equipo_num).
    CREATE TABLE #v (equipo_num SMALLINT NOT NULL PRIMARY KEY, inversor_num SMALLINT NOT NULL, caja_num SMALLINT NULL, desde DATETIME2(3) NULL,
                     ult_lect DATETIME2(3) NULL, ult_inv DATETIME2(3) NULL, ult_sonda DATETIME2(3) NULL, ahora_l DATETIME2(3) NULL, limite_l DATETIME2(3) NULL);
    INSERT INTO #v (equipo_num, inversor_num, caja_num, desde, ult_lect, ult_inv, ult_sonda)
    SELECT e.equipo_num, lt.inversor_num, iv.caja_num, ISNULL(lt.primera, @ahora), lt.ult_lect,
           (SELECT MAX(CAST(l.instante AS DATETIME2(3))) FROM red.LecturasInversor5Min l
             WHERE l.equipo_num = e.equipo_num AND l.instante <= @ahora),
           (SELECT MAX(CAST(l.instante AS DATETIME2(3))) FROM red.LecturasInversor5Min l
             WHERE l.equipo_num = e.equipo_num AND l.instante <= @ahora AND l.temp_motor_prom_dc IS NOT NULL)
    FROM planta.Equipos e
    JOIN planta.TiposEquipo te ON te.tipo_equipo_num = e.tipo_equipo_num AND te.grupo = 'CERO'
    CROSS APPLY (SELECT TOP (1) l.inversor_num, CAST(l.instante AS DATETIME2(3)) AS ult_lect,
                        (SELECT MIN(CAST(p.instante AS DATETIME2(3))) FROM red.LecturasInversor5Min p WHERE p.equipo_num = e.equipo_num) AS primera
                 FROM red.LecturasInversor5Min l
                 WHERE l.equipo_num = e.equipo_num AND l.instante <= @ahora
                 ORDER BY l.instante DESC) lt
    LEFT JOIN red.Inversores iv ON iv.inversor_num = lt.inversor_num
    WHERE e.activo = 1;

    -- Corte por sistema: el «ahora» de cada CERO no pasa del corte del sistema de su ultimo inversor (modo 0: igual a @ahora)
    UPDATE #v SET ahora_l = @ahora;
    IF @demo = 1
        UPDATE v SET ahora_l = CASE WHEN k.corte < @ahora THEN k.corte ELSE @ahora END
        FROM #v v JOIN red.Cajas cj ON cj.caja_num = v.caja_num JOIN @corte k ON k.sistema_id = cj.sistema_id;
    UPDATE #v SET limite_l = DATEADD(MINUTE, -@clave, ahora_l);

    DECLARE @nuevos INT = 0, @cerrados INT = 0, @reemplazos INT = 0, @cortes INT = 0;

    -- 2) Cierres: el CERO volvio a enviar
    UPDATE c SET estado = 'CERRADO', cerrado_por = 'SISTEMA', cerrado_en = v.ahora_l
    FROM bandeja.AvisosBandeja c
    JOIN #v v ON v.equipo_num = c.equipo_num
    WHERE c.estado <> 'CERRADO'
      AND ((c.tipo = 'SIN_DATOS' AND (v.ult_inv >= v.limite_l OR v.ult_sonda >= v.limite_l))
        OR (c.tipo = 'SONDA' AND v.ult_sonda >= v.limite_l));
    SET @cerrados += @@ROWCOUNT;

    -- 3) Avisos nuevos (uno abierto por CERO y tipo). No se avisa de un CERO recien asignado sin lecturas.
    INSERT INTO bandeja.AvisosBandeja (equipo_num, inversor_num, caja_num, tipo, detectado_en, ultima_lectura, prioridad, estado, detalle, registrado_en)
    SELECT v.equipo_num, v.inversor_num, v.caja_num, x.tipo, v.ahora_l, x.ultima, 'ALTA', 'PENDIENTE', x.detalle, SYSUTCDATETIME()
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
      AND NOT EXISTS (SELECT 1 FROM bandeja.AvisosBandeja c WHERE c.equipo_num = v.equipo_num AND c.tipo = x.tipo AND c.estado <> 'CERRADO')
      -- [V042] No se avisa de un CERO ya REEMPLAZADO que no volvio a leerse despues
      AND NOT EXISTS (SELECT 1 FROM bandeja.AvisosBandeja rr
                      WHERE rr.equipo_num = v.equipo_num AND rr.tipo = 'REEMPLAZADO'
                        AND rr.detectado_en >= ISNULL(v.ult_lect,  '19000101')
                        AND rr.detectado_en >= ISNULL(v.ult_inv,   '19000101')
                        AND rr.detectado_en >= ISNULL(v.ult_sonda, '19000101'));
    SET @nuevos += @@ROWCOUNT;

    -- 4) Reemplazos por SONDA: la ultima lectura del CERO A fue en el inversor I y despues otra sonda B (otro CERO) aparece leyendo en ese mismo inversor I:
    --    A queda REEMPLAZADO / RETIRADO. Sin ventanas fijas: la senal es la propia lectura de B.
    INSERT INTO bandeja.AvisosBandeja (equipo_num, inversor_num, caja_num, tipo, detectado_en, ultima_lectura, prioridad, estado, motivo,
                                  detalle, clasificado_por, clasificado_en, cerrado_por, cerrado_en, registrado_en)
    SELECT a.equipo_num, a.inversor_num, a.caja_num, 'REEMPLAZADO', b.instante, a.ult_lect,
           'NORMAL', 'CERRADO', 'RETIRADO',
           N'Reemplazado por ' + b.codigo + N' en el inversor: queda apagado / retirado.',
           'SISTEMA', b.instante, 'SISTEMA', b.instante, SYSUTCDATETIME()
    FROM #v a
    CROSS APPLY (SELECT TOP 1 CAST(l.instante AS DATETIME2(3)) AS instante, qb.codigo
                 FROM red.LecturasInversor5Min l
                 JOIN planta.Equipos qb ON qb.equipo_num = l.equipo_num
                 JOIN planta.TiposEquipo tb ON tb.tipo_equipo_num = qb.tipo_equipo_num AND tb.grupo = 'CERO'
                 WHERE l.inversor_num = a.inversor_num AND l.instante > a.ult_lect AND l.instante <= @ahora
                   AND l.equipo_num IS NOT NULL AND qb.equipo_num <> a.equipo_num
                 ORDER BY l.instante) b
    WHERE a.ult_lect IS NOT NULL
      AND (@ini IS NULL OR b.instante > @ini)   -- [V040] solo relevos dentro de la ventana
      AND NOT EXISTS (SELECT 1 FROM bandeja.AvisosBandeja c WHERE c.equipo_num = a.equipo_num AND c.tipo = 'REEMPLAZADO' AND c.detectado_en = b.instante);
    SET @reemplazos = @@ROWCOUNT;

    -- Sus avisos abiertos: retirado por SISTEMA (si no sigue leyendose)
    IF @reemplazos > 0
    BEGIN
        UPDATE c SET estado = 'CERRADO', motivo = ISNULL(c.motivo, 'RETIRADO'),
                     clasificado_por = ISNULL(c.clasificado_por, 'SISTEMA'), clasificado_en = ISNULL(c.clasificado_en, r.detectado_en),
                     cerrado_por = 'SISTEMA', cerrado_en = r.detectado_en
        FROM bandeja.AvisosBandeja c
        CROSS APPLY (SELECT MAX(x.detectado_en) AS detectado_en FROM bandeja.AvisosBandeja x
                     WHERE x.equipo_num = c.equipo_num AND x.tipo = 'REEMPLAZADO') r
        WHERE c.estado <> 'CERRADO' AND c.tipo NOT IN ('REEMPLAZADO', 'LECT_SIN_IDENT', 'CONTROL_RESUMEN') AND r.detectado_en >= c.detectado_en
          AND NOT EXISTS (SELECT 1 FROM red.LecturasInversor5Min l
                          WHERE l.equipo_num = c.equipo_num AND l.instante > r.detectado_en AND l.instante <= @ahora);   -- por sonda: sigue sin leerse
        SET @cerrados += @@ROWCOUNT;
    END

    -- 5) Marcas: los cortes no se escriben aqui (ver red.detectar_interrupciones, despues del COMMIT).
    UPDATE sistema.Parametros SET valor = CONVERT(NVARCHAR(30), @ahora, 126)
    WHERE clave = 'CORTES_REVISADO_HASTA' AND ambito = 'GLOBAL' AND ambito_id IS NULL AND vigente_hasta IS NULL;
    IF @@ROWCOUNT = 0
        INSERT INTO sistema.Parametros (clave, ambito, valor, vigente_desde, descripcion, solo_lectura)
        VALUES ('CORTES_REVISADO_HASTA', 'GLOBAL', CONVERT(NVARCHAR(30), @ahora, 126), SYSUTCDATETIME(),
                N'Referencia de la ultima revision de cambios de estado (lo escribe bandeja.detectar_cambios_estado).', 1);

    -- [V040] Marca de agua: misma transaccion que los avisos; solo avanza
    IF @marca IS NULL OR @ahora > @marca
    BEGIN
        UPDATE sistema.Parametros SET valor = CONVERT(NVARCHAR(30), @ahora, 126)
        WHERE clave = 'DETECTOR_RELEVOS_HASTA' AND ambito = 'GLOBAL' AND ambito_id IS NULL AND vigente_hasta IS NULL;
        IF @@ROWCOUNT = 0
            INSERT INTO sistema.Parametros (clave, ambito, valor, vigente_desde, descripcion, solo_lectura)
            VALUES ('DETECTOR_RELEVOS_HASTA', 'GLOBAL', CONVERT(NVARCHAR(30), @ahora, 126), SYSUTCDATETIME(),
                    N'Marca de agua del detector de relevos (V040): ultimo instante ya procesado. Lo escribe bandeja.detectar_cambios_estado; @completo = 1 la ignora.', 1);
    END

    COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH

    -- Interrupciones de energia y red y bajones: fuera de la transaccion de los avisos
    EXEC red.detectar_interrupciones @planta_nuevas = @cortes OUTPUT, @silencioso = 1;

    SELECT @ahora AS referencia, @clave AS clave_min, @nuevos AS nuevos, @cerrados AS cerrados,
           @reemplazos AS reemplazos, @cortes AS cortes_nuevos, @marca AS marca_previa, @ini AS ventana_desde;
END
GO
