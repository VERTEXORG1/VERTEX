SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__seguridad.listar_auditoria.sql  (F07, esquema v2; version de R__sp_vx_auditoria_listar.sql). ESCRITA, SIN APLICAR.
-- Lista del "Registro de cambios": seguridad.Auditoria + bandeja.AvisosBandeja clasificados por el SISTEMA. Solo lectura. Misma firma, mismos 3 conjuntos y columnas
-- (id sigue siendo texto: auditoria_num / cambio_num). Fechas UTC: @desde inclusivo, @hasta exclusivo.
-- CAMBIOS: #reg -> variable de tabla @reg (sin tempdb: evita choque de collation); Auditoria.auditoria_id -> auditoria_num; EquiposCero/Puntos/CajasInversores ->
--   planta.Equipos (codigo) y red.Cajas (CambiosEstado.caja_num directo); entidad 'Cajas' (y la vieja 'CajasInversores' en filas historicas) da la columna caja.
-- Filtro por seccion: el backend lo aplica con seguridad.listar_secciones_permitidas (la auditoria se filtra por @area SEG/PLA/AJU/PRO/MAN, que no es la seccion de planta).
-- RENDIMIENTO (26/12/2026): se pagina primero por llaves (@llaves, @pag); JSON, valor_*, detalle, motivo y nombres solo para la pagina; cero solo con @cero.
-- REVERSA: DROP PROCEDURE seguridad.listar_auditoria;
-- ============================================================
CREATE OR ALTER PROCEDURE seguridad.listar_auditoria
    @desde            DATETIME2(3) = NULL,
    @hasta            DATETIME2(3) = NULL,
    @area             CHAR(3)      = NULL,
    @desplazar        INT          = 0,
    @tam              INT          = 25,
    @usuario          NVARCHAR(50) = NULL,
    @categoria        VARCHAR(30)  = NULL,
    @cero             VARCHAR(30)  = NULL,
    @resultado        VARCHAR(20)  = NULL,
    @incluir_ingresos BIT          = 1
AS
BEGIN
    SET NOCOUNT ON;
    IF @desplazar IS NULL OR @desplazar < 0 SET @desplazar = 0;
    IF @tam IS NULL OR @tam < 1 SET @tam = 25;
    IF @tam > 200 SET @tam = 200;
    IF @incluir_ingresos IS NULL SET @incluir_ingresos = 1;
    IF @area = '' SET @area = NULL;

    -- Llaves: solo lo que usan el filtro, el orden y los conteos (cero solo si se pide @cero)
    DECLARE @llaves TABLE (
        id             VARCHAR(36)    NOT NULL,
        fuente         VARCHAR(14)    NOT NULL,
        num            BIGINT         NOT NULL,
        fecha          DATETIME2(3)   NOT NULL,
        area           CHAR(3)        NULL,
        origen         VARCHAR(10)    NULL,
        resultado      VARCHAR(20)    NOT NULL,
        cero           NVARCHAR(100)  NULL
    );
    DECLARE @pag TABLE (fuente VARCHAR(14) NOT NULL, num BIGINT NOT NULL);
    DECLARE @reg TABLE (
        id             VARCHAR(36)    NOT NULL,
        fuente         VARCHAR(14)    NOT NULL,
        fecha          DATETIME2(3)   NOT NULL,
        accion         VARCHAR(80)    NOT NULL,
        categoria      VARCHAR(30)    NULL,
        area           CHAR(3)        NULL,
        origen         VARCHAR(10)    NULL,
        resultado      VARCHAR(20)    NOT NULL,
        usuario        NVARCHAR(100)  NULL,
        entidad        VARCHAR(50)    NULL,
        entidad_id     NVARCHAR(200)  NULL,
        cero           NVARCHAR(100)  NULL,
        caja           NVARCHAR(100)  NULL,
        sonda          NVARCHAR(100)  NULL,
        valor_anterior NVARCHAR(MAX)  NULL,
        valor_nuevo    NVARCHAR(MAX)  NULL,
        detalle        NVARCHAR(2000) NULL,
        motivo         NVARCHAR(1000) NULL
    );

    INSERT INTO @llaves
    SELECT CONVERT(VARCHAR(36), a.auditoria_num), 'AUDITORIA', a.auditoria_num, a.fecha, a.area, a.origen, a.resultado,
           CASE WHEN @cero IS NOT NULL THEN
                COALESCE(JSON_VALUE(CASE WHEN ISJSON(a.valor_nuevo)    = 1 THEN a.valor_nuevo    END, '$.cero'),
                         JSON_VALUE(CASE WHEN ISJSON(a.valor_anterior) = 1 THEN a.valor_anterior END, '$.cero'))
           END
    FROM seguridad.Auditoria a
    WHERE (@desde IS NULL OR a.fecha >= @desde)
      AND (@hasta IS NULL OR a.fecha <  @hasta)
      AND (@usuario IS NULL OR a.username = @usuario)
      AND (@categoria IS NULL OR a.categoria = @categoria)
      AND (@resultado IS NULL OR a.resultado = @resultado)
      AND (@incluir_ingresos = 1 OR a.categoria IS NULL OR a.categoria <> 'INGRESO');

    INSERT INTO @llaves
    SELECT CONVERT(VARCHAR(36), c.cambio_num), 'CAMBIO_ESTADO', c.cambio_num, c.clasificado_en, 'MAN', 'AUTOMATICO', 'EXITO', e.codigo
    FROM bandeja.AvisosBandeja c
    JOIN planta.Equipos e       ON e.equipo_num = c.equipo_num
    WHERE c.clasificado_por = 'SISTEMA'
      AND c.clasificado_en IS NOT NULL
      AND (@desde IS NULL OR c.clasificado_en >= @desde)
      AND (@hasta IS NULL OR c.clasificado_en <  @hasta)
      AND @usuario IS NULL
      AND (@categoria IS NULL OR @categoria = 'ESTADO')
      AND (@resultado IS NULL OR @resultado = 'EXITO');

    IF @cero IS NOT NULL
        DELETE FROM @llaves WHERE cero IS NULL OR cero <> @cero;

    INSERT INTO @pag
    SELECT fuente, num
    FROM @llaves
    WHERE @area IS NULL OR area = @area
    ORDER BY fecha DESC, id
    OFFSET @desplazar ROWS FETCH NEXT @tam ROWS ONLY;

    INSERT INTO @reg
    SELECT CONVERT(VARCHAR(36), a.auditoria_num), 'AUDITORIA', a.fecha, a.accion, a.categoria, a.area, a.origen,
           a.resultado, a.username, a.entidad, a.entidad_id,
           COALESCE(JSON_VALUE(j.nuevo, '$.cero'), JSON_VALUE(j.anterior, '$.cero')),
           COALESCE(JSON_VALUE(j.nuevo, '$.caja'), JSON_VALUE(j.anterior, '$.caja'),
                    CASE WHEN a.entidad IN ('Cajas', 'CajasInversores') THEN a.entidad_id END),
           COALESCE(JSON_VALUE(j.nuevo, '$.rom'), JSON_VALUE(j.anterior, '$.rom'),
                    CASE WHEN a.entidad = 'Sondas' THEN a.entidad_id END),
           a.valor_anterior, a.valor_nuevo, a.detalle, a.motivo
    FROM @pag p
    JOIN seguridad.Auditoria a  ON a.auditoria_num = p.num
    CROSS APPLY (SELECT CASE WHEN ISJSON(a.valor_nuevo)    = 1 THEN a.valor_nuevo    END AS nuevo,
                        CASE WHEN ISJSON(a.valor_anterior) = 1 THEN a.valor_anterior END AS anterior) j
    WHERE p.fuente = 'AUDITORIA';

    INSERT INTO @reg
    SELECT CONVERT(VARCHAR(36), c.cambio_num), 'CAMBIO_ESTADO', c.clasificado_en, 'CAMBIO_ESTADO_SISTEMA', 'ESTADO', 'MAN', 'AUTOMATICO',
           'EXITO', NULL, 'CambiosEstado', CONVERT(NVARCHAR(200), c.cambio_num),
           e.codigo, cj.codigo, NULL,
           N'{"motivo":null,"estado":"PENDIENTE"}',
           (SELECT c.motivo AS motivo, c.estado AS estado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES),
           c.detalle, c.nota
    FROM @pag p
    JOIN bandeja.AvisosBandeja c ON c.cambio_num = p.num
    JOIN planta.Equipos e       ON e.equipo_num = c.equipo_num
    LEFT JOIN red.Cajas cj   ON cj.caja_num = c.caja_num
    WHERE p.fuente = 'CAMBIO_ESTADO';

    SELECT id, fuente, fecha, accion, categoria, area, origen, resultado, usuario, entidad, entidad_id,
           cero, caja, sonda, valor_anterior, valor_nuevo, detalle, motivo
    FROM @reg
    ORDER BY fecha DESC, id;

    SELECT COUNT(*)                                                          AS cambios,
           ISNULL(SUM(CASE WHEN origen = 'MANUAL'     THEN 1 ELSE 0 END), 0) AS manuales,
           ISNULL(SUM(CASE WHEN origen = 'AUTOMATICO' THEN 1 ELSE 0 END), 0) AS automaticos,
           ISNULL(SUM(CASE WHEN resultado <> 'EXITO'  THEN 1 ELSE 0 END), 0) AS fallos
    FROM @llaves
    WHERE @area IS NULL OR area = @area;

    SELECT COUNT(*)                                                   AS todo,
           ISNULL(SUM(CASE WHEN area = 'SEG' THEN 1 ELSE 0 END), 0)   AS seg,
           ISNULL(SUM(CASE WHEN area = 'PLA' THEN 1 ELSE 0 END), 0)   AS pla,
           ISNULL(SUM(CASE WHEN area = 'AJU' THEN 1 ELSE 0 END), 0)   AS aju,
           ISNULL(SUM(CASE WHEN area = 'PRO' THEN 1 ELSE 0 END), 0)   AS pro,
           ISNULL(SUM(CASE WHEN area = 'MAN' THEN 1 ELSE 0 END), 0)   AS man
    FROM @llaves;
END
GO
