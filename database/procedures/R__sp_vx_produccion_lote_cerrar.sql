SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_produccion_lote_cerrar.sql  (F07 / S2, V026)
-- Cierre de un lote TERMINADO: m2 censados y digitados por calidad, kWh de los CEROS, horas de marcha y CEROS usados
-- (ProduccionLoteCierre, inmutable; una correccion es una version nueva con su motivo y la mas alta es la que vale).
--   @m2_censado_primera / segunda / rotura  obligatorios (>= 0); @m2_censado_tercera opcional (NULL = no se midio)
--   @m2_digitado_*  opcionales: sin ellos, el digitado es la suma de lo que se digito en cada tramo (ProduccionTramoM2)
--   @corrige_motivo  obligatorio (10+ caracteres) cuando ya existe un cierre del lote (version + 1)
-- Reglas: lote inexistente 50404; solo un lote TERMINADO (50409); todos sus tramos sellados (50409: confirma las horas
-- antes); valores >= 0 (50400); correccion sin motivo (50400). Solo ADMINISTRADOR o DIRECTOR_PRODUCCION (50403).
-- kWh: suma del kwh sellado de cada tramo (tabla ancha); horas_marcha_ceros = suma de seg_marcha de las cajas / 3600;
-- ceros_usados = CEROS distintos de las cajas de los tramos. Audita PROD_LOTE_CERRAR.
-- [S3] (V031, dec. 111) Al cerrar (cualquier version) sella ProduccionLoteEquipo (origen CIERRE_LOTE) de los meses del lote
--   que aun no estan ARCHIVADOS: kWh, marcha y arranques POR EQUIPO de la linea (fn_vx_lote_equipo_mes); solo filas con
--   lecturas y que no existan (inalterable: una correccion no las cambia). La lectura posterior a @fin_real cuenta solo CEROS.
-- [S3] (V030, dec. 101 y 103) Cierre con hora real: @fin_real (DATETIME2(3), UTC) y @fuente ('DIGITADO'; 'DETECTADO' esta reservado y da 50400).
--   Con @fin_real el lote debe estar EN_PROCESO (si no, 50409) y el cierre hace, en una
--   sola transaccion: valida fin_real > inicio real del lote y del tramo abierto, y no en el futuro respecto a @instante (50400);
--   cierra el tramo abierto en @fin_real (cierre FINALIZAR, fin_fuente CIERRE) y lo sella con sp_vx_produccion_horas_confirmar
--   (el mismo sello de siempre; si esa vuelta esta ocupada, 50409: reintenta); pasa el lote a TERMINADO con fin_real (e
--   inicio_real si faltaba: el del primer tramo); escribe ProduccionLoteFechas FIN_REAL (PERSONA, fuente) e INICIO_REAL (SISTEMA)
--   si faltaba. Despues sigue el cierre normal (m2 censados, version). Sin @fin_real todo sigue como en S2 (lote ya TERMINADO).
--   La hora de B y su tramo los abre sp_vx_lote_siguiente_elegir (B.inicio_real = A.fin_real).
--   Solo ADMINISTRADOR o DIRECTOR_PRODUCCION: lo garantiza sp_vx_actor_produccion_verificar (50403 para los demas roles).
-- Devuelve: 1) el cierre (lote_id, codigo, version, censado y digitado por calidad, diferencia_pct, kwh_ceros,
--   horas_marcha_ceros, ceros_usados, kwh_por_m2, cerrado_en); 2) kWh por tramo (tramo_id, numero, kwh, horas);
--   3) la fila del lote en vw_EnergiaProductoLinea (producto, formato, linea, mes) cuando ya hay cierre.
--   4) [solo con @fin_real anterior a @instante] lo leido desde @fin_real hasta ahora en la linea (desde, hasta, kwh, horas_marcha,
--   ceros, ventanas): pasa al lote siguiente (el tramo de B ya lo cuenta porque nace en @fin_real).
-- [V034, dec. 113-114] Total del lote = suma de sus meses del corte (ProduccionLoteMes): antes de cerrar rehace el corte de cada mes que toco
--   el lote (sp_vx_produccion_corte_mes; los meses ARCHIVADOS ya quedaron sellados y no se tocan). kwh_ceros del cierre = suma de los kWh
--   de sus meses (si no hay corte, la suma de los tramos como antes). El resultado 1 agrega, al final: m2_corte_total (m2 censados por el
--   contador a la entrada del horno = suma de los meses), m2_clasificado (primera + segunda + tercera digitadas) y rotura_cruda_m2 =
--   m2_corte_total - m2_clasificado (dec. 114). El resultado 3 trae una fila por cada mes del corte (mes real, no el del programa).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_lote_cerrar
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
    DECLARE @id_texto NVARCHAR(100) = CAST(@lote_id AS NVARCHAR(100)), @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_produccion_verificar @actor_id, 'PROD_LOTE_CERRAR', 'ProduccionLotes', @id_texto, @ip_origen,
                                              @username OUTPUT, @contexto OUTPUT;

    SET @fuente = UPPER(LTRIM(RTRIM(ISNULL(@fuente, 'DIGITADO'))));
    IF @fuente = 'DETECTADO'
        THROW 50400, N'La fuente DETECTADO esta reservada: por ahora la hora real se digita (DIGITADO).', 1;
    IF @fuente <> 'DIGITADO'
        THROW 50400, N'Fuente de la hora real no valida: DIGITADO.', 1;
    IF @m2_censado_primera IS NULL OR @m2_censado_segunda IS NULL OR @m2_censado_rotura IS NULL
       OR @m2_censado_primera < 0 OR @m2_censado_segunda < 0 OR @m2_censado_rotura < 0 OR @m2_censado_tercera < 0
       OR @m2_digitado_primera < 0 OR @m2_digitado_segunda < 0 OR @m2_digitado_rotura < 0 OR @m2_digitado_tercera < 0
        THROW 50400, N'Digita los m2 censados de primera, segunda y rotura (cero o mas).', 1;
    IF @m2_censado_tercera > 0 OR @m2_digitado_tercera > 0   -- [V044] la calidad tercera no existe
        THROW 50400, N'La calidad tercera no existe: solo primera, segunda y rotura.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(12), @codigo VARCHAR(20), @linea_id UNIQUEIDENTIFIER, @lote_inicio_real DATETIME2(3);
    SELECT @estado = l.estado, @codigo = l.codigo, @linea_id = l.linea_id, @lote_inicio_real = l.inicio_real
    FROM dbo.ProduccionLotes l WITH (UPDLOCK, HOLDLOCK) WHERE l.lote_id = @lote_id;
    IF @estado IS NULL
        THROW 50404, N'El lote no existe.', 1;

    -- [S3] Cierre con hora real: cierra el tramo abierto en @fin_real, lo sella y pasa el lote a TERMINADO
    IF @fin_real IS NOT NULL
    BEGIN
        IF @estado <> 'EN_PROCESO'
            THROW 50409, N'Con hora real de fin solo se cierra un lote EN PROCESO.', 1;
        IF @fin_real > @ahora
            THROW 50400, N'La hora real de fin no puede estar en el futuro.', 1;

        DECLARE @tramo_id INT, @tramo_numero SMALLINT, @tramo_ini DATETIME2(3), @tramo_ini_real DATETIME2(3);
        SELECT @tramo_id = t.tramo_id, @tramo_numero = t.numero, @tramo_ini_real = t.inicio_real, @tramo_ini = COALESCE(t.inicio_real, t.inicio_clic)
        FROM dbo.ProduccionTramos t WITH (UPDLOCK, HOLDLOCK) WHERE t.lote_id = @lote_id AND t.cierre_clic IS NULL;
        IF @tramo_id IS NULL
            THROW 50409, N'El lote EN PROCESO no tiene un tramo abierto que cerrar.', 1;

        DECLARE @ini_lote DATETIME2(3) = COALESCE(@lote_inicio_real,
            (SELECT MIN(COALESCE(t.inicio_real, t.inicio_clic)) FROM dbo.ProduccionTramos t WHERE t.lote_id = @lote_id));
        IF @fin_real <= @ini_lote OR @fin_real <= @tramo_ini
            THROW 50400, N'La hora real de fin debe ser posterior al inicio real del lote y de su tramo abierto.', 1;

        -- Cierra el tramo abierto en la hora real (inicio_real pendiente: se toma la hora del clic)
        UPDATE dbo.ProduccionTramos
        SET inicio_real = COALESCE(inicio_real, inicio_clic),
            inicio_fuente = CASE WHEN inicio_real IS NULL THEN 'CLIC' ELSE inicio_fuente END,
            cierre_tipo = 'FINALIZAR', cierre_clic = @ahora, cierre_por = @actor_id,
            cierre_nota = LEFT(CONCAT(N'Cierre del lote con hora real digitada ', CONVERT(VARCHAR(19), @fin_real, 126), N' UTC'), 500),
            fin_real = @fin_real, fin_fuente = 'CIERRE'
        WHERE tramo_id = @tramo_id;

        -- Sello: el mismo procedimiento que sella los tramos de siempre
        DECLARE @sello TABLE (confirmadas INT, sellados INT, ocupado BIT);
        INSERT INTO @sello EXEC dbo.sp_vx_produccion_horas_confirmar @instante = @ahora;
        -- [V036] MODO_DEMO_SIN_SELLO = 1 (mientras se mina): el tramo no se sella y no se exige el sello
        IF dbo.fn_vx_modo_demo() = 0 AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionTramos WHERE tramo_id = @tramo_id AND sellado_en IS NOT NULL)
            THROW 50409, N'No se pudo sellar el tramo (la confirmacion de horas esta ocupada): intenta de nuevo en un momento.', 1;

        UPDATE dbo.ProduccionLotes
        SET estado = 'TERMINADO', fin_real = @fin_real, inicio_real = COALESCE(inicio_real, @ini_lote)
        WHERE lote_id = @lote_id;
        SET @estado = 'TERMINADO';

        IF @lote_inicio_real IS NULL
            INSERT INTO dbo.ProduccionLoteFechas (lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
            VALUES (@lote_id, 'INICIO_REAL', NULL, @ini_lote, 'SISTEMA', NULL, NULL, N'Inicio real tomado del primer tramo del lote.', @ahora);
        INSERT INTO dbo.ProduccionLoteFechas (lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
        VALUES (@lote_id, 'FIN_REAL', NULL, @fin_real, 'PERSONA', @fuente, @actor_id, LEFT(ISNULL(@nota, N'Hora real de fin digitada en el cierre.'), 300), @ahora);
    END

    IF @estado <> 'TERMINADO'
        THROW 50409, N'Solo se cierra un lote TERMINADO.', 1;
    IF dbo.fn_vx_modo_demo() = 0 AND EXISTS (SELECT 1 FROM dbo.ProduccionTramos WHERE lote_id = @lote_id AND sellado_en IS NULL)
        THROW 50409, N'El lote tiene tramos sin sellar: confirma las horas antes de cerrarlo.', 1;

    DECLARE @prev TINYINT = (SELECT MAX(version) FROM dbo.ProduccionLoteCierre WITH (UPDLOCK, HOLDLOCK) WHERE lote_id = @lote_id);
    IF @prev IS NOT NULL AND dbo.fn_vx_modo_demo() = 0 AND (@corrige_motivo IS NULL OR LEN(@corrige_motivo) < 10)   -- [V039] modo demo (dec. 115): se re-cierra sin motivo
        THROW 50400, N'El lote ya esta cerrado: una correccion pide el motivo (minimo 10 caracteres).', 1;
    IF @prev = 255
        THROW 50409, N'El lote llego al maximo de versiones de cierre.', 1;
    DECLARE @version TINYINT = ISNULL(@prev, 0) + 1;

    -- Digitado: lo que el usuario escribio en cada tramo, salvo que llegue explicito
    DECLARE @dp DECIMAL(12, 2), @ds DECIMAL(12, 2), @dt DECIMAL(12, 2), @dr DECIMAL(12, 2);
    SELECT @dp = SUM(q.m2_primera), @ds = SUM(q.m2_segunda), @dt = SUM(q.m2_tercera), @dr = SUM(q.m2_rotura)
    FROM dbo.ProduccionTramos t JOIN dbo.ProduccionTramoM2 q ON q.tramo_id = t.tramo_id WHERE t.lote_id = @lote_id;
    SET @m2_digitado_primera = ISNULL(@m2_digitado_primera, ISNULL(@dp, 0));
    SET @m2_digitado_segunda = ISNULL(@m2_digitado_segunda, ISNULL(@ds, 0));
    SET @m2_digitado_rotura  = ISNULL(@m2_digitado_rotura, ISNULL(@dr, 0));
    SET @m2_digitado_tercera = ISNULL(@m2_digitado_tercera, @dt);

    -- [V034] Corte de cada mes que toco el lote (mes de corte: 05:00 UTC del dia 1 a 05:00 UTC del dia 1 siguiente)
    DECLARE @m_ini DATE, @m_fin DATE;
    SELECT @m_ini = MIN(DATEFROMPARTS(YEAR(DATEADD(HOUR, -5, t.inicio_real)), MONTH(DATEADD(HOUR, -5, t.inicio_real)), 1)),
           @m_fin = MAX(DATEFROMPARTS(YEAR(DATEADD(HOUR, -5, COALESCE(t.fin_real, @ahora))), MONTH(DATEADD(HOUR, -5, COALESCE(t.fin_real, @ahora))), 1))
    FROM dbo.ProduccionTramos t WHERE t.lote_id = @lote_id AND t.inicio_real IS NOT NULL;
    WHILE @m_ini IS NOT NULL AND @m_ini <= @m_fin
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales cm WHERE cm.mes = @m_ini AND cm.estado <> 'COMPILADO')
            EXEC dbo.sp_vx_produccion_corte_mes @mes = @m_ini, @instante = @ahora, @devolver = 0;
        SET @m_ini = DATEADD(MONTH, 1, @m_ini);
    END;

    -- Energia y marcha de los CEROS en el lote
    DECLARE @kwh DECIMAL(12, 3), @horas DECIMAL(10, 2), @ceros SMALLINT;
    SELECT @kwh = SUM(t.kwh) FROM dbo.ProduccionTramos t WHERE t.lote_id = @lote_id;
    SELECT @kwh = ISNULL(SUM(lm.kwh), @kwh) FROM dbo.ProduccionLoteMes lm WHERE lm.lote_id = @lote_id;   -- [V034] total = suma de sus meses
    SELECT @horas = CAST(SUM(CAST(c.seg_marcha AS BIGINT)) / 3600.0 AS DECIMAL(10, 2)),
           @ceros = COUNT(DISTINCT c.equipo_id)
    FROM dbo.ProduccionTramos t CROSS APPLY dbo.fn_vx_produccion_tramo_cajas(t.tramo_id) c WHERE t.lote_id = @lote_id;   -- [V036] foto sellada o calculo en vivo (modo demo sin sello)

    INSERT INTO dbo.ProduccionLoteCierre
        (lote_id, version, corrige_motivo, m2_censado_primera, m2_censado_segunda, m2_censado_tercera, m2_censado_rotura,
         m2_digitado_primera, m2_digitado_segunda, m2_digitado_tercera, m2_digitado_rotura,
         kwh_ceros, horas_marcha_ceros, ceros_usados, nota, cerrado_por, cerrado_en)
    VALUES
        (@lote_id, @version, CASE WHEN @prev IS NULL THEN NULL ELSE @corrige_motivo END, @m2_censado_primera, @m2_censado_segunda,
         @m2_censado_tercera, @m2_censado_rotura, @m2_digitado_primera, @m2_digitado_segunda, @m2_digitado_tercera, @m2_digitado_rotura,
         @kwh, @horas, @ceros, @nota, @actor_id, @ahora);

    -- [S3] (V031, dec. 111) Sello lote x mes x equipo (los meses ya archivados los sello el cierre de mes)
    INSERT INTO dbo.ProduccionLoteEquipo (lote_id, mes, equipo_id, equipo_num, linea_id, kwh, seg_marcha, arranques, ventanas,
                                          origen, sellado_en, hash)
    SELECT @lote_id, x.mes, x.equipo_id, x.equipo_num, x.linea_id, x.kwh, x.seg_marcha, x.arranques, x.ventanas,
           'CIERRE_LOTE', @ahora,
           HASHBYTES('SHA2_256', CONCAT_WS('|', @lote_id, CONVERT(CHAR(10), x.mes, 23), x.equipo_num, x.kwh, x.seg_marcha,
                                                x.arranques, x.ventanas, CONVERT(VARCHAR(23), @ahora, 126)))
    FROM dbo.fn_vx_lote_equipo_mes(@lote_id, NULL, NULL, @ahora) x
    WHERE x.ventanas > 0
      AND dbo.fn_vx_modo_demo() = 0      -- [V036] MODO_DEMO_SIN_SELLO = 1: no se sella lote x mes x equipo mientras se mina
      AND NOT EXISTS (SELECT 1 FROM dbo.CompilacionesMensuales cm WHERE cm.mes = x.mes AND cm.estado = 'ARCHIVADO')
      AND NOT EXISTS (SELECT 1 FROM dbo.ProduccionLoteEquipo pe
                      WHERE pe.lote_id = @lote_id AND pe.mes = x.mes AND pe.equipo_id = x.equipo_id);

    DECLARE @despues NVARCHAR(MAX) = (SELECT @version AS version, @m2_censado_primera AS censado_primera, @m2_censado_segunda AS censado_segunda,
                                             @m2_censado_tercera AS censado_tercera, @m2_censado_rotura AS censado_rotura,
                                             @kwh AS kwh_ceros, @horas AS horas_marcha_ceros, @ceros AS ceros_usados
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    IF @fin_real IS NOT NULL
        SET @despues = JSON_MODIFY(JSON_MODIFY(@despues, '$.fin_real', CONVERT(VARCHAR(23), @fin_real, 126)), '$.fuente', @fuente);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(@codigo, N' version ', @version, ISNULL(N': ' + ISNULL(@corrige_motivo, @nota), N'')), 300);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PROD_LOTE_CERRAR', 'ProduccionLotes', @codigo,
                                  NULL, @despues, @motivo, @ip_origen;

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
    FROM dbo.ProduccionLoteCierre c
    OUTER APPLY (SELECT CAST(SUM(lm.m2) AS DECIMAL(14, 2)) AS m2_corte_total FROM dbo.ProduccionLoteMes lm WHERE lm.lote_id = c.lote_id) mc
    WHERE c.lote_id = @lote_id AND c.version = @version;

    SELECT t.tramo_id, t.numero, t.kwh, t.horas FROM dbo.ProduccionTramos t WHERE t.lote_id = @lote_id ORDER BY t.numero;

    SELECT e.producto, e.formato, e.linea_codigo, e.mes, e.lotes, e.lotes_corregidos, e.kwh, e.m2_total, e.kwh_por_m2, e.ceros_usados
    FROM dbo.ProduccionLotes l
    JOIN dbo.vw_EnergiaProductoLinea e ON e.producto_id = l.producto_id AND e.formato_id = l.formato_id AND e.linea_id = l.linea_id
    WHERE l.lote_id = @lote_id
      AND e.mes IN (SELECT lm.mes FROM dbo.ProduccionLoteMes lm WHERE lm.lote_id = l.lote_id);   -- [V034] meses reales del corte


    -- [S3] Lo leido desde la hora real de fin hasta ahora (pasa al lote siguiente de la linea)
    IF @fin_real IS NOT NULL AND @fin_real < @ahora
        SELECT @fin_real AS desde, @ahora AS hasta,
               CAST(SUM(li.energia_wh) / 1000.0 AS DECIMAL(12, 3)) AS kwh,
               CAST(SUM(CAST(li.seg_marcha AS BIGINT)) / 3600.0 AS DECIMAL(10, 2)) AS horas_marcha,
               COUNT(DISTINCT li.equipo_num) AS ceros,
               COUNT(*) AS ventanas
        FROM dbo.LecturasInversor5min li
        JOIN dbo.Tomas tm ON tm.toma_num = li.toma_num
        JOIN dbo.CajasInversores cj ON cj.caja_id = tm.caja_id AND cj.linea_id = @linea_id
        JOIN dbo.Equipos eq ON eq.equipo_num = li.equipo_num                                          -- [V031] solo CEROS
        JOIN dbo.TiposEquipo te ON te.tipo_equipo_num = eq.tipo_equipo_num AND te.codigo = 'CERO'
        WHERE li.instante >= @fin_real AND li.instante < @ahora;
END
GO
