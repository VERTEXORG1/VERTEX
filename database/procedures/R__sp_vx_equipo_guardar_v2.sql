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
-- R__sp_vx_equipo_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_equipo_guardar.sql)  ESCRITA, SIN APLICAR.
-- Alta o edicion de un equipo generico: un CERO (movil) o un motor de tramo (fijo en un tramo de correa). Solo administrador (50403). Misma logica y errores (50400/50404/50409).
-- CAMBIOS DE FIRMA:
--   TIPO y PERFIL: v2.TiposEquipo absorbio PerfilesEquipo (una fila por perfil; grupo = tipo viejo CERO / MOTOR_TRAMO_CORREA). @tipo_equipo_codigo acepta el codigo del tipo v2 (CERO_DOBLE, MT...) o el GRUPO (CERO);
--     @perfil_codigo se conserva y, si viene, fija el tipo v2 (debe ser del grupo indicado, 50400). Alta con solo el grupo: el perfil activo con menos motores esperados (igual que antes). Edicion: se puede cambiar de perfil
--     dentro del mismo grupo; de grupo no (50400).
--   @linea_codigo -> @sistema_codigo (v2.Sistemas; planta/seccion/sistema); @num_serie -> @serie; @descripcion ELIMINADO (v2.Equipos no lo tiene); @area_codigo se conserva solo para validar que exista (50404): v2.Equipos no guarda area, sale
--     de sistema_id -> seccion_id.
--   Sin cambio: @actor_id, @codigo, @planta_codigo, @nombre, @tramo_codigo, @fabricante, @modelo, @anio_fabricacion, @tiene_postdata, @activo, @rol, @principal_codigo, @motivo, @ip_origen.
--   equipo_num SMALLINT lo asigna este procedimiento (MAX + 1, bajo bloqueo). Baja con el equipo en un inversor: 50409 EQUIPO_EN_INVERSOR (antes EQUIPO_EN_TOMA).
-- Salida: codigo, tipo (= grupo), perfil (= codigo del tipo v2), nombre, area (seccion), linea (sistema), tramo, tiene_postdata, activo, creado, cambio (mismos nombres que antes).
-- Depende de dbo.sp_vx_equipo_rol_cambiar_v2 (otro encargo; se llama con la MISMA lista posicional de la vieja: @actor_id, @codigo, @rol, @principal_codigo, NULL, NULL, NULL, 'MANUAL', @motivo, @ip_origen, 1).
-- Re-ejecutable. REVERSA: DROP PROCEDURE dbo.sp_vx_equipo_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_equipo_guardar_v2
    @actor_id           UNIQUEIDENTIFIER,
    @codigo             VARCHAR(30)   = NULL,
    @tipo_equipo_codigo VARCHAR(30)   = NULL,
    @planta_codigo      VARCHAR(20)   = NULL,
    @nombre             NVARCHAR(100) = NULL,
    @perfil_codigo      VARCHAR(30)   = NULL,
    @area_codigo        VARCHAR(30)   = NULL,
    @sistema_codigo     VARCHAR(30)   = NULL,
    @tramo_codigo       VARCHAR(20)   = NULL,
    @serie              VARCHAR(50)   = NULL,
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
    SET @tipo_equipo_codigo = UPPER(NULLIF(LTRIM(RTRIM(@tipo_equipo_codigo)), ''));
    SET @perfil_codigo = UPPER(NULLIF(LTRIM(RTRIM(@perfil_codigo)), ''));

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'EQUIPO_GUARDAR', 'Equipos', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;

    -- Tipo pedido: exacto (perfil o codigo de tipo v2) o solo un grupo
    DECLARE @tipo_exacto SMALLINT = NULL, @grupo_pedido VARCHAR(30) = NULL;
    IF @perfil_codigo IS NOT NULL
    BEGIN
        SELECT @tipo_exacto = tipo_equipo_num FROM v2.TiposEquipo
        WHERE codigo = @perfil_codigo AND (@tipo_equipo_codigo IS NULL OR grupo = @tipo_equipo_codigo OR codigo = @tipo_equipo_codigo);
        IF @tipo_exacto IS NULL THROW 50400, N'El perfil no existe o no es del tipo de este equipo.', 1;
    END
    ELSE IF @tipo_equipo_codigo IS NOT NULL
    BEGIN
        SELECT @tipo_exacto = tipo_equipo_num FROM v2.TiposEquipo WHERE codigo = @tipo_equipo_codigo;
        IF @tipo_exacto IS NULL
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM v2.TiposEquipo WHERE grupo = @tipo_equipo_codigo) THROW 50404, N'El tipo de equipo no existe.', 1;
            SET @grupo_pedido = @tipo_equipo_codigo;
        END
    END

    BEGIN TRANSACTION;

    DECLARE @num SMALLINT = NULL, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX), @tipo_actual SMALLINT, @grupo_actual VARCHAR(30);
    IF @codigo IS NOT NULL
        SELECT @num = e.equipo_num, @tipo_actual = e.tipo_equipo_num FROM v2.Equipos e WITH (UPDLOCK, HOLDLOCK) WHERE e.codigo = @codigo;

    DECLARE @tipo_num SMALLINT, @movil BIT, @prefijo VARCHAR(10);
    DECLARE @planta_num TINYINT, @sistema_id SMALLINT = NULL, @tramo_id SMALLINT = NULL;
    IF @num IS NULL
    BEGIN
        IF @tipo_exacto IS NULL AND @grupo_pedido IS NULL THROW 50400, N'El tipo de equipo es obligatorio al crear un equipo.', 1;
        SET @tipo_num = @tipo_exacto;
        IF @tipo_num IS NULL
            SELECT TOP (1) @tipo_num = tipo_equipo_num FROM v2.TiposEquipo WHERE grupo = @grupo_pedido AND activo = 1 ORDER BY motores_esperados, codigo;
        IF @tipo_num IS NULL THROW 50400, N'El tipo no tiene un perfil activo: indique @perfil_codigo.', 1;
        SET @planta_num = dbo.fn_vx_planta_id_v2(@planta_codigo);
        IF @planta_num IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;
    END
    ELSE
    BEGIN
        SELECT @grupo_actual = grupo FROM v2.TiposEquipo WHERE tipo_equipo_num = @tipo_actual;
        IF (@tipo_exacto IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.TiposEquipo WHERE tipo_equipo_num = @tipo_exacto AND grupo = @grupo_actual))
           OR (@grupo_pedido IS NOT NULL AND @grupo_pedido <> @grupo_actual)
            THROW 50400, N'El tipo de un equipo existente no se puede cambiar.', 1;
        SET @tipo_num = ISNULL(@tipo_exacto, @tipo_actual);
        SELECT @planta_num = se.planta_num FROM v2.Equipos e JOIN v2.Sistemas s ON s.sistema_id = e.sistema_id JOIN v2.Secciones se ON se.seccion_id = s.seccion_id
        WHERE e.equipo_num = @num;
        IF @planta_num IS NULL SET @planta_num = dbo.fn_vx_planta_id_v2(@planta_codigo);
    END
    SELECT @movil = es_movil, @prefijo = prefijo_codigo FROM v2.TiposEquipo WHERE tipo_equipo_num = @tipo_num;

    -- Sistema y tramo
    IF @tramo_codigo IS NOT NULL
    BEGIN
        IF @movil = 1 THROW 50400, N'Un equipo movil no va en un tramo: quite el tramo.', 1;
        IF @sistema_codigo IS NULL
            THROW 50400, N'Indique el sistema del tramo (@sistema_codigo).', 1;
    END
    IF @sistema_codigo IS NOT NULL
    BEGIN
        IF @planta_num IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;
        SET @sistema_id = dbo.fn_vx_linea_id_v2(@planta_num, @sistema_codigo);
        IF @sistema_id IS NULL THROW 50404, N'El sistema no existe.', 1;
    END
    IF @tramo_codigo IS NOT NULL
    BEGIN
        SELECT @tramo_id = tramo_id FROM v2.Tramos WHERE sistema_id = @sistema_id AND codigo = UPPER(LTRIM(RTRIM(@tramo_codigo)));
        IF @tramo_id IS NULL THROW 50404, N'El tramo no existe en ese sistema.', 1;
    END
    IF @area_codigo IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Secciones WHERE planta_num = @planta_num AND codigo = UPPER(LTRIM(RTRIM(@area_codigo))))
        THROW 50404, N'El area no existe en la planta.', 1;

    IF @num IS NULL
    BEGIN
        IF @movil = 0 AND @tramo_id IS NULL THROW 50400, N'Un equipo fijo necesita su tramo (@sistema_codigo y @tramo_codigo).', 1;

        IF @codigo IS NULL
        BEGIN
            IF @prefijo IS NULL THROW 50400, N'El tipo no tiene prefijo de codigo: indique @codigo.', 1;
            SELECT @codigo = @prefijo + RIGHT('000' + CAST(ISNULL(MAX(TRY_CAST(SUBSTRING(codigo, LEN(@prefijo) + 1, 10) AS INT)), 0) + 1 AS VARCHAR(10)), 3)
            FROM v2.Equipos WHERE codigo LIKE @prefijo + '[0-9]%';
        END
        SET @nombre = ISNULL(@nombre, @codigo);
        SET @creado = 1;
        SELECT @num = ISNULL(MAX(equipo_num), 0) + 1 FROM v2.Equipos WITH (UPDLOCK, HOLDLOCK);
        INSERT INTO v2.Equipos (equipo_num, codigo, nombre, tipo_equipo_num, sistema_id, tramo_id, tiene_postdata, revisar_antes_uso, activo)
        VALUES (@num, @codigo, @nombre, @tipo_num, @sistema_id, @tramo_id, 0, 0, 1);
    END
    ELSE
    BEGIN
        IF @activo = 0 AND EXISTS (SELECT 1 FROM v2.MovimientosEquipo WHERE equipo_num = @num AND inversor_num IS NOT NULL AND hasta IS NULL)
            THROW 50409, N'EQUIPO_EN_INVERSOR: retire el equipo de su inversor antes de darlo de baja.', 1;
        SET @antes = (SELECT codigo, nombre, tipo_equipo_num, sistema_id, tramo_id, serie, fabricante, modelo, anio_fabricacion, tiene_postdata, activo
                      FROM v2.Equipos WHERE equipo_num = @num FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END

    UPDATE v2.Equipos
    SET nombre = ISNULL(@nombre, nombre), tipo_equipo_num = @tipo_num, sistema_id = ISNULL(@sistema_id, sistema_id), tramo_id = ISNULL(@tramo_id, tramo_id),
        serie = ISNULL(@serie, serie), fabricante = ISNULL(@fabricante, fabricante), modelo = ISNULL(@modelo, modelo),
        anio_fabricacion = ISNULL(@anio_fabricacion, anio_fabricacion), tiene_postdata = ISNULL(@tiene_postdata, tiene_postdata),
        activo = ISNULL(@activo, activo)
    WHERE equipo_num = @num;

    SET @despues = (SELECT codigo, nombre, tipo_equipo_num, sistema_id, tramo_id, serie, fabricante, modelo, anio_fabricacion, tiene_postdata, activo
                    FROM v2.Equipos WHERE equipo_num = @num FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'EQUIPO_GUARDAR', 'Equipos', @codigo, @antes, @despues, @motivo, @ip_origen;

    IF @rol IS NOT NULL
        EXEC dbo.sp_vx_equipo_rol_cambiar_v2 @actor_id, @codigo, @rol, @principal_codigo, NULL, NULL, NULL, 'MANUAL', @motivo, @ip_origen, 1;

    COMMIT TRANSACTION;

    SELECT e.codigo, t.grupo AS tipo, t.codigo AS perfil, e.nombre, se.codigo AS area, s.codigo AS linea, tr.codigo AS tramo,
           e.tiene_postdata, e.activo, @creado AS creado, @cambio AS cambio
    FROM v2.Equipos e
    JOIN v2.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
    LEFT JOIN v2.Sistemas s ON s.sistema_id = e.sistema_id
    LEFT JOIN v2.Secciones se ON se.seccion_id = s.seccion_id
    LEFT JOIN v2.Tramos tr ON tr.tramo_id = e.tramo_id
    WHERE e.equipo_num = @num;
END
GO
