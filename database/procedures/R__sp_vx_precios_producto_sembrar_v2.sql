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
-- R__sp_vx_precios_producto_sembrar_v2.sql  (F07, esquema v2; version de R__sp_vx_precios_producto_sembrar.sql)
-- ESCRITA, SIN APLICAR. Misma logica: siembra PRIMERA y SEGUNDA por producto x formato de v2.ProduccionLotes sin precio vigente. Solo ADMINISTRADOR (50403);
-- @motivo 10 a 300 (50400). Audita PRECIO_PRODUCTO_GUARDAR en v2.Auditoria. Devuelve 1 fila: sembrados. Idempotente.
-- CAMBIOS: v2.PreciosProducto.planta_num es NOT NULL (la vieja aceptaba planta NULL = general): se siembra para la planta ACTIVA unica (si hay 0 o varias: 50400);
--   calidad_valor_id -> calidad_catalogo_id (v2.Catalogos, catalogo CALIDAD_PRODUCTO). La firma no cambia. REVERSA: DROP PROCEDURE dbo.sp_vx_precios_producto_sembrar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_precios_producto_sembrar_v2
    @actor_id  UNIQUEIDENTIFIER,
    @motivo    NVARCHAR(300),
    @desde     DATE = '2026-07-01',
    @ip_origen VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = N'semilla';
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'PRECIO_PRODUCTO_GUARDAR', 'PreciosProducto', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    IF @desde IS NULL THROW 50400, N'Indica desde cuando rigen los precios.', 1;
    DECLARE @planta TINYINT;
    IF (SELECT COUNT(*) FROM v2.Plantas WHERE activa = 1) <> 1 THROW 50400, N'Se necesita exactamente una planta activa para sembrar los precios.', 1;
    SELECT @planta = planta_num FROM v2.Plantas WHERE activa = 1;

    BEGIN TRANSACTION;
    ;WITH base (ancho, largo, primera) AS (
        SELECT * FROM (VALUES (30, 60, 46500), (60, 60, 48000), (31, 101, 65500), (58, 118, 70900), (19, 118, 78700), (29, 118, 78700)) v (a, l, p)
    ),
    pares AS (
        SELECT DISTINCT l.producto_id, l.formato_id, f.ancho_cm, f.largo_cm
        FROM v2.ProduccionLotes l JOIN v2.ProduccionFormatos f ON f.formato_id = l.formato_id
    ),
    precios AS (
        SELECT pa.producto_id, pa.formato_id, ISNULL(b.primera, 55700) AS primera
        FROM pares pa LEFT JOIN base b ON b.ancho = pa.ancho_cm AND b.largo = pa.largo_cm
    )
    INSERT INTO v2.PreciosProducto (planta_num, producto_id, formato_id, calidad_catalogo_id, desde, hasta, cop_m2, fuente, es_estimado)
    SELECT @planta, pr.producto_id, pr.formato_id, cv.catalogo_id, @desde, NULL,
           CASE cv.codigo WHEN 'PRIMERA' THEN pr.primera ELSE ROUND(pr.primera * 0.95, 0) END,
           N'sintesis_energia_y_precio_m2 - tienda oficial, leido 03/12/2026 (sin IVA; precio de lista, no de fabrica)',
           1
    FROM precios pr
    JOIN v2.Catalogos cv ON cv.catalogo = 'CALIDAD_PRODUCTO' AND cv.codigo IN ('PRIMERA', 'SEGUNDA') AND cv.activo = 1
    WHERE NOT EXISTS (SELECT 1 FROM v2.PreciosProducto x
                      WHERE x.planta_num = @planta AND x.producto_id = pr.producto_id AND x.formato_id = pr.formato_id
                        AND x.calidad_catalogo_id = cv.catalogo_id AND x.hasta IS NULL);
    DECLARE @n INT = @@ROWCOUNT;
    IF @n > 0
    BEGIN
        DECLARE @nuevo NVARCHAR(MAX) = (SELECT @n AS sembrados, @desde AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PRECIO_PRODUCTO_GUARDAR', 'PreciosProducto', @id_texto, NULL, @nuevo, @motivo, @ip_origen;
    END
    COMMIT TRANSACTION;
    SELECT @n AS sembrados;
END
GO

SET NOEXEC OFF;
GO
