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
-- R__sp_vx_auditoria_listar_v2.sql  (F07, esquema v2; version de R__sp_vx_auditoria_listar.sql). ESCRITA, SIN APLICAR.
-- Lista del "Registro de cambios": v2.Auditoria + v2.CambiosEstado clasificados por el SISTEMA. Solo lectura. Misma firma, mismos 3 conjuntos y columnas
-- (id sigue siendo texto: auditoria_num / cambio_num). Fechas UTC: @desde inclusivo, @hasta exclusivo.
-- CAMBIOS: #reg -> variable de tabla @reg (sin tempdb: evita choque de collation); Auditoria.auditoria_id -> auditoria_num; EquiposCero/Tomas/CajasInversores ->
--   v2.Equipos (codigo) y v2.Cajas (CambiosEstado.caja_num directo); entidad 'Cajas' (y la vieja 'CajasInversores' en filas historicas) da la columna caja.
-- Filtro por seccion: el backend lo aplica con sp_vx_permiso_seccion_verificar_v2 (la auditoria se filtra por @area SEG/PLA/AJU/PRO/MAN, que no es la seccion de planta).
-- REVERSA: DROP PROCEDURE dbo.sp_vx_auditoria_listar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_auditoria_listar_v2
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

    INSERT INTO @reg
    SELECT CONVERT(VARCHAR(36), a.auditoria_num), 'AUDITORIA', a.fecha, a.accion, a.categoria, a.area, a.origen,
           a.resultado, a.username, a.entidad, a.entidad_id,
           COALESCE(JSON_VALUE(j.nuevo, '$.cero'), JSON_VALUE(j.anterior, '$.cero')),
           COALESCE(JSON_VALUE(j.nuevo, '$.caja'), JSON_VALUE(j.anterior, '$.caja'),
                    CASE WHEN a.entidad IN ('Cajas', 'CajasInversores') THEN a.entidad_id END),
           COALESCE(JSON_VALUE(j.nuevo, '$.rom'), JSON_VALUE(j.anterior, '$.rom'),
                    CASE WHEN a.entidad = 'Sondas' THEN a.entidad_id END),
           a.valor_anterior, a.valor_nuevo, a.detalle, a.motivo
    FROM v2.Auditoria a
    CROSS APPLY (SELECT CASE WHEN ISJSON(a.valor_nuevo)    = 1 THEN a.valor_nuevo    END AS nuevo,
                        CASE WHEN ISJSON(a.valor_anterior) = 1 THEN a.valor_anterior END AS anterior) j
    WHERE (@desde IS NULL OR a.fecha >= @desde)
      AND (@hasta IS NULL OR a.fecha <  @hasta)
      AND (@usuario IS NULL OR a.username = @usuario)
      AND (@categoria IS NULL OR a.categoria = @categoria)
      AND (@resultado IS NULL OR a.resultado = @resultado)
      AND (@incluir_ingresos = 1 OR a.categoria IS NULL OR a.categoria <> 'INGRESO');

    INSERT INTO @reg
    SELECT CONVERT(VARCHAR(36), c.cambio_num), 'CAMBIO_ESTADO', c.clasificado_en, 'CAMBIO_ESTADO_SISTEMA', 'ESTADO', 'MAN', 'AUTOMATICO',
           'EXITO', NULL, 'CambiosEstado', CONVERT(NVARCHAR(200), c.cambio_num),
           e.codigo, cj.codigo, NULL,
           N'{"motivo":null,"estado":"PENDIENTE"}',
           (SELECT c.motivo AS motivo, c.estado AS estado FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES),
           c.detalle, c.nota
    FROM v2.CambiosEstado c
    JOIN v2.Equipos e       ON e.equipo_num = c.equipo_num
    LEFT JOIN v2.Cajas cj   ON cj.caja_num = c.caja_num
    WHERE c.clasificado_por = 'SISTEMA'
      AND c.clasificado_en IS NOT NULL
      AND (@desde IS NULL OR c.clasificado_en >= @desde)
      AND (@hasta IS NULL OR c.clasificado_en <  @hasta)
      AND @usuario IS NULL
      AND (@categoria IS NULL OR @categoria = 'ESTADO')
      AND (@resultado IS NULL OR @resultado = 'EXITO');

    IF @cero IS NOT NULL
        DELETE FROM @reg WHERE cero IS NULL OR cero <> @cero;

    SELECT id, fuente, fecha, accion, categoria, area, origen, resultado, usuario, entidad, entidad_id,
           cero, caja, sonda, valor_anterior, valor_nuevo, detalle, motivo
    FROM @reg
    WHERE @area IS NULL OR area = @area
    ORDER BY fecha DESC, id
    OFFSET @desplazar ROWS FETCH NEXT @tam ROWS ONLY;

    SELECT COUNT(*)                                                          AS cambios,
           ISNULL(SUM(CASE WHEN origen = 'MANUAL'     THEN 1 ELSE 0 END), 0) AS manuales,
           ISNULL(SUM(CASE WHEN origen = 'AUTOMATICO' THEN 1 ELSE 0 END), 0) AS automaticos,
           ISNULL(SUM(CASE WHEN resultado <> 'EXITO'  THEN 1 ELSE 0 END), 0) AS fallos
    FROM @reg
    WHERE @area IS NULL OR area = @area;

    SELECT COUNT(*)                                                   AS todo,
           ISNULL(SUM(CASE WHEN area = 'SEG' THEN 1 ELSE 0 END), 0)   AS seg,
           ISNULL(SUM(CASE WHEN area = 'PLA' THEN 1 ELSE 0 END), 0)   AS pla,
           ISNULL(SUM(CASE WHEN area = 'AJU' THEN 1 ELSE 0 END), 0)   AS aju,
           ISNULL(SUM(CASE WHEN area = 'PRO' THEN 1 ELSE 0 END), 0)   AS pro,
           ISNULL(SUM(CASE WHEN area = 'MAN' THEN 1 ELSE 0 END), 0)   AS man
    FROM @reg;
END
GO
