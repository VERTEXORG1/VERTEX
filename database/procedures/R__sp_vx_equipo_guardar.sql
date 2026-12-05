SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_equipo_guardar.sql  (F07 · S2 · V018)
-- Alta o edicion de un equipo generico: un CERO (movil) o un motor de tramo (fijo en un tramo de correa). Solo administrador (50403).
--   - Clave: @codigo. Si es NULL al crear, se genera con el prefijo del tipo (TiposEquipo.prefijo_codigo) y el siguiente
--     numero de 3 cifras (CERO-071, MT-121...). @tipo_equipo_codigo es obligatorio al crear y no cambia despues (50400).
--   - Perfil: @perfil_codigo (SIMPLE/DOBLE/MOTOR_TRAMO...; debe ser del mismo tipo, 50400). NULL al crear = el perfil activo
--     del tipo con menos motores esperados. Area: @area_codigo, o la de la linea/tramo, la de otro equipo del mismo tipo o la de la primera linea de la planta (50400 si no hay).
--   - Movil => sin tramo (50400 si se envia @tramo_codigo); fijo => @tramo_codigo obligatorio al crear; su linea sale del tramo.
--     @linea_codigo (solo para moviles) la deja como linea del equipo.
--   - @tiene_postdata = 1 marca el dispositivo de ajuste automatico de frecuencia. @activo = 0 se rechaza (50409 EQUIPO_EN_TOMA)
--     si el equipo esta en una toma.
--   - @rol (+ @principal_codigo): si el tipo usa roles, abre el rol inicial (llama sp_vx_equipo_rol_cambiar).
--   - NULL conserva el valor actual. @motivo obligatorio. Nada cambia: cambio = 0. Audita EQUIPO_GUARDAR.
-- Devuelve: codigo, tipo, perfil, nombre, area, linea, tramo, tiene_postdata, activo, creado (0/1), cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_equipo_guardar
    @actor_id           UNIQUEIDENTIFIER,
    @codigo             VARCHAR(30)   = NULL,
    @tipo_equipo_codigo VARCHAR(30)   = NULL,
    @planta_codigo      VARCHAR(20)   = NULL,
    @nombre             NVARCHAR(100) = NULL,
    @perfil_codigo      VARCHAR(30)   = NULL,
    @area_codigo        VARCHAR(30)   = NULL,
    @linea_codigo       VARCHAR(30)   = NULL,
    @tramo_codigo       VARCHAR(20)   = NULL,
    @descripcion        NVARCHAR(300) = NULL,
    @num_serie          VARCHAR(50)   = NULL,
    @fabricante         NVARCHAR(100) = NULL,
    @modelo             NVARCHAR(100) = NULL,
    @anio_fabricacion   SMALLINT      = NULL,
    @tiene_postdata     BIT           = NULL,
    @activo             BIT           = NULL,
    @rol                VARCHAR(9)    = NULL,
    @principal_codigo   VARCHAR(30)   = NULL,
    @motivo             NVARCHAR(300),
    @ip_origen          VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'EQUIPO_GUARDAR', 'Equipos', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;

    DECLARE @tipo_num SMALLINT = NULL, @tipo_guid UNIQUEIDENTIFIER = NULL, @movil BIT, @prefijo VARCHAR(10), @usa_roles BIT;
    IF @tipo_equipo_codigo IS NOT NULL
    BEGIN
        SELECT @tipo_num = tipo_equipo_num, @tipo_guid = tipo_equipo_id, @movil = es_movil, @prefijo = prefijo_codigo, @usa_roles = usa_roles
        FROM dbo.TiposEquipo WHERE codigo = UPPER(LTRIM(RTRIM(@tipo_equipo_codigo)));
        IF @tipo_num IS NULL THROW 50404, N'El tipo de equipo no existe.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @id UNIQUEIDENTIFIER = NULL, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX), @tipo_actual SMALLINT;
    IF @codigo IS NOT NULL
        SELECT @id = equipo_id, @tipo_actual = tipo_equipo_num FROM dbo.Equipos WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;

    DECLARE @planta_id UNIQUEIDENTIFIER, @linea_id UNIQUEIDENTIFIER = NULL, @tramo_id INT = NULL, @area_id UNIQUEIDENTIFIER = NULL, @perfil_id UNIQUEIDENTIFIER = NULL;
    IF @id IS NULL
    BEGIN
        IF @tipo_num IS NULL THROW 50400, N'El tipo de equipo es obligatorio al crear un equipo.', 1;
        SET @planta_id = dbo.fn_vx_planta_id(@planta_codigo);
        IF @planta_id IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;
    END
    ELSE
    BEGIN
        IF @tipo_num IS NOT NULL AND @tipo_num <> @tipo_actual THROW 50400, N'El tipo de un equipo existente no se puede cambiar.', 1;
        SELECT @tipo_num = t.tipo_equipo_num, @tipo_guid = t.tipo_equipo_id, @movil = t.es_movil, @usa_roles = t.usa_roles
        FROM dbo.TiposEquipo t WHERE t.tipo_equipo_num = @tipo_actual;
        SELECT @planta_id = planta_id FROM dbo.Equipos WHERE equipo_id = @id;
    END

    -- Linea y tramo
    IF @tramo_codigo IS NOT NULL
    BEGIN
        IF @movil = 1 THROW 50400, N'Un equipo movil no va en un tramo: quite el tramo.', 1;
        IF @linea_codigo IS NULL
            THROW 50400, N'Indique la linea del tramo (@linea_codigo).', 1;
    END
    IF @linea_codigo IS NOT NULL
    BEGIN
        SET @linea_id = dbo.fn_vx_linea_id(@planta_id, @linea_codigo);
        IF @linea_id IS NULL THROW 50404, N'La linea no existe.', 1;
    END
    IF @tramo_codigo IS NOT NULL
    BEGIN
        SELECT @tramo_id = tramo_id FROM dbo.TramosLinea WHERE linea_id = @linea_id AND codigo = UPPER(LTRIM(RTRIM(@tramo_codigo)));
        IF @tramo_id IS NULL THROW 50404, N'El tramo no existe en esa linea.', 1;
    END

    IF @perfil_codigo IS NOT NULL
    BEGIN
        SELECT @perfil_id = perfil_id FROM dbo.PerfilesEquipo WHERE codigo = UPPER(LTRIM(RTRIM(@perfil_codigo))) AND tipo_equipo_num = @tipo_num;
        IF @perfil_id IS NULL THROW 50400, N'El perfil no existe o no es del tipo de este equipo.', 1;
    END
    IF @area_codigo IS NOT NULL
    BEGIN
        SELECT @area_id = area_id FROM dbo.Areas WHERE planta_id = @planta_id AND codigo = UPPER(LTRIM(RTRIM(@area_codigo)));
        IF @area_id IS NULL THROW 50404, N'El area no existe en la planta.', 1;
    END

    IF @id IS NULL
    BEGIN
        IF @movil = 0 AND @tramo_id IS NULL THROW 50400, N'Un equipo fijo necesita su tramo (@linea_codigo y @tramo_codigo).', 1;
        IF @perfil_id IS NULL
            SELECT TOP (1) @perfil_id = perfil_id FROM dbo.PerfilesEquipo WHERE tipo_equipo_num = @tipo_num AND activo = 1 ORDER BY motores_esperados, codigo;
        IF @perfil_id IS NULL THROW 50400, N'El tipo no tiene un perfil activo: indique @perfil_codigo.', 1;
        IF @area_id IS NULL AND @linea_id IS NOT NULL SELECT @area_id = area_id FROM dbo.Lineas WHERE linea_id = @linea_id;
        IF @area_id IS NULL
            SELECT TOP (1) @area_id = area_id FROM dbo.Equipos WHERE planta_id = @planta_id AND tipo_equipo_num = @tipo_num ORDER BY creado_en DESC;
        IF @area_id IS NULL
            SELECT TOP (1) @area_id = area_id FROM dbo.Lineas WHERE planta_id = @planta_id ORDER BY numero;
        IF @area_id IS NULL THROW 50400, N'Indique el area del equipo: no hay otro equipo ni linea de donde tomarla.', 1;

        IF @codigo IS NULL
        BEGIN
            IF @prefijo IS NULL THROW 50400, N'El tipo no tiene prefijo de codigo: indique @codigo.', 1;
            SELECT @codigo = @prefijo + RIGHT('000' + CAST(ISNULL(MAX(TRY_CAST(SUBSTRING(codigo, LEN(@prefijo) + 1, 10) AS INT)), 0) + 1 AS VARCHAR(10)), 3)
            FROM dbo.Equipos WHERE codigo LIKE @prefijo + '[0-9]%';
        END
        SET @nombre = ISNULL(@nombre, @codigo);
        SET @creado = 1;
        DECLARE @nuevo TABLE (equipo_id UNIQUEIDENTIFIER);
        INSERT INTO dbo.Equipos (codigo, nombre, tipo_equipo_id, tipo_equipo_num, perfil_id, area_id, planta_id, linea_id, tramo_id)
        OUTPUT inserted.equipo_id INTO @nuevo VALUES (@codigo, @nombre, @tipo_guid, @tipo_num, @perfil_id, @area_id, @planta_id, @linea_id, @tramo_id);
        SELECT @id = equipo_id FROM @nuevo;
    END
    ELSE
    BEGIN
        IF @activo = 0 AND EXISTS (SELECT 1 FROM dbo.TomaInversorHistorial WHERE equipo_id = @id AND hasta IS NULL)
            THROW 50409, N'EQUIPO_EN_TOMA: retire el equipo de su toma antes de darlo de baja.', 1;
        SET @antes = (SELECT codigo, nombre, perfil_id, area_id, linea_id, tramo_id, descripcion, num_serie, fabricante, modelo, [año_fabricacion] AS anio_fabricacion, tiene_postdata, activo
                      FROM dbo.Equipos WHERE equipo_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END

    UPDATE dbo.Equipos
    SET nombre = ISNULL(@nombre, nombre), perfil_id = ISNULL(@perfil_id, perfil_id), area_id = ISNULL(@area_id, area_id),
        linea_id = ISNULL(@linea_id, linea_id), tramo_id = ISNULL(@tramo_id, tramo_id), descripcion = ISNULL(@descripcion, descripcion),
        num_serie = ISNULL(@num_serie, num_serie), fabricante = ISNULL(@fabricante, fabricante), modelo = ISNULL(@modelo, modelo),
        [año_fabricacion] = ISNULL(@anio_fabricacion, [año_fabricacion]), tiene_postdata = ISNULL(@tiene_postdata, tiene_postdata),
        activo = ISNULL(@activo, activo)
    WHERE equipo_id = @id;

    SET @despues = (SELECT codigo, nombre, perfil_id, area_id, linea_id, tramo_id, descripcion, num_serie, fabricante, modelo, [año_fabricacion] AS anio_fabricacion, tiene_postdata, activo
                    FROM dbo.Equipos WHERE equipo_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'EQUIPO_GUARDAR', 'Equipos', @codigo,
                                      @antes, @despues, @motivo, @ip_origen;

    IF @rol IS NOT NULL
        EXEC dbo.sp_vx_equipo_rol_cambiar @actor_id, @codigo, @rol, @principal_codigo, NULL, NULL, NULL, 'MANUAL', @motivo, @ip_origen, 1;

    COMMIT TRANSACTION;

    SELECT e.codigo, t.codigo AS tipo, p.codigo AS perfil, e.nombre, a.codigo AS area, l.codigo AS linea, tr.codigo AS tramo,
           e.tiene_postdata, e.activo, @creado AS creado, @cambio AS cambio
    FROM dbo.Equipos e
    JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
    JOIN dbo.PerfilesEquipo p ON p.perfil_id = e.perfil_id
    JOIN dbo.Areas a ON a.area_id = e.area_id
    LEFT JOIN dbo.Lineas l ON l.linea_id = e.linea_id
    LEFT JOIN dbo.TramosLinea tr ON tr.tramo_id = e.tramo_id
    WHERE e.equipo_id = @id;
END
GO
