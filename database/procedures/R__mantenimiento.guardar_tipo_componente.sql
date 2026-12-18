SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.guardar_tipo_componente.sql  (F07, esquema v2; version de R__sp_vx_tipo_componente_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de un tipo de componente (rodamiento, POSTDATA, MOTOR_TRACCION...). En v2 el tipo es una fila de mantenimiento.Repuestos (TiposComponente absorbida; mismo repuesto_id que el
-- tipo_componente_id viejo). Solo ADMINISTRADOR (50403). Clave: @codigo. Al crear: @nombre obligatorio; repuesto_id nuevo = MAX + 1 (la tabla no es IDENTITY). @motivo obligatorio. Audita TIPO_COMPONENTE_GUARDAR.
-- Firma SIN cambios de tipo: @tipo_equipo_codigo es ahora un GRUPO de planta.TiposEquipo.grupo (CERO | MOTOR_TRAMO_CORREA) -> mantenimiento.Repuestos.grupo_equipo;
--   @perfil_codigo es un codigo de planta.TiposEquipo.codigo (PerfilesEquipo absorbida) -> mantenimiento.Repuestos.tipo_equipo_num. '' quita; NULL conserva.
-- Devuelve: repuesto_id (era tipo_componente_id), codigo, nombre, es_serializado, tipo_equipo (grupo), perfil (tipo de equipo), creado, cambio.
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE mantenimiento.guardar_tipo_componente;
-- ============================================================
CREATE OR ALTER PROCEDURE mantenimiento.guardar_tipo_componente
    @actor_id           UNIQUEIDENTIFIER,
    @codigo             VARCHAR(30),
    @nombre             NVARCHAR(100) = NULL,
    @es_serializado     BIT           = NULL,
    @tipo_equipo_codigo VARCHAR(30)   = NULL,
    @perfil_codigo      VARCHAR(30)   = NULL,
    @motivo             NVARCHAR(300),
    @ip_origen          VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'TIPO_COMPONENTE_GUARDAR', 'Repuestos', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo del tipo de componente es obligatorio.', 1;

    DECLARE @grupo VARCHAR(30) = NULL, @perfil SMALLINT = NULL, @quita_tipo BIT = 0, @quita_perfil BIT = 0;
    IF @tipo_equipo_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@tipo_equipo_codigo)) = '' SET @quita_tipo = 1;
        ELSE
        BEGIN
            SELECT TOP (1) @grupo = grupo FROM planta.TiposEquipo WHERE grupo = UPPER(LTRIM(RTRIM(@tipo_equipo_codigo)));
            IF @grupo IS NULL THROW 50404, N'El tipo de equipo no existe.', 1;
        END
    END
    IF @perfil_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@perfil_codigo)) = '' SET @quita_perfil = 1;
        ELSE
        BEGIN
            SELECT @perfil = tipo_equipo_num FROM planta.TiposEquipo WHERE codigo = UPPER(LTRIM(RTRIM(@perfil_codigo)));
            IF @perfil IS NULL THROW 50404, N'El perfil no existe.', 1;
        END
    END

    BEGIN TRANSACTION;

    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = repuesto_id FROM mantenimiento.Repuestos WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;
    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre del tipo de componente es obligatorio.', 1;
        SET @creado = 1;
        SELECT @id = CAST(ISNULL(MAX(repuesto_id), 0) + 1 AS SMALLINT) FROM mantenimiento.Repuestos WITH (UPDLOCK, HOLDLOCK);
        INSERT INTO mantenimiento.Repuestos (repuesto_id, codigo, nombre) VALUES (@id, @codigo, @nombre);
    END
    ELSE
        SET @antes = (SELECT codigo, nombre, es_serializado, grupo_equipo, tipo_equipo_num FROM mantenimiento.Repuestos WHERE repuesto_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE mantenimiento.Repuestos
    SET nombre = ISNULL(@nombre, nombre), es_serializado = ISNULL(@es_serializado, es_serializado),
        grupo_equipo = CASE WHEN @quita_tipo = 1 THEN NULL ELSE ISNULL(@grupo, grupo_equipo) END,
        tipo_equipo_num = CASE WHEN @quita_perfil = 1 THEN NULL ELSE ISNULL(@perfil, tipo_equipo_num) END
    WHERE repuesto_id = @id;

    SET @despues = (SELECT codigo, nombre, es_serializado, grupo_equipo, tipo_equipo_num FROM mantenimiento.Repuestos WHERE repuesto_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC seguridad.auditar @actor_id, @username, @contexto, 'TIPO_COMPONENTE_GUARDAR', 'Repuestos', @codigo, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT r.repuesto_id, r.codigo, r.nombre, r.es_serializado, r.grupo_equipo AS tipo_equipo, t.codigo AS perfil, @creado AS creado, @cambio AS cambio
    FROM mantenimiento.Repuestos r
    LEFT JOIN planta.TiposEquipo t ON t.tipo_equipo_num = r.tipo_equipo_num
    WHERE r.repuesto_id = @id;
END
GO
