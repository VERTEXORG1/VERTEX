SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_produccion_lote_cerrar_v2.sql  (F07, esquema v2; version de R__sp_vx_produccion_lote_cerrar.sql)
-- ESCRITA, SIN APLICAR. Cierre de un lote TERMINADO (m2 censados y digitados, kWh de los CEROS, horas de marcha, CEROS usados; ProduccionLoteCierre inmutable, correccion = version nueva).
-- Mismos parametros, reglas, errores (50400/50403/50404/50409) y 4 resultados. Pestana PRODUCCION con nivel EDITAR (el ADMINISTRADOR siempre; V088). Audita PROD_LOTE_CERRAR. Con @fin_real: cierra la corrida abierta,
-- la sella (sp_vx_produccion_horas_confirmar_v2), pasa el lote a TERMINADO y deja las fechas en v2.HistorialPlanes (tipo LOTE).
-- CAMBIOS: tablas -> v2 (ProduccionTramos+TramoM2 -> CorridasLote; ProduccionLoteFechas -> HistorialPlanes tipo LOTE; CompilacionesMensuales -> v2.ArchivosDetalle tipo COMPILACION;
--   ProduccionLoteEquipo sin equipo_id guid); linea_id -> sistema_id; modo demo -> dbo.fn_vx_modo_demo_v2(); auditoria -> v2.Auditoria.
--   * ProduccionLoteMes (ya vista): el corte de cada mes se pide a sp_vx_produccion_corte_mes_v2, que entrega sus filas en la tabla temporal #corte_mes creada aqui. kwh_ceros = suma de
--     los kWh del corte del lote (si no hay, la de las corridas); m2_corte_total = suma de m2 del corte; el resultado 3 usa los meses del corte.
--   * Horas de marcha y CEROS usados: exactos por CERO con dbo.fn_vx_corrida_ceros_v2 (ventana real de la corrida, recorte de bordes de 5 min); horas_marcha_ceros = seg_marcha / 3600,
--     ceros_usados = CEROS distintos. Requiere R__fn_vx_corrida_ceros_v2.sql.
--   * Resultado 3 usa dbo.vw_EnergiaProductoLinea_v2 (grupo Energia; mismas columnas con sistema_id en lugar de linea_id).
-- Requiere sp_vx_produccion_horas_confirmar_v2, sp_vx_produccion_corte_mes_v2, fn_vx_lote_equipo_mes_v2, fn_vx_corrida_cajas_v2. REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_lote_cerrar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_lote_cerrar_v2
    @actor_id             UNIQUEIDENTIFIER,
    @lote_id              INT,
    @m2_censado_primera   DECIMAL(12, 2),
    @m2_censado_segunda   DECIMAL(12, 2),
    @m2_censado_rotura    DECIMAL(12, 2),
    @m2_censado_tercera   DECIMAL(12, 2) = NULL,
    @nota                 NVARCHAR(500) = NULL,
    @corrige_motivo       NVARCHAR(300) = NULL,
    @ip_origen            VARCHAR(45) = NULL,
    @m2_digitado_primera  DECIMAL(12, 2) = NULL,
    @m2_digitado_segunda  DECIMAL(12, 2) = NULL,
    @m2_digitado_rotura   DECIMAL(12, 2) = NULL,
    @m2_digitado_tercera  DECIMAL(12, 2) = NULL,
    @instante             DATETIME2(3) = NULL,
    @fin_real             DATETIME2(3) = NULL,
    @fuente               VARCHAR(9) = 'DIGITADO'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @nota = NULLIF(LTRIM(RTRIM(@nota)), N'');
    SET @corrige_motivo = NULLIF(LTRIM(RTRIM(@corrige_motivo)), N'');
    DECLARE @id_texto NVARCHAR(100) = CAST(@lote_id AS NVARCHAR(100)), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, NULL, 'PROD_LOTE_CERRAR', 'ProduccionLotes', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT, @pestanas = 'PRODUCCION';

    SET @fuente = UPPER(LTRIM(RTRIM(ISNULL(@fuente, 'DIGITADO'))));
    IF @fuente = 'DETECTADO'
        THROW 50400, N'La fuente DETECTADO esta reservada: por ahora la hora real se digita (DIGITADO).', 1;
    IF @fuente <> 'DIGITADO'
        THROW 50400, N'Fuente de la hora real no valida: DIGITADO.', 1;
    IF @m2_censado_primera IS NULL OR @m2_censado_segunda IS NULL OR @m2_censado_rotura IS NULL
       OR @m2_censado_primera < 0 OR @m2_censado_segunda < 0 OR @m2_censado_rotura < 0 OR @m2_censado_tercera < 0
       OR @m2_digitado_primera < 0 OR @m2_digitado_segunda < 0 OR @m2_digitado_rotura < 0 OR @m2_digitado_tercera < 0
        THROW 50400, N'Digita los m2 censados de primera, segunda y rotura (cero o mas).', 1;
    IF @m2_censado_tercera > 0 OR @m2_digitado_tercera > 0
        THROW 50400, N'La calidad tercera no existe: solo primera, segunda y rotura.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());

    -- El corte de cada mes entrega sus filas aqui (ver sp_vx_produccion_corte_mes_v2)
    CREATE TABLE #corte_mes (lote_id INT NOT NULL, mes DATE NOT NULL, horas DECIMAL(10, 2) NULL, kwh DECIMAL(12, 3) NULL, piezas DECIMAL(14, 2) NULL,
                             m2 DECIMAL(14, 4) NULL, costo_energia DECIMAL(14, 2) NULL, desde DATETIME2(3) NULL, hasta DATETIME2(3) NULL, tramos INT NULL);

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(12), @codigo VARCHAR(20), @sistema_id SMALLINT, @lote_inicio_real DATETIME2(3);
    SELECT @estado = l.estado, @codigo = l.codigo, @sistema_id = l.sistema_id, @lote_inicio_real = l.inicio_real
    FROM v2.ProduccionLotes l WITH (UPDLOCK, HOLDLOCK) WHERE l.lote_id = @lote_id;
    IF @estado IS NULL
        THROW 50404, N'El lote no existe.', 1;

    -- Cierre con hora real: cierra la corrida abierta en @fin_real, la sella y pasa el lote a TERMINADO
    IF @fin_real IS NOT NULL
    BEGIN
        IF @estado <> 'EN_PROCESO'
            THROW 50409, N'Con hora real de fin solo se cierra un lote EN PROCESO.', 1;
        IF @fin_real > @ahora
            THROW 50400, N'La hora real de fin no puede estar en el futuro.', 1;

        DECLARE @tramo_id INT, @tramo_numero SMALLINT, @tramo_ini DATETIME2(3), @tramo_ini_real DATETIME2(3);
        SELECT @tramo_id = t.tramo_id, @tramo_numero = t.numero, @tramo_ini_real = t.inicio_real, @tramo_ini = COALESCE(t.inicio_real, t.inicio_clic)
        FROM v2.CorridasLote t WITH (UPDLOCK, HOLDLOCK) WHERE t.lote_id = @lote_id AND t.cierre_clic IS NULL;
        IF @tramo_id IS NULL
            THROW 50409, N'El lote EN PROCESO no tiene un tramo abierto que cerrar.', 1;

        DECLARE @ini_lote DATETIME2(3) = COALESCE(@lote_inicio_real,
            (SELECT MIN(COALESCE(t.inicio_real, t.inicio_clic)) FROM v2.CorridasLote t WHERE t.lote_id = @lote_id));
        IF @fin_real <= @ini_lote OR @fin_real <= @tramo_ini
            THROW 50400, N'La hora real de fin debe ser posterior al inicio real del lote y de su tramo abierto.', 1;

        UPDATE v2.CorridasLote
        SET inicio_real = COALESCE(inicio_real, inicio_clic),
            inicio_fuente = CASE WHEN inicio_real IS NULL THEN 'CLIC' ELSE inicio_fuente END,
            cierre_tipo = 'FINALIZAR', cierre_clic = @ahora, cierre_por = @actor_id,
            cierre_nota = LEFT(CONCAT(N'Cierre del lote con hora real digitada ', CONVERT(VARCHAR(19), @fin_real, 126), N' UTC'), 500),
            fin_real = @fin_real, fin_fuente = 'CIERRE'
        WHERE tramo_id = @tramo_id;

        -- Sello: el mismo procedimiento que sella las corridas de siempre
        DECLARE @sello TABLE (confirmadas INT, sellados INT, ocupado BIT);
        INSERT INTO @sello EXEC dbo.sp_vx_produccion_horas_confirmar_v2 @instante = @ahora;
        IF dbo.fn_vx_modo_demo_v2() = 0 AND NOT EXISTS (SELECT 1 FROM v2.CorridasLote WHERE tramo_id = @tramo_id AND sellado_en IS NOT NULL)
            THROW 50409, N'No se pudo sellar el tramo (la confirmacion de horas esta ocupada): intenta de nuevo en un momento.', 1;

        UPDATE v2.ProduccionLotes
        SET estado = 'TERMINADO', fin_real = @fin_real, inicio_real = COALESCE(inicio_real, @ini_lote)
        WHERE lote_id = @lote_id;
        SET @estado = 'TERMINADO';

        IF @lote_inicio_real IS NULL
            INSERT INTO v2.HistorialPlanes (tipo, lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
            VALUES ('LOTE', @lote_id, 'INICIO_REAL', NULL, @ini_lote, 'SISTEMA', NULL, NULL, N'Inicio real tomado del primer tramo del lote.', @ahora);
        INSERT INTO v2.HistorialPlanes (tipo, lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
        VALUES ('LOTE', @lote_id, 'FIN_REAL', NULL, @fin_real, 'PERSONA', @fuente, @actor_id, LEFT(ISNULL(@nota, N'Hora real de fin digitada en el cierre.'), 300), @ahora);
    END

    IF @estado <> 'TERMINADO'
        THROW 50409, N'Solo se cierra un lote TERMINADO.', 1;
    IF dbo.fn_vx_modo_demo_v2() = 0 AND EXISTS (SELECT 1 FROM v2.CorridasLote WHERE lote_id = @lote_id AND sellado_en IS NULL)
        THROW 50409, N'El lote tiene tramos sin sellar: confirma las horas antes de cerrarlo.', 1;

    DECLARE @prev TINYINT = (SELECT MAX(version) FROM v2.ProduccionLoteCierre WITH (UPDLOCK, HOLDLOCK) WHERE lote_id = @lote_id);
    IF @prev IS NOT NULL AND dbo.fn_vx_modo_demo_v2() = 0 AND (@corrige_motivo IS NULL OR LEN(@corrige_motivo) < 10)
        THROW 50400, N'El lote ya esta cerrado: una correccion pide el motivo (minimo 10 caracteres).', 1;
    IF @prev = 255
        THROW 50409, N'El lote llego al maximo de versiones de cierre.', 1;
    DECLARE @version TINYINT = ISNULL(@prev, 0) + 1;

    -- Digitado: lo que el usuario escribio en cada tramo, salvo que llegue explicito
    DECLARE @dp DECIMAL(12, 2), @ds DECIMAL(12, 2), @dt DECIMAL(12, 2), @dr DECIMAL(12, 2);
    SELECT @dp = SUM(t.m2_primera), @ds = SUM(t.m2_segunda), @dt = SUM(t.m2_tercera), @dr = SUM(t.m2_rotura)
    FROM v2.CorridasLote t WHERE t.lote_id = @lote_id AND t.m2_guardado_en IS NOT NULL;
    SET @m2_digitado_primera = ISNULL(@m2_digitado_primera, ISNULL(@dp, 0));
    SET @m2_digitado_segunda = ISNULL(@m2_digitado_segunda, ISNULL(@ds, 0));
    SET @m2_digitado_rotura  = ISNULL(@m2_digitado_rotura, ISNULL(@dr, 0));
    SET @m2_digitado_tercera = ISNULL(@m2_digitado_tercera, @dt);

    -- Corte de cada mes que toco el lote (mes de corte: 05:00 UTC del dia 1 a 05:00 UTC del dia 1 siguiente)
    DECLARE @m_ini DATE, @m_fin DATE;
    SELECT @m_ini = MIN(DATEFROMPARTS(YEAR(DATEADD(HOUR, -5, t.inicio_real)), MONTH(DATEADD(HOUR, -5, t.inicio_real)), 1)),
           @m_fin = MAX(DATEFROMPARTS(YEAR(DATEADD(HOUR, -5, COALESCE(t.fin_real, @ahora))), MONTH(DATEADD(HOUR, -5, COALESCE(t.fin_real, @ahora))), 1))
    FROM v2.CorridasLote t WHERE t.lote_id = @lote_id AND t.inicio_real IS NOT NULL;
    WHILE @m_ini IS NOT NULL AND @m_ini <= @m_fin
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM v2.ArchivosDetalle cm WHERE cm.tipo = 'COMPILACION' AND cm.mes = @m_ini AND cm.estado <> 'COMPILADO')
            EXEC dbo.sp_vx_produccion_corte_mes_v2 @mes = @m_ini, @instante = @ahora, @devolver = 0;
        SET @m_ini = DATEADD(MONTH, 1, @m_ini);
    END;
    DELETE FROM #corte_mes WHERE lote_id <> @lote_id;

    -- Energia y marcha de los CEROS en el lote
    DECLARE @kwh DECIMAL(12, 3), @horas DECIMAL(10, 2), @ceros SMALLINT;
    SELECT @kwh = SUM(t.kwh) FROM v2.CorridasLote t WHERE t.lote_id = @lote_id;
    SELECT @kwh = ISNULL(SUM(lm.kwh), @kwh) FROM #corte_mes lm WHERE lm.lote_id = @lote_id;   -- total = suma de sus meses
    -- Horas de marcha y CEROS usados: EXACTOS por CERO en la ventana real de cada corrida (dbo.fn_vx_corrida_ceros_v2)
    -- horas = marcha del equipo por corrida y caja (el maximo entre sus roles BOMBA/AGITADOR, que marchan juntos: no se suman); ceros = CEROS distintos
    SELECT @horas = CAST(SUM(m.seg) / 3600.0 AS DECIMAL(10, 2)), @ceros = COUNT(DISTINCT m.equipo_num)
    FROM (SELECT c.tramo_id, c.equipo_num, c.caja_num, MAX(c.seg_marcha) AS seg
          FROM v2.CorridasLote t CROSS APPLY dbo.fn_vx_corrida_ceros_v2(t.tramo_id) c WHERE t.lote_id = @lote_id
          GROUP BY c.tramo_id, c.equipo_num, c.caja_num) m;

    INSERT INTO v2.ProduccionLoteCierre
        (lote_id, version, corrige_motivo, m2_censado_primera, m2_censado_segunda, m2_censado_tercera, m2_censado_rotura,
         m2_digitado_primera, m2_digitado_segunda, m2_digitado_tercera, m2_digitado_rotura,
         kwh_ceros, horas_marcha_ceros, ceros_usados, nota, cerrado_por, cerrado_en)
    VALUES
        (@lote_id, @version, CASE WHEN @prev IS NULL THEN NULL ELSE @corrige_motivo END, @m2_censado_primera, @m2_censado_segunda,
         @m2_censado_tercera, @m2_censado_rotura, @m2_digitado_primera, @m2_digitado_segunda, @m2_digitado_tercera, @m2_digitado_rotura,
         @kwh, @horas, @ceros, @nota, @actor_id, @ahora);

    -- Sello lote x mes x equipo (los meses ya archivados los sello el cierre de mes)
    INSERT INTO v2.ProduccionLoteEquipo (lote_id, mes, equipo_num, sistema_id, kwh, seg_marcha, arranques, ventanas, origen, sellado_en, hash)
    SELECT @lote_id, x.mes, x.equipo_num, x.sistema_id, x.kwh, x.seg_marcha, x.arranques, x.ventanas,
           'CIERRE_LOTE', @ahora,
           HASHBYTES('SHA2_256', CONCAT_WS('|', @lote_id, CONVERT(CHAR(10), x.mes, 23), x.equipo_num, x.kwh, x.seg_marcha,
                                                x.arranques, x.ventanas, CONVERT(VARCHAR(23), @ahora, 126)))
    FROM dbo.fn_vx_lote_equipo_mes_v2(@lote_id, NULL, NULL, @ahora) x
    WHERE x.ventanas > 0
      AND dbo.fn_vx_modo_demo_v2() = 0
      AND NOT EXISTS (SELECT 1 FROM v2.ArchivosDetalle cm WHERE cm.tipo = 'COMPILACION' AND cm.mes = x.mes AND cm.estado = 'ARCHIVADO')
      AND NOT EXISTS (SELECT 1 FROM v2.ProduccionLoteEquipo pe
                      WHERE pe.lote_id = @lote_id AND pe.mes = x.mes AND pe.equipo_num = x.equipo_num);

    DECLARE @despues NVARCHAR(MAX) = (SELECT @version AS version, @m2_censado_primera AS censado_primera, @m2_censado_segunda AS censado_segunda,
                                             @m2_censado_tercera AS censado_tercera, @m2_censado_rotura AS censado_rotura,
                                             @kwh AS kwh_ceros, @horas AS horas_marcha_ceros, @ceros AS ceros_usados
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    IF @fin_real IS NOT NULL
        SET @despues = JSON_MODIFY(JSON_MODIFY(@despues, '$.fin_real', CONVERT(VARCHAR(23), @fin_real, 126)), '$.fuente', @fuente);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(@codigo, N' version ', @version, ISNULL(N': ' + ISNULL(@corrige_motivo, @nota), N'')), 300);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PROD_LOTE_CERRAR', 'ProduccionLotes', @codigo, NULL, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT c.lote_id, @codigo AS codigo, c.version,
           c.m2_censado_primera, c.m2_censado_segunda, c.m2_censado_tercera, c.m2_censado_rotura,
           c.m2_digitado_primera, c.m2_digitado_segunda, c.m2_digitado_tercera, c.m2_digitado_rotura,
           CAST(100.0 * ((c.m2_censado_primera + c.m2_censado_segunda + ISNULL(c.m2_censado_tercera, 0))
                         - (c.m2_digitado_primera + c.m2_digitado_segunda + ISNULL(c.m2_digitado_tercera, 0)))
                / NULLIF(c.m2_digitado_primera + c.m2_digitado_segunda + ISNULL(c.m2_digitado_tercera, 0), 0) AS DECIMAL(9, 2)) AS diferencia_pct,
           c.kwh_ceros, c.horas_marcha_ceros, c.ceros_usados,
           CAST(c.kwh_ceros / NULLIF(c.m2_censado_primera + c.m2_censado_segunda + ISNULL(c.m2_censado_tercera, 0), 0) AS DECIMAL(12, 4)) AS kwh_por_m2,
           c.cerrado_en,
           mc.m2_corte_total,
           CAST(c.m2_digitado_primera + c.m2_digitado_segunda + ISNULL(c.m2_digitado_tercera, 0) AS DECIMAL(14, 2)) AS m2_clasificado,
           CAST(mc.m2_corte_total - (c.m2_digitado_primera + c.m2_digitado_segunda + ISNULL(c.m2_digitado_tercera, 0)) AS DECIMAL(14, 2)) AS rotura_cruda_m2
    FROM v2.ProduccionLoteCierre c
    OUTER APPLY (SELECT CAST(SUM(lm.m2) AS DECIMAL(14, 2)) AS m2_corte_total FROM #corte_mes lm WHERE lm.lote_id = c.lote_id) mc
    WHERE c.lote_id = @lote_id AND c.version = @version;

    SELECT t.tramo_id, t.numero, t.kwh, t.horas FROM v2.CorridasLote t WHERE t.lote_id = @lote_id ORDER BY t.numero;

    SELECT e.producto, e.formato, e.linea_codigo, e.mes, e.lotes, e.lotes_corregidos, e.kwh, e.m2_total, e.kwh_por_m2, e.ceros_usados
    FROM v2.ProduccionLotes l
    JOIN dbo.vw_EnergiaProductoLinea_v2 e ON e.producto_id = l.producto_id AND e.formato_id = l.formato_id AND e.sistema_id = l.sistema_id
    WHERE l.lote_id = @lote_id
      AND e.mes IN (SELECT lm.mes FROM #corte_mes lm WHERE lm.lote_id = l.lote_id);

    -- Lo leido desde la hora real de fin hasta ahora (pasa al lote siguiente del sistema)
    IF @fin_real IS NOT NULL AND @fin_real < @ahora
        SELECT @fin_real AS desde, @ahora AS hasta,
               CAST(SUM(li.energia_wh) / 1000.0 AS DECIMAL(12, 3)) AS kwh,
               CAST(SUM(CAST(li.seg_marcha AS BIGINT)) / 3600.0 AS DECIMAL(10, 2)) AS horas_marcha,
               COUNT(DISTINCT li.equipo_num) AS ceros,
               COUNT(*) AS ventanas
        FROM v2.LecturasInversor5min li
        JOIN v2.Inversores iv ON iv.inversor_num = li.inversor_num
        JOIN v2.Cajas cj ON cj.caja_num = iv.caja_num AND cj.sistema_id = @sistema_id
        JOIN v2.Equipos eq ON eq.equipo_num = li.equipo_num
        JOIN v2.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo LIKE 'CERO%'
        WHERE li.instante >= @fin_real AND li.instante < @ahora;
END
GO

SET NOEXEC OFF;
GO
