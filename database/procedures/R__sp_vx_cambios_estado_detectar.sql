SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_cambios_estado_detectar.sql
-- Revisa cada toma con CERO vigente (V013). Lo llama el backend cada 5 min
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
-- Devuelve: referencia, clave_min, nuevos, cerrados, reemplazos, cortes_nuevos.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_cambios_estado_detectar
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
    IF @ahora IS NULL
    BEGIN
        SELECT CAST(NULL AS DATETIME2(3)) AS referencia, @clave AS clave_min, 0 AS nuevos, 0 AS cerrados, 0 AS reemplazos, 0 AS cortes_nuevos;
        RETURN;
    END
    DECLARE @limite DATETIME2(3) = DATEADD(MINUTE, -@clave, @ahora);

    -- Un solo detector a la vez (temporizador y consola)
    BEGIN TRANSACTION;
    DECLARE @lock INT;
    EXEC @lock = sp_getapplock @Resource = 'vx_cambios_estado', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 20000;
    IF @lock < 0
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50409, N'OCUPADO: otra revision de cambios de estado esta en curso.', 1;
    END

    -- 1) Senales del CERO vigente de cada toma
    CREATE TABLE #v (equipo_id UNIQUEIDENTIFIER PRIMARY KEY, toma_id UNIQUEIDENTIFIER, desde DATETIME2(3),
                     ult_inv DATETIME2(3) NULL, ult_sonda DATETIME2(3) NULL);
    INSERT INTO #v (equipo_id, toma_id, desde, ult_inv, ult_sonda)
    SELECT h.equipo_id, h.toma_id, h.desde,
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
    -- Un CERO puede estar vigente en mas de una toma (dos inversores): una sola fila por CERO, la toma mas antigua
    FROM (SELECT hh.equipo_id, hh.toma_id, hh.desde,
                 ROW_NUMBER() OVER (PARTITION BY hh.equipo_id ORDER BY hh.desde, hh.toma_id) AS rn
          FROM dbo.TomaInversorHistorial hh
          JOIN dbo.Tomas tt ON tt.toma_id = hh.toma_id AND tt.activa = 1
          WHERE hh.hasta IS NULL AND hh.equipo_id IS NOT NULL) h
    JOIN dbo.EquiposCero e ON e.equipo_id = h.equipo_id AND e.activo = 1
    JOIN dbo.Equipos q ON q.equipo_id = h.equipo_id
    WHERE h.rn = 1;

    DECLARE @nuevos INT = 0, @cerrados INT = 0, @reemplazos INT = 0, @cortes INT = 0;

    -- 2) Cierres: el CERO volvio a enviar
    UPDATE c SET estado = 'CERRADO', cerrado_por = 'SISTEMA', cerrado_en = @ahora
    FROM dbo.CambiosEstado c
    JOIN #v v ON v.equipo_id = c.equipo_id
    WHERE c.estado <> 'CERRADO'
      AND ((c.tipo = 'SIN_DATOS' AND (v.ult_inv >= @limite OR v.ult_sonda >= @limite))
        OR (c.tipo = 'SONDA' AND v.ult_sonda >= @limite));
    SET @cerrados += @@ROWCOUNT;

    -- 3) Avisos nuevos (uno abierto por CERO y tipo). No se avisa de un CERO recien asignado sin lecturas.
    INSERT INTO dbo.CambiosEstado (equipo_id, toma_id, tipo, detectado_en, ultima_lectura, prioridad, estado, detalle)
    SELECT v.equipo_id, v.toma_id, x.tipo, @ahora, x.ultima, 'ALTA', 'PENDIENTE', x.detalle
    FROM #v v
    CROSS APPLY (
        SELECT 'SIN_DATOS' AS tipo,
               CASE WHEN v.ult_inv IS NULL OR v.ult_sonda > v.ult_inv THEN v.ult_sonda ELSE v.ult_inv END AS ultima,
               N'Dejo de enviar sin reemplazo: no llegan ni el inversor ni la sonda.' AS detalle
        WHERE ISNULL(v.ult_inv, '19000101') < @limite AND ISNULL(v.ult_sonda, '19000101') < @limite
        UNION ALL
        SELECT 'SONDA', v.ult_sonda,
               N'Llega el inversor pero no la temperatura: sonda sin conectar o danada.'
        WHERE v.ult_inv >= @limite AND ISNULL(v.ult_sonda, '19000101') < @limite
    ) x
    WHERE NOT (v.ult_inv IS NULL AND v.ult_sonda IS NULL AND v.desde >= @limite)   -- recien asignado, aun sin lecturas
      AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.equipo_id = v.equipo_id AND c.tipo = x.tipo AND c.estado <> 'CERRADO');
    SET @nuevos += @@ROWCOUNT;

    -- 4) Reemplazos: la toma paso a otro CERO en el mismo instante y el anterior no siguio en otra toma
    INSERT INTO dbo.CambiosEstado (equipo_id, toma_id, tipo, detectado_en, ultima_lectura, prioridad, estado, motivo,
                                   detalle, clasificado_por, clasificado_en, cerrado_por, cerrado_en, historial_id)
    SELECT a.equipo_id, a.toma_id, 'REEMPLAZADO', a.hasta,
           (SELECT MAX(x.t) FROM (
                SELECT (SELECT TOP 1 m.event_time FROM dbo.Mediciones m WHERE m.equipo_id = a.equipo_id AND m.event_time <= a.hasta ORDER BY m.event_time DESC) AS t
                UNION ALL
                SELECT (SELECT MAX(CAST(l.instante AS DATETIME2(3))) FROM dbo.LecturasInversor5min l
                        JOIN dbo.Equipos q ON q.equipo_num = l.equipo_num
                        WHERE q.equipo_id = a.equipo_id AND l.equipo_num IS NOT NULL AND l.instante <= a.hasta)) x),
           'NORMAL', 'CERRADO', 'RETIRADO',
           N'Reemplazado por ' + n.codigo + N' en la toma: queda apagado / retirado.',
           'SISTEMA', a.hasta, 'SISTEMA', a.hasta, a.historial_id
    FROM dbo.TomaInversorHistorial a
    CROSS APPLY (SELECT TOP 1 e.codigo
                 FROM dbo.TomaInversorHistorial b
                 JOIN dbo.EquiposCero e ON e.equipo_id = b.equipo_id
                 WHERE b.toma_id = a.toma_id AND b.desde = a.hasta AND b.equipo_id <> a.equipo_id) n
    WHERE a.equipo_id IS NOT NULL AND a.hasta IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial o WHERE o.equipo_id = a.equipo_id AND o.desde = a.hasta)
      AND NOT EXISTS (SELECT 1 FROM dbo.CambiosEstado c WHERE c.historial_id = a.historial_id);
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
          AND NOT EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial h WHERE h.equipo_id = c.equipo_id AND h.hasta IS NULL);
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

    COMMIT TRANSACTION;

    -- Interrupciones de energia y red y bajones (V022): fuera de la transaccion de los avisos
    EXEC dbo.sp_vx_interrupciones_revisar @planta_nuevas = @cortes OUTPUT, @silencioso = 1;

    SELECT @ahora AS referencia, @clave AS clave_min, @nuevos AS nuevos, @cerrados AS cerrados,
           @reemplazos AS reemplazos, @cortes AS cortes_nuevos;
END
GO
