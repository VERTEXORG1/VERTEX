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
-- R__sp_vx_nodo_historial_v2.sql  (F07, esquema v2; version de R__sp_vx_nodo_historial.sql)
-- ESCRITA, SIN APLICAR. Historial de ESP32 de una caja (o de un ESP32 por su MAC), del mas reciente al mas antiguo. Solo lectura. Sin ninguno de los dos o sin filas: 50404.
-- CAMBIO DE FIRMA: @mac pasa a opcional y se agrega @caja_codigo (el historial ya no vive en AsignacionNodoCaja, que no existe en v2: sale de v2.Auditoria accion CAJA_NODO_ASIGNAR, valor_anterior/valor_nuevo {mac, firmware, instalada_en}).
--   Cada periodo: mac, caja, desde (instalada_en), hasta (NULL = vigente; = desde del siguiente), motivo, usuario. El ESP32 anterior a la primera reasignacion sale de valor_anterior de esa primera fila; una caja sin reasignaciones sale con su MAC actual (motivo «Alta o migracion»).
-- REVERSA: DROP PROCEDURE dbo.sp_vx_nodo_historial_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_nodo_historial_v2
    @mac         VARCHAR(17) = NULL,
    @caja_codigo VARCHAR(8)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @mac = UPPER(REPLACE(REPLACE(NULLIF(LTRIM(RTRIM(@mac)), ''), ':', ''), '-', ''));
    SET @caja_codigo = UPPER(NULLIF(LTRIM(RTRIM(@caja_codigo)), ''));
    IF @mac IS NULL AND @caja_codigo IS NULL THROW 50400, N'Indique la MAC o la caja.', 1;
    DECLARE @p TABLE (mac CHAR(12), caja VARCHAR(8), desde DATETIME2(0), hasta DATETIME2(0), motivo NVARCHAR(600), usuario NVARCHAR(200));
    WITH a AS (
        SELECT au.auditoria_num, au.fecha, au.entidad_id AS caja, au.motivo, au.username,
               CAST(JSON_VALUE(au.valor_nuevo, '$.mac') AS CHAR(12)) AS mac_n, TRY_CAST(JSON_VALUE(au.valor_nuevo, '$.instalada_en') AS DATETIME2(0)) AS desde_n,
               CAST(JSON_VALUE(au.valor_anterior, '$.mac') AS CHAR(12)) AS mac_a, TRY_CAST(JSON_VALUE(au.valor_anterior, '$.instalada_en') AS DATETIME2(0)) AS desde_a,
               ROW_NUMBER() OVER (PARTITION BY au.entidad_id ORDER BY au.fecha, au.auditoria_num) AS rn
        FROM v2.Auditoria au WHERE au.accion = 'CAJA_NODO_ASIGNAR' AND au.entidad = 'Cajas'
    )
    INSERT INTO @p (mac, caja, desde, hasta, motivo, usuario)
    SELECT mac_n, caja, ISNULL(desde_n, CAST(fecha AS DATETIME2(0))),
           LEAD(ISNULL(desde_n, CAST(fecha AS DATETIME2(0)))) OVER (PARTITION BY caja ORDER BY fecha, auditoria_num), motivo, username
    FROM a
    UNION ALL
    SELECT mac_a, caja, desde_a, ISNULL(desde_n, CAST(fecha AS DATETIME2(0))), N'Alta o migracion (anterior a la primera reasignacion)', NULL
    FROM a WHERE rn = 1 AND mac_a IS NOT NULL
    UNION ALL
    SELECT c.mac, c.codigo, c.instalada_en, NULL, N'Alta o migracion', NULL
    FROM v2.Cajas c WHERE NOT EXISTS (SELECT 1 FROM a WHERE a.caja = c.codigo);
    IF NOT EXISTS (SELECT 1 FROM @p WHERE (@mac IS NULL OR mac = @mac) AND (@caja_codigo IS NULL OR caja = @caja_codigo))
        THROW 50404, N'El nodo o la caja no tienen historial.', 1;
    SELECT mac, caja, desde, hasta, motivo, usuario
    FROM @p WHERE (@mac IS NULL OR mac = @mac) AND (@caja_codigo IS NULL OR caja = @caja_codigo)
    ORDER BY desde DESC, hasta DESC;
END
GO
SET NOEXEC OFF;
GO
