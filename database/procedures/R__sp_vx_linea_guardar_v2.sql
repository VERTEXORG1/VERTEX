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
-- R__sp_vx_linea_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_linea_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de una linea (= v2.Sistemas). Solo ADMINISTRADOR (50403). Clave (@planta_codigo, @codigo; @area_codigo desambigua si el codigo se repite en dos secciones). @planta_codigo NULL = la unica planta activa.
-- Al crear: @nombre obligatorio; @numero NULL = el siguiente entre los sistemas del mismo tipo de la planta; @area_codigo NULL = la seccion de otro sistema del mismo tipo en la planta. NULL conserva. @motivo obligatorio. Sin cambio: cambio = 0, no audita. Audita LINEA_GUARDAR (entidad Sistemas).
-- CAMBIOS DE FIRMA: @area_codigo = Secciones.codigo (antes Areas.codigo); se QUITA @descripcion (v2.Sistemas no tiene la columna); @lado_codigo = Catalogos LADO_PLANTA (se guarda el codigo en Sistemas.lado); NUEVO al final @tipo ('transporte' por omision; proceso | almacenamiento). linea_id guid -> sistema_id SMALLINT.
--   Si cambia el numero, se recalcula el codigo L<n>-C<pp> de las cajas del sistema (antes lo copiaba CajasInversores.linea). Salida: planta_codigo, linea_codigo, linea_id (= sistema_id), numero, nombre, area_codigo, lado, centro_costo, activo, creado, cambio.
-- Requiere R__fn_vx_planta_id_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_linea_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_linea_guardar_v2
    @actor_id      UNIQUEIDENTIFIER,
    @codigo        VARCHAR(30),
    @planta_codigo VARCHAR(20)   = NULL,
    @numero        TINYINT       = NULL,
    @nombre        NVARCHAR(100) = NULL,
    @area_codigo   VARCHAR(30)   = NULL,
    @lado_codigo   VARCHAR(30)   = NULL,
    @centro_costo  VARCHAR(20)   = NULL,
    @activo        BIT           = NULL,
    @motivo        NVARCHAR(300),
    @ip_origen     VARCHAR(45)   = NULL,
    @tipo          VARCHAR(14)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @tipo   = LOWER(NULLIF(LTRIM(RTRIM(@tipo)), ''));
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'LINEA_GUARDAR', 'Sistemas', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo de la linea es obligatorio.', 1;
    IF @numero IS NOT NULL AND @numero < 1 THROW 50400, N'El numero de la linea debe ser mayor que 0.', 1;
    IF @tipo IS NOT NULL AND @tipo NOT IN ('transporte', 'proceso', 'almacenamiento') THROW 50400, N'El tipo debe ser transporte, proceso o almacenamiento.', 1;
    DECLARE @planta_num TINYINT = dbo.fn_vx_planta_id_v2(@planta_codigo);
    IF @planta_num IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;
    DECLARE @lado VARCHAR(12) = NULL;
    IF @lado_codigo IS NOT NULL
    BEGIN
        SELECT @lado = codigo FROM v2.Catalogos WHERE catalogo = 'LADO_PLANTA' AND codigo = UPPER(LTRIM(RTRIM(@lado_codigo)));
        IF @lado IS NULL THROW 50404, N'El lado de planta no existe en el catalogo LADO_PLANTA.', 1;
    END
    DECLARE @seccion_id TINYINT = NULL;
    IF @area_codigo IS NOT NULL
    BEGIN
        SELECT @seccion_id = seccion_id FROM v2.Secciones WHERE planta_num = @planta_num AND codigo = UPPER(LTRIM(RTRIM(@area_codigo)));
        IF @seccion_id IS NULL THROW 50404, N'El area (seccion) no existe en la planta.', 1;
    END
    BEGIN TRANSACTION;
    DECLARE @id SMALLINT = NULL, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX), @n INT;
    SELECT @n = COUNT(*), @id = MAX(s.sistema_id) FROM v2.Sistemas s WITH (UPDLOCK, HOLDLOCK) JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
    WHERE sc.planta_num = @planta_num AND s.codigo = @codigo AND (@seccion_id IS NULL OR s.seccion_id = @seccion_id);
    IF @n > 1 THROW 50409, N'El codigo esta repetido en varias secciones de la planta: indique @area_codigo.', 1;
    IF @n = 0
    BEGIN
        SET @id = NULL;
        IF @nombre IS NULL THROW 50400, N'El nombre de la linea es obligatorio.', 1;
        SET @tipo = ISNULL(@tipo, 'transporte');
        IF @seccion_id IS NULL
            SELECT TOP (1) @seccion_id = s.seccion_id FROM v2.Sistemas s JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
            WHERE sc.planta_num = @planta_num AND s.tipo = @tipo ORDER BY s.numero;
        IF @seccion_id IS NULL THROW 50400, N'Indique el area (seccion) del sistema: la planta no tiene otro del mismo tipo de la que tomarla.', 1;
        IF @numero IS NULL
            SELECT @numero = ISNULL(MAX(s.numero), 0) + 1 FROM v2.Sistemas s JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
            WHERE sc.planta_num = @planta_num AND s.tipo = @tipo;
        IF EXISTS (SELECT 1 FROM v2.Sistemas s JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id WHERE sc.planta_num = @planta_num AND s.tipo = @tipo AND s.numero = @numero)
            THROW 50409, N'Ya existe un sistema de ese tipo con ese numero en la planta.', 1;
        SET @creado = 1;
        DECLARE @nueva TABLE (sistema_id SMALLINT);
        INSERT INTO v2.Sistemas (seccion_id, tipo, codigo, nombre, numero) OUTPUT inserted.sistema_id INTO @nueva VALUES (@seccion_id, @tipo, @codigo, @nombre, @numero);
        SELECT @id = sistema_id FROM @nueva;
    END
    ELSE
    BEGIN
        IF @numero IS NOT NULL AND EXISTS (SELECT 1 FROM v2.Sistemas s JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
                                           JOIN v2.Sistemas me ON me.sistema_id = @id
                                           WHERE sc.planta_num = @planta_num AND s.tipo = me.tipo AND s.numero = @numero AND s.sistema_id <> @id)
            THROW 50409, N'Ya existe otro sistema de ese tipo con ese numero en la planta.', 1;
        SET @antes = (SELECT codigo, tipo, numero, nombre, seccion_id, lado, centro_costo, activo FROM v2.Sistemas WHERE sistema_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END
    UPDATE v2.Sistemas
    SET nombre = ISNULL(@nombre, nombre), numero = ISNULL(@numero, numero), seccion_id = ISNULL(@seccion_id, seccion_id),
        lado = ISNULL(@lado, lado), centro_costo = ISNULL(@centro_costo, centro_costo), activo = ISNULL(@activo, activo)
    WHERE sistema_id = @id;
    SET @despues = (SELECT codigo, tipo, numero, nombre, seccion_id, lado, centro_costo, activo FROM v2.Sistemas WHERE sistema_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'LINEA_GUARDAR', 'Sistemas', @codigo, @antes, @despues, @motivo, @ip_origen;
    -- el codigo de la caja lleva el numero del sistema (L<n>-C<pp>): se mantiene al dia
    UPDATE c SET codigo = CONCAT('L', s.numero, '-C', RIGHT(CONCAT('0', c.posicion), 2))
    FROM v2.Cajas c JOIN v2.Sistemas s ON s.sistema_id = c.sistema_id
    WHERE c.sistema_id = @id AND c.codigo <> CONCAT('L', s.numero, '-C', RIGHT(CONCAT('0', c.posicion), 2));
    COMMIT TRANSACTION;
    SELECT p.codigo AS planta_codigo, s.codigo AS linea_codigo, s.sistema_id AS linea_id, s.numero, s.nombre, sc.codigo AS area_codigo,
           s.lado, s.centro_costo, s.activo, @creado AS creado, @cambio AS cambio
    FROM v2.Sistemas s
    JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
    JOIN v2.Plantas p ON p.planta_num = sc.planta_num
    WHERE s.sistema_id = @id;
END
GO
SET NOEXEC OFF;
GO
