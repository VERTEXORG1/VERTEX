SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__mantenimiento.guardar_repuesto.sql  (F07, esquema v2; version de R__sp_vx_repuesto_guardar.sql)
-- ESCRITA, SIN APLICAR. Crea o edita un repuesto del catalogo mantenimiento.Repuestos (sin precio: va en PreciosRepuesto). Misma logica y errores (50400/50403/50404). Solo ADMINISTRADOR. Audita REPUESTO_GUARDAR.
--   @repuesto_id (edita) o @codigo (busca; si no existe, crea con @nombre obligatorio). NULL = sin cambio al editar. Devuelve la fila y `creado`.
-- CAMBIOS DE FIRMA (TiposComponente y PerfilesEquipo absorbidos en mantenimiento.Repuestos / planta.TiposEquipo, V057):
--   @repuesto_id INT -> SMALLINT (mantenimiento.Repuestos.repuesto_id NO es IDENTITY: un repuesto nuevo toma MAX + 1 bajo bloqueo).
--   @tipo_componente VARCHAR (codigo de TiposComponente) -> @generico VARCHAR(30): codigo del repuesto generico (el antiguo tipo, otra fila de mantenimiento.Repuestos) -> generico_id.
--   @tipo_equipo_id SMALLINT -> @grupo_equipo VARCHAR(30) (CERO | MOTOR_TRAMO_CORREA: el grupo de planta.TiposEquipo).   @perfil_id UNIQUEIDENTIFIER -> @tipo_equipo_num SMALLINT (planta.TiposEquipo).
--   NUEVO @es_serializado BIT.
-- Requiere R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE mantenimiento.guardar_repuesto;
-- ============================================================
CREATE OR ALTER PROCEDURE mantenimiento.guardar_repuesto
    @actor_id        UNIQUEIDENTIFIER,
    @codigo          VARCHAR(30) = NULL,
    @repuesto_id     SMALLINT = NULL,
    @nombre          NVARCHAR(150) = NULL,
    @generico        VARCHAR(30) = NULL,
    @unidad          VARCHAR(6) = NULL,
    @grupo_equipo    VARCHAR(30) = NULL,
    @tipo_equipo_num SMALLINT = NULL,
    @es_serializado  BIT = NULL,
    @codigo_sap      VARCHAR(20) = NULL,
    @activo          BIT = NULL,
    @ip_origen       VARCHAR(45) = NULL,
    @motivo          NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @grupo_equipo = UPPER(NULLIF(LTRIM(RTRIM(@grupo_equipo)), ''));
    DECLARE @id_texto NVARCHAR(400) = ISNULL(@codigo, CAST(@repuesto_id AS NVARCHAR(100))), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR,ING_MANT_MECANICO,ING_MANT_ELECTRICO', 'REPUESTO_GUARDAR', 'Repuestos', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @codigo IS NOT NULL AND (@codigo LIKE '%[^A-Z0-9_-]%' OR LEN(@codigo) > 30)
        THROW 50400, N'El codigo lleva solo mayusculas, digitos, guion y guion bajo.', 1;
    DECLARE @gen SMALLINT;
    IF @generico IS NOT NULL
    BEGIN
        SELECT @gen = repuesto_id FROM mantenimiento.Repuestos WHERE codigo = UPPER(@generico);
        IF @gen IS NULL THROW 50400, N'El repuesto generico no existe.', 1;
    END
    IF @grupo_equipo IS NOT NULL AND NOT EXISTS (SELECT 1 FROM planta.TiposEquipo WHERE grupo = @grupo_equipo)
        THROW 50400, N'El grupo de equipo no existe.', 1;
    IF @tipo_equipo_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM planta.TiposEquipo WHERE tipo_equipo_num = @tipo_equipo_num)
        THROW 50400, N'El tipo de equipo no existe.', 1;

    BEGIN TRANSACTION;

    DECLARE @id SMALLINT = @repuesto_id, @creado BIT = 0, @antes NVARCHAR(MAX);
    IF @id IS NULL AND @codigo IS NOT NULL
        SELECT @id = repuesto_id FROM mantenimiento.Repuestos WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;

    IF @id IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM mantenimiento.Repuestos WHERE repuesto_id = @id) THROW 50404, N'El repuesto no existe.', 1;
        IF @codigo IS NOT NULL AND @codigo <> (SELECT codigo FROM mantenimiento.Repuestos WHERE repuesto_id = @id)
            THROW 50400, N'El codigo de un repuesto no se cambia.', 1;
        IF @gen = @id THROW 50400, N'Un repuesto no puede ser su propio generico.', 1;
        SET @antes = (SELECT codigo, nombre, generico_id, unidad, grupo_equipo, tipo_equipo_num, es_serializado, codigo_sap, activo FROM mantenimiento.Repuestos WHERE repuesto_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        UPDATE mantenimiento.Repuestos SET nombre = ISNULL(@nombre, nombre), generico_id = ISNULL(@gen, generico_id), unidad = ISNULL(@unidad, unidad),
               grupo_equipo = ISNULL(@grupo_equipo, grupo_equipo), tipo_equipo_num = ISNULL(@tipo_equipo_num, tipo_equipo_num),
               es_serializado = ISNULL(@es_serializado, es_serializado),
               codigo_sap = ISNULL(@codigo_sap, codigo_sap), activo = ISNULL(@activo, activo) WHERE repuesto_id = @id;
    END
    ELSE
    BEGIN
        IF @codigo IS NULL OR @nombre IS NULL THROW 50400, N'Para crear un repuesto indica codigo y nombre.', 1;
        SELECT @id = CAST(ISNULL(MAX(repuesto_id), 0) + 1 AS SMALLINT) FROM mantenimiento.Repuestos WITH (UPDLOCK, HOLDLOCK);
        INSERT INTO mantenimiento.Repuestos (repuesto_id, codigo, nombre, es_serializado, grupo_equipo, tipo_equipo_num, generico_id, unidad, codigo_sap, activo)
        VALUES (@id, @codigo, @nombre, ISNULL(@es_serializado, 0), @grupo_equipo, @tipo_equipo_num, @gen, ISNULL(@unidad, 'UND'), @codigo_sap, ISNULL(@activo, 1));
        SET @creado = 1;
    END

    DECLARE @despues NVARCHAR(MAX) = (SELECT codigo, nombre, generico_id, unidad, grupo_equipo, tipo_equipo_num, es_serializado, codigo_sap, activo FROM mantenimiento.Repuestos WHERE repuesto_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cod VARCHAR(30) = (SELECT codigo FROM mantenimiento.Repuestos WHERE repuesto_id = @id);
    SET @motivo = ISNULL(@motivo, @cod);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'REPUESTO_GUARDAR', 'Repuestos', @cod, @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT r.*, @creado AS creado FROM mantenimiento.Repuestos r WHERE r.repuesto_id = @id;
END
GO
