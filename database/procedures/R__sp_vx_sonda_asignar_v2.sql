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
-- R__sp_vx_sonda_asignar_v2.sql  (F07, esquema v2; version de R__sp_vx_sonda_asignar.sql)
-- ESCRITA, SIN APLICAR. Asigna una sonda a un CERO y a una FUNCION de motor (v2.AsignacionesEquipo, objeto sonda): cierra la asignacion anterior de la sonda y la del CERO para esa funcion
-- y abre la nueva (sin traslape). Solo ADMINISTRADOR (50403). @motivo obligatorio (50400). Sonda o CERO inexistente: 50404; sonda de baja: 50400.
-- Si la sonda esta abierta en OTRO CERO y @confirmar_traslado = 0: 50409 'TRASLADO_REQUIERE_CONFIRMACION...'. Si el CERO ya tiene otra sonda en esa funcion, esa se cierra (reemplazo).
-- Si ya esta abierta en ese CERO y funcion: cambio = 0. @desde (NULL = ahora UTC): no futuro ni solapado (50400). Audita SONDA_ASIGNAR.
-- REGLA DEL USUARIO (funcion de la sonda): sale de la funcion del MOTOR CONECTADO A SU INVERSOR, o sea de v2.MovimientosEquipo.motor_id del movimiento vigente del CERO en un inversor.
--   @funcion_codigo (opcional) manda si se indica (debe existir para el tipo del equipo, 50404). Sin @funcion_codigo: el motor de los movimientos vigentes con inversor; si ninguno trae motor
--   (banco o sin resolver), el unico motor montado (AsignacionesEquipo objeto motor vigente); si hay varias funciones posibles o ninguna: 50400 pidiendo @funcion_codigo.
--   (El viejo, sin motor unico, elegia la primera funcion activa del tipo: ya no se adivina.)
-- CAMBIOS: AsignacionSondaCero/EquipoMotorHistorial -> v2.AsignacionesEquipo; @rom -> huella_64; ids guid -> smallint; asignacion_num = MAX + 1. Misma firma y resultado:
--   rom, cero, desde, cambio, trasladada, cero_anterior, sonda_reemplazada. Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_sonda_asignar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_sonda_asignar_v2
    @actor_id            UNIQUEIDENTIFIER,
    @rom                 VARCHAR(16),
    @equipo_codigo       VARCHAR(30),
    @motivo              NVARCHAR(300),
    @confirmar_traslado  BIT = 0,
    @ip_origen           VARCHAR(45) = NULL,
    @funcion_codigo      VARCHAR(20) = NULL,
    @desde               DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @rom    = UPPER(LTRIM(RTRIM(@rom)));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'SONDA_ASIGNAR', 'Sondas', @rom, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;
    DECLARE @huella BIGINT = CASE WHEN LEN(@rom) = 16 AND @rom NOT LIKE '%[^0-9A-F]%' THEN TRY_CONVERT(BIGINT, TRY_CONVERT(VARBINARY(8), '0x' + @rom, 1)) END;
    IF @huella IS NULL
        THROW 50400, N'El identificador de la sonda debe tener 16 caracteres hexadecimales (0-9, A-F).', 1;
    DECLARE @sonda_id SMALLINT, @estado VARCHAR(10);
    SELECT @sonda_id = sonda_id, @estado = estado FROM v2.Sondas WHERE huella_64 = @huella;
    IF @sonda_id IS NULL
        THROW 50404, N'La sonda no esta registrada.', 1;
    IF @estado = 'baja'
        THROW 50400, N'La sonda esta dada de baja y no se puede asignar.', 1;

    DECLARE @equipo_num SMALLINT, @tipo_eq SMALLINT, @funcion_id SMALLINT = NULL;
    SELECT @equipo_num = equipo_num, @tipo_eq = tipo_equipo_num FROM v2.Equipos WHERE codigo = UPPER(LTRIM(RTRIM(@equipo_codigo)));
    IF @equipo_num IS NULL
        THROW 50404, N'El CERO no existe.', 1;

    IF @funcion_codigo IS NOT NULL
    BEGIN
        SELECT @funcion_id = funcion_motor_id FROM v2.FuncionesMotor WHERE tipo_equipo_num = @tipo_eq AND codigo = UPPER(LTRIM(RTRIM(@funcion_codigo)));
        IF @funcion_id IS NULL THROW 50404, N'La funcion de motor no existe para ese equipo.', 1;
    END
    ELSE
    BEGIN
        DECLARE @f TABLE (funcion_motor_id SMALLINT PRIMARY KEY);
        INSERT INTO @f (funcion_motor_id)
        SELECT DISTINCT m.funcion_motor_id
        FROM v2.MovimientosEquipo mv JOIN v2.Motores m ON m.motor_id = mv.motor_id
        WHERE mv.equipo_num = @equipo_num AND mv.hasta IS NULL AND mv.inversor_num IS NOT NULL;
        IF NOT EXISTS (SELECT 1 FROM @f)
            INSERT INTO @f (funcion_motor_id)
            SELECT DISTINCT funcion_motor_id FROM v2.AsignacionesEquipo WHERE equipo_num = @equipo_num AND motor_id IS NOT NULL AND hasta IS NULL;
        IF (SELECT COUNT(*) FROM @f) > 1
            THROW 50400, N'El CERO tiene varios motores conectados: indique @funcion_codigo.', 1;
        SELECT @funcion_id = funcion_motor_id FROM @f;
    END
    IF @funcion_id IS NULL
        THROW 50400, N'El equipo no tiene motor conectado a un inversor ni montado: indique @funcion_codigo.', 1;
    IF NOT EXISTS (SELECT 1 FROM v2.FuncionesMotor WHERE tipo_equipo_num = @tipo_eq AND funcion_motor_id = @funcion_id)
        THROW 50400, N'La funcion del motor no corresponde al tipo del equipo.', 1;

    BEGIN TRANSACTION;
    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());
    IF @desde > SYSUTCDATETIME() THROW 50400, N'@desde no puede ser futuro.', 1;
    DECLARE @ant_equipo SMALLINT, @ant_codigo VARCHAR(30), @ant_desde DATETIME2(3), @otra_rom VARCHAR(16);
    SELECT @ant_equipo = a.equipo_num, @ant_codigo = e.codigo, @ant_desde = a.desde
    FROM v2.AsignacionesEquipo a WITH (UPDLOCK, HOLDLOCK)
    JOIN v2.Equipos e ON e.equipo_num = a.equipo_num
    WHERE a.sonda_id = @sonda_id AND a.hasta IS NULL;

    IF @ant_equipo = @equipo_num AND EXISTS (SELECT 1 FROM v2.AsignacionesEquipo WHERE sonda_id = @sonda_id AND hasta IS NULL AND funcion_motor_id = @funcion_id)
    BEGIN
        COMMIT TRANSACTION;
        SELECT @rom AS rom, @equipo_codigo AS cero, @ant_desde AS desde, CAST(0 AS BIT) AS cambio, CAST(0 AS BIT) AS trasladada,
               CAST(NULL AS VARCHAR(30)) AS cero_anterior, CAST(NULL AS VARCHAR(16)) AS sonda_reemplazada;
        RETURN;
    END
    IF @ant_equipo IS NOT NULL AND @confirmar_traslado = 0
    BEGIN
        DECLARE @msg NVARCHAR(400) = N'TRASLADO_REQUIERE_CONFIRMACION: la sonda ' + @rom + N' esta asignada a ' + @ant_codigo + N'. Confirme el traslado a ' + @equipo_codigo + N'.';
        THROW 50409, @msg, 1;
    END
    SELECT @otra_rom = CONVERT(VARCHAR(16), CONVERT(VARBINARY(8), s.huella_64), 2)
    FROM v2.AsignacionesEquipo a WITH (UPDLOCK, HOLDLOCK)
    JOIN v2.Sondas s ON s.sonda_id = a.sonda_id
    WHERE a.equipo_num = @equipo_num AND a.sonda_id IS NOT NULL AND a.funcion_motor_id = @funcion_id AND a.hasta IS NULL;

    -- @desde no solapa vigencias: ni anterior al inicio de la que se cierra ni dentro de una ya cerrada
    IF EXISTS (SELECT 1 FROM v2.AsignacionesEquipo WHERE sonda_id IS NOT NULL AND (sonda_id = @sonda_id OR (equipo_num = @equipo_num AND funcion_motor_id = @funcion_id))
               AND ((hasta IS NULL AND desde >= @ahora) OR hasta > @ahora))
        THROW 50400, N'@desde se solapa con una vigencia de la sonda o de la funcion del CERO.', 1;
    UPDATE v2.AsignacionesEquipo SET hasta = @ahora
    WHERE hasta IS NULL AND sonda_id IS NOT NULL AND (sonda_id = @sonda_id OR (equipo_num = @equipo_num AND funcion_motor_id = @funcion_id));
    DECLARE @n INT = (SELECT ISNULL(MAX(asignacion_num), 0) + 1 FROM v2.AsignacionesEquipo WITH (UPDLOCK, HOLDLOCK));
    INSERT INTO v2.AsignacionesEquipo (asignacion_num, equipo_num, sonda_id, funcion_motor_id, desde, motivo, quien)
    VALUES (@n, @equipo_num, @sonda_id, @funcion_id, @ahora, @motivo, @actor_id);

    DECLARE @antes   NVARCHAR(MAX) = (SELECT @ant_codigo AS cero_de_la_sonda, @otra_rom AS sonda_del_cero_destino FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @rom AS rom, @equipo_codigo AS cero, @ahora AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'SONDA_ASIGNAR', 'Sondas', @rom, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @rom AS rom, @equipo_codigo AS cero, @ahora AS desde, CAST(1 AS BIT) AS cambio,
           CAST(CASE WHEN @ant_equipo IS NULL THEN 0 ELSE 1 END AS BIT) AS trasladada, @ant_codigo AS cero_anterior, @otra_rom AS sonda_reemplazada;
END
GO
