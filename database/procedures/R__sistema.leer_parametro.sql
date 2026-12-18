SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sistema.leer_parametro.sql  (F07, esquema nuevo v2; requiere V072 sistema.Parametros)
-- Lee parametros de sistema.Parametros. Solo lectura, sin verificar actor.
--   @clave NULL  -> todos los parametros vigentes en @instante (clave, ambito, ambito_id, valor, vigente_desde, descripcion, solo_lectura).
--   @clave dado  -> resultado 1: el valor aplicable en @instante (NULL = ahora UTC), con la misma precedencia de dbo.fn_vx_parametro:
--                   el ambito pedido (@ambito + @ambito_id, si no es GLOBAL) y, si no hay fila, el GLOBAL. Sin filas = la clave no existe.
--                   Columnas: clave, ambito, ambito_id, valor, vigente_desde, descripcion, solo_lectura.
--   @con_historial = 1 -> resultado 2: todas las vigencias de la clave (filtradas por @ambito/@ambito_id si se dan), de la mas
--                   nueva a la mas vieja, con valor_anterior, valor, vigente_desde, vigente_hasta, quien (username), cambiado_por, motivo.
-- Re-ejecutable (CREATE OR ALTER). Solo se crea en VERTEX_V2.
-- ============================================================
CREATE OR ALTER PROCEDURE sistema.leer_parametro
    @clave         VARCHAR(80)  = NULL,
    @ambito        VARCHAR(16)  = NULL,
    @ambito_id     VARCHAR(40)  = NULL,
    @instante      DATETIME2(3) = NULL,
    @con_historial BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @t DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    SET @clave = NULLIF(LTRIM(RTRIM(@clave)), '');
    SET @ambito = NULLIF(UPPER(LTRIM(RTRIM(@ambito))), '');
    SET @ambito_id = NULLIF(LTRIM(RTRIM(@ambito_id)), '');

    IF @clave IS NULL
    BEGIN
        SELECT p.clave, p.ambito, p.ambito_id, p.valor, p.vigente_desde, p.descripcion, p.solo_lectura
        FROM sistema.Parametros p
        WHERE p.vigente_desde <= @t AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t)
        ORDER BY p.clave, p.ambito, p.ambito_id;
        RETURN;
    END

    SELECT TOP (1) p.clave, p.ambito, p.ambito_id, p.valor, p.vigente_desde, p.descripcion, p.solo_lectura
    FROM sistema.Parametros p
    WHERE p.clave = @clave AND p.vigente_desde <= @t AND (p.vigente_hasta IS NULL OR p.vigente_hasta > @t)
      AND ((@ambito IS NOT NULL AND @ambito <> 'GLOBAL' AND @ambito_id IS NOT NULL AND p.ambito = @ambito AND p.ambito_id = @ambito_id)
           OR (p.ambito = 'GLOBAL' AND p.ambito_id IS NULL))
    ORDER BY CASE WHEN p.ambito = 'GLOBAL' THEN 1 ELSE 0 END, p.vigente_desde DESC;

    IF @con_historial = 1
        SELECT p.parametro_num, p.clave, p.ambito, p.ambito_id, p.valor_anterior, p.valor, p.vigente_desde, p.vigente_hasta,
               u.username AS quien, p.cambiado_por, p.motivo
        FROM sistema.Parametros p
        LEFT JOIN seguridad.Usuarios u ON u.usuario_id = p.cambiado_por
        WHERE p.clave = @clave AND (@ambito IS NULL OR p.ambito = @ambito) AND (@ambito_id IS NULL OR p.ambito_id = @ambito_id)
        ORDER BY p.vigente_desde DESC, p.parametro_num DESC;
END
GO
