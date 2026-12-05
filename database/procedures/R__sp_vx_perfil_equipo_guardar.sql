SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_perfil_equipo_guardar.sql  (F07 · S2 · V018)
-- Alta o edicion de un perfil de equipo (CERO_SIMPLE, CERO_DOBLE, MOTOR_TRAMO, ...): cuantos motores, sondas y tomas
-- espera y que funciones de motor lo componen. Solo administrador (50403). Clave: @codigo.
-- Al crear: @tipo_equipo_codigo y @nombre obligatorios (el tipo no cambia despues: 50400).
-- @funciones = lista de codigos de funcion separados por coma; si se envia REEMPLAZA las del perfil (50404 si alguna
-- no existe para el tipo). NULL conserva. @motivo obligatorio. Nada cambia: cambio = 0. Audita PERFIL_EQUIPO_GUARDAR.
-- Devuelve: perfil_codigo, tipo_equipo_codigo, nombre, motores_esperados, sondas_esperadas, tomas_esperadas, funciones, activo, creado, cambio.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_perfil_equipo_guardar
    @actor_id           UNIQUEIDENTIFIER,
    @codigo             VARCHAR(30),
    @tipo_equipo_codigo VARCHAR(30)   = NULL,
    @nombre             NVARCHAR(100) = NULL,
    @descripcion        NVARCHAR(500) = NULL,
    @motores_esperados  TINYINT       = NULL,
    @sondas_esperadas   TINYINT       = NULL,
    @tomas_esperadas    TINYINT       = NULL,
    @funciones          VARCHAR(400)  = NULL,
    @activo             BIT           = NULL,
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
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'PERFIL_EQUIPO_GUARDAR', 'PerfilesEquipo', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo del perfil es obligatorio.', 1;

    DECLARE @tipo_num SMALLINT = NULL, @tipo_guid UNIQUEIDENTIFIER = NULL;
    IF @tipo_equipo_codigo IS NOT NULL
    BEGIN
        SELECT @tipo_num = tipo_equipo_num, @tipo_guid = tipo_equipo_id FROM dbo.TiposEquipo WHERE codigo = UPPER(LTRIM(RTRIM(@tipo_equipo_codigo)));
        IF @tipo_num IS NULL THROW 50404, N'El tipo de equipo no existe.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @id UNIQUEIDENTIFIER, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX), @tipo_actual SMALLINT;
    SELECT @id = perfil_id, @tipo_actual = tipo_equipo_num FROM dbo.PerfilesEquipo WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;

    IF @id IS NULL
    BEGIN
        IF @tipo_num IS NULL THROW 50400, N'El tipo de equipo es obligatorio al crear un perfil.', 1;
        IF @nombre IS NULL THROW 50400, N'El nombre del perfil es obligatorio.', 1;
        SET @creado = 1;
        INSERT INTO dbo.PerfilesEquipo (tipo_equipo_id, tipo_equipo_num, codigo, nombre) VALUES (@tipo_guid, @tipo_num, @codigo, @nombre);
        SELECT @id = perfil_id, @tipo_actual = tipo_equipo_num FROM dbo.PerfilesEquipo WHERE codigo = @codigo;
    END
    ELSE
    BEGIN
        IF @tipo_num IS NOT NULL AND @tipo_num <> @tipo_actual THROW 50400, N'El tipo de un perfil existente no se puede cambiar.', 1;
        SET @antes = (SELECT p.codigo, p.nombre, p.descripcion, p.motores_esperados, p.sondas_esperadas, p.tomas_esperadas, p.activo,
                             (SELECT STRING_AGG(f.codigo, ',') WITHIN GROUP (ORDER BY f.codigo)
                              FROM dbo.PerfilesEquipoFuncion pf JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = pf.funcion_motor_id
                              WHERE pf.perfil_id = p.perfil_id) AS funciones
                      FROM dbo.PerfilesEquipo p WHERE p.perfil_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END

    UPDATE dbo.PerfilesEquipo
    SET nombre = ISNULL(@nombre, nombre), descripcion = ISNULL(@descripcion, descripcion),
        motores_esperados = ISNULL(@motores_esperados, motores_esperados), sondas_esperadas = ISNULL(@sondas_esperadas, sondas_esperadas),
        tomas_esperadas = ISNULL(@tomas_esperadas, tomas_esperadas), activo = ISNULL(@activo, activo)
    WHERE perfil_id = @id;

    IF @funciones IS NOT NULL
    BEGIN
        DECLARE @lista TABLE (codigo VARCHAR(20) PRIMARY KEY);
        INSERT INTO @lista SELECT DISTINCT UPPER(LTRIM(RTRIM(value))) FROM STRING_SPLIT(@funciones, ',') WHERE LTRIM(RTRIM(value)) <> '';
        IF EXISTS (SELECT 1 FROM @lista l WHERE NOT EXISTS (SELECT 1 FROM dbo.FuncionesMotor f WHERE f.tipo_equipo_id = @tipo_actual AND f.codigo = l.codigo))
            THROW 50404, N'Alguna funcion de motor no existe para el tipo del perfil.', 1;
        DELETE pf FROM dbo.PerfilesEquipoFuncion pf WHERE pf.perfil_id = @id;
        INSERT INTO dbo.PerfilesEquipoFuncion (perfil_id, funcion_motor_id)
        SELECT @id, f.funcion_motor_id FROM @lista l JOIN dbo.FuncionesMotor f ON f.tipo_equipo_id = @tipo_actual AND f.codigo = l.codigo;
    END

    SET @despues = (SELECT p.codigo, p.nombre, p.descripcion, p.motores_esperados, p.sondas_esperadas, p.tomas_esperadas, p.activo,
                           (SELECT STRING_AGG(f.codigo, ',') WITHIN GROUP (ORDER BY f.codigo)
                            FROM dbo.PerfilesEquipoFuncion pf JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = pf.funcion_motor_id
                            WHERE pf.perfil_id = p.perfil_id) AS funciones
                    FROM dbo.PerfilesEquipo p WHERE p.perfil_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PERFIL_EQUIPO_GUARDAR', 'PerfilesEquipo', @codigo,
                                      @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT p.codigo AS perfil_codigo, t.codigo AS tipo_equipo_codigo, p.nombre, p.motores_esperados, p.sondas_esperadas, p.tomas_esperadas,
           (SELECT STRING_AGG(f.codigo, ',') WITHIN GROUP (ORDER BY f.codigo)
            FROM dbo.PerfilesEquipoFuncion pf JOIN dbo.FuncionesMotor f ON f.funcion_motor_id = pf.funcion_motor_id WHERE pf.perfil_id = p.perfil_id) AS funciones,
           p.activo, @creado AS creado, @cambio AS cambio
    FROM dbo.PerfilesEquipo p JOIN dbo.TiposEquipo t ON t.tipo_equipo_num = p.tipo_equipo_num WHERE p.perfil_id = @id;
END
GO
