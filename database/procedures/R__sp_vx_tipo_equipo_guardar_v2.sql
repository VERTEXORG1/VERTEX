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
-- R__sp_vx_tipo_equipo_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_tipo_equipo_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de un tipo de equipo. En v2 el TIPO viejo (CERO, MOTOR_TRAMO_CORREA) es el GRUPO de v2.TiposEquipo y cada fila es un perfil (CERO_SIMPLE, CERO_DOBLE, MOTOR_TRAMO).
-- Solo ADMINISTRADOR (50403). @codigo = un grupo o un codigo de perfil (su grupo). Propiedades del tipo (es_movil, usa_roles, prefijo_codigo, activo) se aplican a TODOS los perfiles del grupo; @nombre y
--   @descripcion solo a la fila cuyo codigo = @codigo. Codigo nuevo: se crea un perfil con codigo = grupo = @codigo (nombre obligatorio, esperados 0; es_movil/usa_roles 0 si no se envian).
--   NULL conserva. @motivo obligatorio. Nada cambia: cambio = 0. Audita TIPO_EQUIPO_GUARDAR. tipo_equipo_num = MAX + 1 al crear (no es IDENTITY).
-- Resultado: una fila por perfil del grupo: tipo_equipo_codigo, tipo_equipo_num, grupo, nombre, es_movil, usa_roles, prefijo_codigo, activo, creado, cambio.
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_tipo_equipo_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_tipo_equipo_guardar_v2
    @actor_id       UNIQUEIDENTIFIER,
    @codigo         VARCHAR(30),
    @nombre         NVARCHAR(100) = NULL,
    @descripcion    NVARCHAR(300) = NULL,
    @es_movil       BIT           = NULL,
    @usa_roles      BIT           = NULL,
    @prefijo_codigo VARCHAR(10)   = NULL,
    @activo         BIT           = NULL,
    @motivo         NVARCHAR(300),
    @ip_origen      VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'TIPO_EQUIPO_GUARDAR', 'TiposEquipo', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo del tipo de equipo es obligatorio.', 1;

    BEGIN TRANSACTION;
    DECLARE @grupo VARCHAR(30), @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT TOP (1) @grupo = grupo FROM v2.TiposEquipo WITH (UPDLOCK, HOLDLOCK) WHERE grupo = @codigo OR codigo = @codigo ORDER BY CASE WHEN grupo = @codigo THEN 0 ELSE 1 END;
    IF @grupo IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre del tipo de equipo es obligatorio.', 1;
        SET @creado = 1;
        SET @grupo = @codigo;
        INSERT INTO v2.TiposEquipo (tipo_equipo_num, codigo, grupo, nombre, descripcion, es_movil, usa_roles, prefijo_codigo, motores_esperados, sondas_esperadas, inversores_esperados, activo)
        VALUES ((SELECT ISNULL(MAX(tipo_equipo_num), 0) + 1 FROM v2.TiposEquipo WITH (UPDLOCK, HOLDLOCK)), @codigo, @codigo, @nombre, @descripcion,
                ISNULL(@es_movil, 0), ISNULL(@usa_roles, 0), @prefijo_codigo, 0, 0, 0, ISNULL(@activo, 1));
    END
    ELSE
        SET @antes = (SELECT codigo, grupo, nombre, descripcion, es_movil, usa_roles, prefijo_codigo, activo FROM v2.TiposEquipo WHERE grupo = @grupo ORDER BY tipo_equipo_num FOR JSON PATH, INCLUDE_NULL_VALUES);

    UPDATE v2.TiposEquipo
    SET es_movil = ISNULL(@es_movil, es_movil), usa_roles = ISNULL(@usa_roles, usa_roles), prefijo_codigo = ISNULL(@prefijo_codigo, prefijo_codigo), activo = ISNULL(@activo, activo),
        nombre = CASE WHEN codigo = @codigo THEN ISNULL(@nombre, nombre) ELSE nombre END,
        descripcion = CASE WHEN codigo = @codigo THEN ISNULL(@descripcion, descripcion) ELSE descripcion END
    WHERE grupo = @grupo;
    SET @despues = (SELECT codigo, grupo, nombre, descripcion, es_movil, usa_roles, prefijo_codigo, activo FROM v2.TiposEquipo WHERE grupo = @grupo ORDER BY tipo_equipo_num FOR JSON PATH, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'TIPO_EQUIPO_GUARDAR', 'TiposEquipo', @codigo, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT codigo AS tipo_equipo_codigo, tipo_equipo_num, grupo, nombre, es_movil, usa_roles, prefijo_codigo, activo, @creado AS creado, @cambio AS cambio
    FROM v2.TiposEquipo WHERE grupo = @grupo ORDER BY tipo_equipo_num;
END
GO
