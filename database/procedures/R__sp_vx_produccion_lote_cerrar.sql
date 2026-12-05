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
-- Devuelve: 1) el cierre (lote_id, codigo, version, censado y digitado por calidad, diferencia_pct, kwh_ceros,
--   horas_marcha_ceros, ceros_usados, kwh_por_m2, cerrado_en); 2) kWh por tramo (tramo_id, numero, kwh, horas);
--   3) la fila del lote en vw_EnergiaProductoLinea (producto, formato, linea, mes) cuando ya hay cierre.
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
    @instante             DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @nota = NULLIF(LTRIM(RTRIM(@nota)), N'');
    SET @corrige_motivo = NULLIF(LTRIM(RTRIM(@corrige_motivo)), N'');
    DECLARE @id_texto NVARCHAR(100) = CAST(@lote_id AS NVARCHAR(100)), @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_produccion_verificar @actor_id, 'PROD_LOTE_CERRAR', 'ProduccionLotes', @id_texto, @ip_origen,
                                              @username OUTPUT, @contexto OUTPUT;

    IF @m2_censado_primera IS NULL OR @m2_censado_segunda IS NULL OR @m2_censado_rotura IS NULL
       OR @m2_censado_primera < 0 OR @m2_censado_segunda < 0 OR @m2_censado_rotura < 0 OR @m2_censado_tercera < 0
       OR @m2_digitado_primera < 0 OR @m2_digitado_segunda < 0 OR @m2_digitado_rotura < 0 OR @m2_digitado_tercera < 0
        THROW 50400, N'Digita los m2 censados de primera, segunda y rotura (cero o mas); la tercera es opcional.', 1;

    BEGIN TRANSACTION;

    DECLARE @estado VARCHAR(12), @codigo VARCHAR(20);
    SELECT @estado = l.estado, @codigo = l.codigo
    FROM dbo.ProduccionLotes l WITH (UPDLOCK, HOLDLOCK) WHERE l.lote_id = @lote_id;
    IF @estado IS NULL
        THROW 50404, N'El lote no existe.', 1;
    IF @estado <> 'TERMINADO'
        THROW 50409, N'Solo se cierra un lote TERMINADO.', 1;
    IF EXISTS (SELECT 1 FROM dbo.ProduccionTramos WHERE lote_id = @lote_id AND sellado_en IS NULL)
        THROW 50409, N'El lote tiene tramos sin sellar: confirma las horas antes de cerrarlo.', 1;

    DECLARE @prev TINYINT = (SELECT MAX(version) FROM dbo.ProduccionLoteCierre WITH (UPDLOCK, HOLDLOCK) WHERE lote_id = @lote_id);
    IF @prev IS NOT NULL AND (@corrige_motivo IS NULL OR LEN(@corrige_motivo) < 10)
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

    -- Energia y marcha de los CEROS en el lote
    DECLARE @kwh DECIMAL(12, 3), @horas DECIMAL(10, 2), @ceros SMALLINT;
    SELECT @kwh = SUM(t.kwh) FROM dbo.ProduccionTramos t WHERE t.lote_id = @lote_id;
    SELECT @horas = CAST(SUM(CAST(c.seg_marcha AS BIGINT)) / 3600.0 AS DECIMAL(10, 2)),
           @ceros = COUNT(DISTINCT c.equipo_id)
    FROM dbo.ProduccionTramos t JOIN dbo.ProduccionTramoCajas c ON c.tramo_id = t.tramo_id WHERE t.lote_id = @lote_id;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    INSERT INTO dbo.ProduccionLoteCierre
        (lote_id, version, corrige_motivo, m2_censado_primera, m2_censado_segunda, m2_censado_tercera, m2_censado_rotura,
         m2_digitado_primera, m2_digitado_segunda, m2_digitado_tercera, m2_digitado_rotura,
         kwh_ceros, horas_marcha_ceros, ceros_usados, nota, cerrado_por, cerrado_en)
    VALUES
        (@lote_id, @version, CASE WHEN @prev IS NULL THEN NULL ELSE @corrige_motivo END, @m2_censado_primera, @m2_censado_segunda,
         @m2_censado_tercera, @m2_censado_rotura, @m2_digitado_primera, @m2_digitado_segunda, @m2_digitado_tercera, @m2_digitado_rotura,
         @kwh, @horas, @ceros, @nota, @actor_id, @ahora);

    DECLARE @despues NVARCHAR(MAX) = (SELECT @version AS version, @m2_censado_primera AS censado_primera, @m2_censado_segunda AS censado_segunda,
                                             @m2_censado_tercera AS censado_tercera, @m2_censado_rotura AS censado_rotura,
                                             @kwh AS kwh_ceros, @horas AS horas_marcha_ceros, @ceros AS ceros_usados
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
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
           c.cerrado_en
    FROM dbo.ProduccionLoteCierre c WHERE c.lote_id = @lote_id AND c.version = @version;

    SELECT t.tramo_id, t.numero, t.kwh, t.horas FROM dbo.ProduccionTramos t WHERE t.lote_id = @lote_id ORDER BY t.numero;

    SELECT e.producto, e.formato, e.linea_codigo, e.mes, e.lotes, e.lotes_corregidos, e.kwh, e.m2_total, e.kwh_por_m2, e.ceros_usados
    FROM dbo.ProduccionLotes l
    JOIN dbo.vw_EnergiaProductoLinea e ON e.producto_id = l.producto_id AND e.formato_id = l.formato_id AND e.linea_id = l.linea_id
    WHERE l.lote_id = @lote_id
      AND e.mes = COALESCE((SELECT pm.mes FROM dbo.ProgramasMensuales pm WHERE pm.programa_id = l.programa_id),
                           DATEFROMPARTS(YEAR(l.inicio_prog), MONTH(l.inicio_prog), 1));
END
GO
