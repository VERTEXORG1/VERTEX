SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__planta.guardar_perfil_equipo.sql  (F07, esquema v2; version de R__sp_vx_perfil_equipo_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de un perfil de equipo (CERO_SIMPLE, CERO_DOBLE, MOTOR_TRAMO...): en v2 el perfil ES una fila de planta.TiposEquipo (PerfilesEquipo absorbida; grupo = tipo viejo)
-- y sus funciones son filas de mantenimiento.FuncionesMotor de ese tipo_equipo_num (PerfilesEquipoFuncion absorbida). Solo ADMINISTRADOR (50403). Clave: @codigo. Al crear: @tipo_equipo_codigo (un GRUPO existente,
--   50404) y @nombre obligatorios; es_movil, usa_roles y prefijo se copian de otro perfil del grupo; el grupo de un perfil existente no cambia (50400). tipo_equipo_num = MAX + 1.
-- @funciones = lista de codigos separados por coma: REEMPLAZA las del perfil (las listadas quedan activas, agregandolas si faltan con el mismo funcion_motor_id del grupo; las demas se desactivan: activo = 0,
--   no se borran por las FK de asignaciones). Cada codigo debe existir como funcion en el grupo (50404). NULL conserva. @motivo obligatorio. Audita PERFIL_EQUIPO_GUARDAR.
-- CAMBIOS DE FIRMA: @puntos_esperadas -> @inversores_esperados (columna inversores_esperados; el punto viejo es el inversor); mismo lugar en la lista. Resultado: perfil_codigo, tipo_equipo_codigo (grupo),
--   tipo_equipo_num (NUEVA), nombre, motores_esperados, sondas_esperadas, inversores_esperados, funciones, activo, creado, cambio.
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE planta.guardar_perfil_equipo;
-- ============================================================
CREATE OR ALTER PROCEDURE planta.guardar_perfil_equipo
    @actor_id             UNIQUEIDENTIFIER,
    @codigo               VARCHAR(30),
    @tipo_equipo_codigo   VARCHAR(30)   = NULL,
    @nombre               NVARCHAR(100) = NULL,
    @descripcion          NVARCHAR(500) = NULL,
    @motores_esperados    TINYINT       = NULL,
    @sondas_esperadas     TINYINT       = NULL,
    @inversores_esperados TINYINT       = NULL,
    @funciones            VARCHAR(400)  = NULL,
    @activo               BIT           = NULL,
    @motivo               NVARCHAR(300),
    @ip_origen            VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'PERFIL_EQUIPO_GUARDAR', 'TiposEquipo', @codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @codigo IS NULL THROW 50400, N'El codigo del perfil es obligatorio.', 1;
    DECLARE @grupo VARCHAR(30) = NULL;
    IF @tipo_equipo_codigo IS NOT NULL
    BEGIN
        SELECT TOP (1) @grupo = grupo FROM planta.TiposEquipo WHERE grupo = UPPER(LTRIM(RTRIM(@tipo_equipo_codigo)));
        IF @grupo IS NULL THROW 50404, N'El tipo de equipo no existe.', 1;
    END

    BEGIN TRANSACTION;
    DECLARE @num SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX), @grupo_actual VARCHAR(30);
    SELECT @num = tipo_equipo_num, @grupo_actual = grupo FROM planta.TiposEquipo WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;
    IF @num IS NULL
    BEGIN
        IF @grupo IS NULL THROW 50400, N'El tipo de equipo es obligatorio al crear un perfil.', 1;
        IF @nombre IS NULL THROW 50400, N'El nombre del perfil es obligatorio.', 1;
        SET @creado = 1;
        SET @num = (SELECT ISNULL(MAX(tipo_equipo_num), 0) + 1 FROM planta.TiposEquipo WITH (UPDLOCK, HOLDLOCK));
        INSERT INTO planta.TiposEquipo (tipo_equipo_num, codigo, grupo, nombre, descripcion, es_movil, usa_roles, prefijo_codigo, motores_esperados, sondas_esperadas, inversores_esperados, activo)
        SELECT TOP (1) @num, @codigo, @grupo, @nombre, @descripcion, es_movil, usa_roles, prefijo_codigo, 0, 0, 0, 1
        FROM planta.TiposEquipo WHERE grupo = @grupo ORDER BY tipo_equipo_num;
        SET @grupo_actual = @grupo;
    END
    ELSE
    BEGIN
        IF @grupo IS NOT NULL AND @grupo <> @grupo_actual THROW 50400, N'El tipo de un perfil existente no se puede cambiar.', 1;
        SET @antes = (SELECT p.codigo, p.nombre, p.descripcion, p.motores_esperados, p.sondas_esperadas, p.inversores_esperados, p.activo,
                             (SELECT STRING_AGG(f.codigo, ',') WITHIN GROUP (ORDER BY f.codigo) FROM mantenimiento.FuncionesMotor f WHERE f.tipo_equipo_num = p.tipo_equipo_num AND f.activo = 1) AS funciones
                      FROM planta.TiposEquipo p WHERE p.tipo_equipo_num = @num FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END
    UPDATE planta.TiposEquipo
    SET nombre = ISNULL(@nombre, nombre), descripcion = ISNULL(@descripcion, descripcion),
        motores_esperados = ISNULL(@motores_esperados, motores_esperados), sondas_esperadas = ISNULL(@sondas_esperadas, sondas_esperadas),
        inversores_esperados = ISNULL(@inversores_esperados, inversores_esperados), activo = ISNULL(@activo, activo)
    WHERE tipo_equipo_num = @num;

    IF @funciones IS NOT NULL
    BEGIN
        DECLARE @lista TABLE (codigo VARCHAR(20) PRIMARY KEY);
        INSERT INTO @lista (codigo) SELECT DISTINCT UPPER(LTRIM(RTRIM(value))) FROM STRING_SPLIT(@funciones, ',') WHERE LTRIM(RTRIM(value)) <> '';
        IF EXISTS (SELECT 1 FROM @lista l WHERE NOT EXISTS (SELECT 1 FROM mantenimiento.FuncionesMotor f JOIN planta.TiposEquipo t ON t.tipo_equipo_num = f.tipo_equipo_num
                                                              WHERE t.grupo = @grupo_actual AND f.codigo = l.codigo))
            THROW 50404, N'Alguna funcion de motor no existe para el tipo del perfil.', 1;
        INSERT INTO mantenimiento.FuncionesMotor (tipo_equipo_num, funcion_motor_id, codigo, nombre, activo)
        SELECT @num, x.funcion_motor_id, x.codigo, x.nombre, 1
        FROM @lista l
        CROSS APPLY (SELECT TOP (1) f.funcion_motor_id, f.codigo, f.nombre FROM mantenimiento.FuncionesMotor f JOIN planta.TiposEquipo t ON t.tipo_equipo_num = f.tipo_equipo_num
                     WHERE t.grupo = @grupo_actual AND f.codigo = l.codigo ORDER BY f.tipo_equipo_num) x
        WHERE NOT EXISTS (SELECT 1 FROM mantenimiento.FuncionesMotor f2 WHERE f2.tipo_equipo_num = @num AND f2.funcion_motor_id = x.funcion_motor_id);
        UPDATE f SET activo = CASE WHEN EXISTS (SELECT 1 FROM @lista l WHERE l.codigo = f.codigo) THEN 1 ELSE 0 END
        FROM mantenimiento.FuncionesMotor f WHERE f.tipo_equipo_num = @num;
    END
    SET @despues = (SELECT p.codigo, p.nombre, p.descripcion, p.motores_esperados, p.sondas_esperadas, p.inversores_esperados, p.activo,
                           (SELECT STRING_AGG(f.codigo, ',') WITHIN GROUP (ORDER BY f.codigo) FROM mantenimiento.FuncionesMotor f WHERE f.tipo_equipo_num = p.tipo_equipo_num AND f.activo = 1) AS funciones
                    FROM planta.TiposEquipo p WHERE p.tipo_equipo_num = @num FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC seguridad.auditar @actor_id, @username, @contexto, 'PERFIL_EQUIPO_GUARDAR', 'TiposEquipo', @codigo, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT p.codigo AS perfil_codigo, p.grupo AS tipo_equipo_codigo, p.tipo_equipo_num, p.nombre, p.motores_esperados, p.sondas_esperadas, p.inversores_esperados,
           (SELECT STRING_AGG(f.codigo, ',') WITHIN GROUP (ORDER BY f.codigo) FROM mantenimiento.FuncionesMotor f WHERE f.tipo_equipo_num = p.tipo_equipo_num AND f.activo = 1) AS funciones,
           p.activo, @creado AS creado, @cambio AS cambio
    FROM planta.TiposEquipo p WHERE p.tipo_equipo_num = @num;
END
GO
