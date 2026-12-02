SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_auditoria_listar.sql
-- Lista de la pantalla "Registro de cambios" (V014). Solo lectura.
-- Une Auditoria + CambiosEstado clasificados por el SISTEMA (los de USUARIO ya
-- estan en Auditoria como CAMBIO_ESTADO_CLASIFICAR, no se duplican).
-- Fechas UTC: @desde inclusivo, @hasta exclusivo. @tam se limita a 1..200.
-- Devuelve 3 conjuntos:
--   1) filas: id, fuente, fecha, accion, categoria, area, origen, resultado, usuario,
--      entidad, entidad_id, cero, caja, sonda, valor_anterior, valor_nuevo, detalle,
--      motivo   (ORDER BY fecha DESC, id; OFFSET @desplazar FETCH @tam)
--   2) contadores (mismo filtro CON area): cambios, manuales, automaticos, fallos
--   3) por_area   (mismo filtro SIN area): todo, seg, pla, aju, pro, man
-- cero / caja / sonda: de JSON ($.cero, $.caja, $.rom) o de entidad_id cuando la
-- entidad es Sondas (rom) o CajasInversores (caja). Si el JSON no es valido, no falla.
--
-- REVISION DE RENDIMIENTO: cada rama filtra por fecha ANTES del UNION ALL (usa
-- IX_Auditoria_Fecha). El resultado filtrado se materializa una vez en #reg y de
-- ahi salen los tres conjuntos, asi la auditoria se recorre una sola vez. Sin
-- @desde/@hasta recorre todo el rango: la pantalla siempre debe enviarlos.
-- Si la auditoria llega a millones de filas, revisar el plan y valorar un indice
-- en (fecha DESC) con las columnas de filtro o limitar el rango maximo en el backend.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_auditoria_listar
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

    CREATE TABLE #reg (
        id             VARCHAR(36)   NOT NULL,
        fuente         VARCHAR(14)   NOT NULL,
        fecha          DATETIME2(3)  NOT NULL,
        accion         VARCHAR(80)   NOT NULL,
        categoria      VARCHAR(30)   NULL,
        area           CHAR(3)       NULL,
        origen         VARCHAR(10)   NULL,
        resultado      VARCHAR(20)   NOT NULL,
        usuario        NVARCHAR(50)  NULL,
        entidad        VARCHAR(50)   NULL,
        entidad_id     NVARCHAR(100) NULL,
        cero           NVARCHAR(100) NULL,
        caja           NVARCHAR(100) NULL,
        sonda          NVARCHAR(100) NULL,
        valor_anterior NVARCHAR(MAX) NULL,
        valor_nuevo    NVARCHAR(MAX) NULL,
        detalle        NVARCHAR(1000) NULL,
        motivo         NVARCHAR(500) NULL
    );

    -- Rama 1: Auditoria (fecha filtrada primero; JSON invalido = sin extraer, sin error)
    INSERT INTO #reg
    SELECT CONVERT(VARCHAR(36), a.auditoria_id), 'AUDITORIA', a.fecha, a.accion, a.categoria, a.area, a.origen,
           a.resultado, a.username, a.entidad, a.entidad_id,
           COALESCE(JSON_VALUE(j.nuevo, '$.cero'), JSON_VALUE(j.anterior, '$.cero')),
           COALESCE(JSON_VALUE(j.nuevo, '$.caja'), JSON_VALUE(j.anterior, '$.caja'),
                    CASE WHEN a.entidad = 'CajasInversores' THEN a.entidad_id END),
           COALESCE(JSON_VALUE(j.nuevo, '$.rom'), JSON_VALUE(j.anterior, '$.rom'),
                    CASE WHEN a.entidad = 'Sondas' THEN a.entidad_id END),
           a.valor_anterior, a.valor_nuevo, a.detalle, a.motivo
    FROM dbo.Auditoria a
    CROSS APPLY (SELECT CASE WHEN ISJSON(a.valor_nuevo)    = 1 THEN a.valor_nuevo    END AS nuevo,
                        CASE WHEN ISJSON(a.valor_anterior) = 1 THEN a.valor_anterior END AS anterior) j
    WHERE (@desde IS NULL OR a.fecha >= @desde)
      AND (@hasta IS NULL OR a.fecha <  @hasta)
      AND (@usuario IS NULL OR a.username = @usuario)
      AND (@categoria IS NULL OR a.categoria = @categoria)
      AND (@resultado IS NULL OR a.resultado = @resultado)
      AND (@incluir_ingresos = 1 OR a.categoria IS NULL OR a.categoria <> 'INGRESO');

    -- Rama 2: cambios de estado clasificados por el SISTEMA
    INSERT INTO #reg
    SELECT CONVERT(VARCHAR(36), c.cambio_id), 'CAMBIO_ESTADO', c.clasificado_en, 'CAMBIO_ESTADO_SISTEMA', 'ESTADO', 'MAN', 'AUTOMATICO',
           'EXITO', NULL, 'CambiosEstado', CONVERT(NVARCHAR(100), c.cambio_id),
           e.codigo, cj.codigo, NULL,
           N'{"motivo":null,"estado":"PENDIENTE"}',
           (SELECT c.motivo AS motivo, c.estado AS estado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES),
           c.detalle, c.nota
    FROM dbo.CambiosEstado c
    JOIN dbo.EquiposCero e            ON e.equipo_id = c.equipo_id
    LEFT JOIN dbo.Tomas t             ON t.toma_id = c.toma_id
    LEFT JOIN dbo.CajasInversores cj  ON cj.caja_id = t.caja_id
    WHERE c.clasificado_por = 'SISTEMA'
      AND c.clasificado_en IS NOT NULL
      AND (@desde IS NULL OR c.clasificado_en >= @desde)
      AND (@hasta IS NULL OR c.clasificado_en <  @hasta)
      AND @usuario IS NULL
      AND (@categoria IS NULL OR @categoria = 'ESTADO')
      AND (@resultado IS NULL OR @resultado = 'EXITO');

    -- El filtro por CERO se aplica sobre el valor ya calculado
    IF @cero IS NOT NULL
        DELETE FROM #reg WHERE cero IS NULL OR cero <> @cero;

    -- 1) filas
    SELECT id, fuente, fecha, accion, categoria, area, origen, resultado, usuario, entidad, entidad_id,
           cero, caja, sonda, valor_anterior, valor_nuevo, detalle, motivo
    FROM #reg
    WHERE @area IS NULL OR area = @area
    ORDER BY fecha DESC, id
    OFFSET @desplazar ROWS FETCH NEXT @tam ROWS ONLY;

    -- 2) contadores (con area)
    SELECT COUNT(*)                                                   AS cambios,
           ISNULL(SUM(CASE WHEN origen = 'MANUAL'     THEN 1 ELSE 0 END), 0) AS manuales,
           ISNULL(SUM(CASE WHEN origen = 'AUTOMATICO' THEN 1 ELSE 0 END), 0) AS automaticos,
           ISNULL(SUM(CASE WHEN resultado <> 'EXITO'  THEN 1 ELSE 0 END), 0) AS fallos
    FROM #reg
    WHERE @area IS NULL OR area = @area;

    -- 3) por area (sin area)
    SELECT COUNT(*)                                                   AS todo,
           ISNULL(SUM(CASE WHEN area = 'SEG' THEN 1 ELSE 0 END), 0)   AS seg,
           ISNULL(SUM(CASE WHEN area = 'PLA' THEN 1 ELSE 0 END), 0)   AS pla,
           ISNULL(SUM(CASE WHEN area = 'AJU' THEN 1 ELSE 0 END), 0)   AS aju,
           ISNULL(SUM(CASE WHEN area = 'PRO' THEN 1 ELSE 0 END), 0)   AS pro,
           ISNULL(SUM(CASE WHEN area = 'MAN' THEN 1 ELSE 0 END), 0)   AS man
    FROM #reg;

    DROP TABLE #reg;
END
GO
