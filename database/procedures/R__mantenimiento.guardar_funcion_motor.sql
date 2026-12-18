SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.guardar_funcion_motor.sql  (F07, esquema v2; version de R__sp_vx_funcion_motor_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de una funcion de motor (BOMBA, AGITADOR, TRACCION_CORREA...). Solo ADMINISTRADOR (50403). @motivo obligatorio. NULL conserva. Audita FUNCION_MOTOR_GUARDAR.
-- mantenimiento.FuncionesMotor tiene una fila por (tipo_equipo_num, funcion_motor_id) (absorbe PerfilesEquipoFuncion). @tipo_equipo_codigo = codigo de planta.TiposEquipo (un perfil) o, si no hay, el GRUPO
--   (CERO | MOTOR_TRAMO_CORREA = el tipo viejo): la funcion se crea o edita en TODOS los perfiles de ese grupo con el mismo funcion_motor_id (MAX + 1 global al crear: no es IDENTITY).
--   Tipo inexistente: 50404. Al crear, @nombre obligatorio. Una funcion que falta en alguno de los perfiles destino se agrega ahi (con el nombre existente si @nombre es NULL).
-- Resultado: una fila por perfil afectado: funcion_motor_id, tipo_equipo_codigo (codigo del perfil), codigo, nombre, activo, creado, cambio. (Antes una fila.)
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE mantenimiento.guardar_funcion_motor;
-- ============================================================
CREATE OR ALTER PROCEDURE mantenimiento.guardar_funcion_motor
    @actor_id           UNIQUEIDENTIFIER,
    @tipo_equipo_codigo VARCHAR(30),
    @codigo             VARCHAR(20),
    @nombre             NVARCHAR(60) = NULL,
    @activo             BIT          = NULL,
    @motivo             NVARCHAR(300),
    @ip_origen          VARCHAR(45)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'FUNCION_MOTOR_GUARDAR', 'FuncionesMotor', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo de la funcion es obligatorio.', 1;

    DECLARE @t VARCHAR(30) = UPPER(LTRIM(RTRIM(@tipo_equipo_codigo)));
    DECLARE @tipos TABLE (tipo_equipo_num SMALLINT PRIMARY KEY);
    INSERT INTO @tipos (tipo_equipo_num) SELECT tipo_equipo_num FROM planta.TiposEquipo WHERE codigo = @t;
    IF NOT EXISTS (SELECT 1 FROM @tipos)
        INSERT INTO @tipos (tipo_equipo_num) SELECT tipo_equipo_num FROM planta.TiposEquipo WHERE grupo = @t;
    IF NOT EXISTS (SELECT 1 FROM @tipos) THROW 50404, N'El tipo de equipo no existe.', 1;

    BEGIN TRANSACTION;
    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX), @nombre_ex NVARCHAR(240);
    SELECT TOP (1) @id = f.funcion_motor_id, @nombre_ex = f.nombre
    FROM mantenimiento.FuncionesMotor f WITH (UPDLOCK, HOLDLOCK) JOIN @tipos t ON t.tipo_equipo_num = f.tipo_equipo_num WHERE f.codigo = @codigo
    ORDER BY f.funcion_motor_id;
    IF @id IS NULL
    BEGIN
        IF @nombre IS NULL THROW 50400, N'El nombre de la funcion es obligatorio.', 1;
        SET @creado = 1;
        SET @id = (SELECT ISNULL(MAX(funcion_motor_id), 0) + 1 FROM mantenimiento.FuncionesMotor WITH (UPDLOCK, HOLDLOCK));
    END
    ELSE
        SET @antes = (SELECT f.tipo_equipo_num, f.codigo, f.nombre, f.activo FROM mantenimiento.FuncionesMotor f JOIN @tipos t ON t.tipo_equipo_num = f.tipo_equipo_num
                      WHERE f.funcion_motor_id = @id ORDER BY f.tipo_equipo_num FOR JSON PATH, INCLUDE_NULL_VALUES);

    INSERT INTO mantenimiento.FuncionesMotor (tipo_equipo_num, funcion_motor_id, codigo, nombre, activo)
    SELECT t.tipo_equipo_num, @id, @codigo, COALESCE(@nombre, @nombre_ex), ISNULL(@activo, 1)
    FROM @tipos t
    WHERE NOT EXISTS (SELECT 1 FROM mantenimiento.FuncionesMotor f WHERE f.tipo_equipo_num = t.tipo_equipo_num AND f.funcion_motor_id = @id);
    UPDATE f SET nombre = ISNULL(@nombre, f.nombre), activo = ISNULL(@activo, f.activo)
    FROM mantenimiento.FuncionesMotor f JOIN @tipos t ON t.tipo_equipo_num = f.tipo_equipo_num WHERE f.funcion_motor_id = @id;
    SET @despues = (SELECT f.tipo_equipo_num, f.codigo, f.nombre, f.activo FROM mantenimiento.FuncionesMotor f JOIN @tipos t ON t.tipo_equipo_num = f.tipo_equipo_num
                    WHERE f.funcion_motor_id = @id ORDER BY f.tipo_equipo_num FOR JSON PATH, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC seguridad.auditar @actor_id, @username, @contexto, 'FUNCION_MOTOR_GUARDAR', 'FuncionesMotor', @codigo, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT f.funcion_motor_id, te.codigo AS tipo_equipo_codigo, f.codigo, f.nombre, f.activo, @creado AS creado, @cambio AS cambio
    FROM mantenimiento.FuncionesMotor f
    JOIN @tipos t ON t.tipo_equipo_num = f.tipo_equipo_num
    JOIN planta.TiposEquipo te ON te.tipo_equipo_num = f.tipo_equipo_num
    WHERE f.funcion_motor_id = @id
    ORDER BY f.tipo_equipo_num;
END
GO
