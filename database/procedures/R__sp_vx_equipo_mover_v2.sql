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
-- R__sp_vx_equipo_mover_v2.sql  (F07, esquema v2; version de R__sp_vx_equipo_mover.sql)
-- ESCRITA, SIN APLICAR. «Mover equipo...»: pone un CERO en una ubicacion (senal manual / baliza / sonda) y/o en un inversor (toma). Cierra el movimiento vigente (hasta = @desde) y abre otro en v2.MovimientosEquipo,
-- en la misma transaccion que la auditoria EQUIPO_MOVER. Solo ADMINISTRADOR (50403).
-- CAMBIOS DE FIRMA: @lugar_id INT -> @ubicacion_id SMALLINT (v2.Ubicaciones; ahora opcional si se da @inversor_num); @inversor_serie + @toma_numero -> @inversor_num SMALLINT (la toma vieja es el inversor);
--   NUEVO @motor_id SMALLINT (motor conectado a ese inversor; NULL = el unico motor montado del equipo, y si hay mas de uno, NULL). @activo_id: codigo del equipo o su equipo_num.
--   @tipo_activo: solo EQUIPO (NODO y CAJA son uno solo y fijos; COMPONENTE se asigna con sp_vx_componente_guardar_v2: 50400). Delegar en sp_vx_inversor_asignar_toma desaparece: con @inversor_num se escribe
--   directo un movimiento fuente TOMA (confianza 100, rol vigente del equipo); un equipo de 1 inversor esperado cierra su inversor anterior, uno de 2 (CERO_DOBLE) conserva el otro.
-- Fuente de la ubicacion: MANUAL (defecto), BALIZA o SONDA (confianza 0-100 obligatoria si no es MANUAL). Misma ubicacion y fuente vigentes: sin escribir.
-- Devuelve: tipo_activo, equipo_num, activo_id (codigo), ubicacion_id, ubicacion, inversor_num, fuente, desde, cambio. movimiento_num = MAX + 1.
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_equipo_mover_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_equipo_mover_v2
    @actor_id       UNIQUEIDENTIFIER,
    @tipo_activo    VARCHAR(10),
    @activo_id      VARCHAR(40),
    @ubicacion_id   SMALLINT      = NULL,
    @nota           NVARCHAR(300) = NULL,
    @fuente         VARCHAR(7)    = 'MANUAL',
    @confianza_pct  TINYINT       = NULL,
    @desde          DATETIME2(0)  = NULL,
    @inversor_num   SMALLINT      = NULL,
    @motor_id       SMALLINT      = NULL,
    @ip_origen      VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @tipo_activo = UPPER(NULLIF(LTRIM(RTRIM(@tipo_activo)), ''));
    SET @activo_id = NULLIF(LTRIM(RTRIM(@activo_id)), '');
    SET @fuente = UPPER(ISNULL(NULLIF(LTRIM(RTRIM(@fuente)), ''), 'MANUAL'));
    SET @nota = NULLIF(LTRIM(RTRIM(@nota)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'EQUIPO_MOVER', 'MovimientosEquipo', @activo_id, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @tipo_activo IS NULL OR @tipo_activo <> 'EQUIPO' THROW 50400, N'Solo se mueven equipos (EQUIPO): la caja y el nodo son fijos y los componentes se asignan con sp_vx_componente_guardar_v2.', 1;
    IF @activo_id IS NULL THROW 50400, N'El activo es obligatorio.', 1;
    IF @fuente NOT IN ('MANUAL', 'BALIZA', 'SONDA') THROW 50400, N'La fuente debe ser MANUAL, BALIZA o SONDA.', 1;
    IF @confianza_pct IS NULL AND @fuente <> 'MANUAL' THROW 50400, N'La confianza (0-100) es obligatoria cuando la fuente es BALIZA o SONDA.', 1;
    IF @confianza_pct > 100 THROW 50400, N'La confianza debe estar entre 0 y 100.', 1;
    IF @ubicacion_id IS NULL AND @inversor_num IS NULL THROW 50400, N'Indique la ubicacion de destino (@ubicacion_id) o el inversor (@inversor_num).', 1;
    SET @confianza_pct = ISNULL(@confianza_pct, 100);

    DECLARE @equipo_num SMALLINT, @etiqueta VARCHAR(30), @inv_esp TINYINT;
    SELECT @equipo_num = e.equipo_num, @etiqueta = e.codigo, @inv_esp = t.inversores_esperados
    FROM v2.Equipos e JOIN v2.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
    WHERE e.codigo = UPPER(@activo_id) OR e.equipo_num = TRY_CAST(@activo_id AS SMALLINT);
    IF @equipo_num IS NULL THROW 50404, N'El activo no existe.', 1;

    DECLARE @ub_codigo VARCHAR(20), @ub_activa BIT;
    IF @ubicacion_id IS NOT NULL
    BEGIN
        SELECT @ub_codigo = codigo, @ub_activa = activa FROM v2.Ubicaciones WHERE ubicacion_id = @ubicacion_id;
        IF @ub_codigo IS NULL THROW 50404, N'La ubicacion de destino no existe.', 1;
        IF @ub_activa = 0 THROW 50400, N'La ubicacion de destino esta inactiva.', 1;
    END
    IF @inversor_num IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Inversores WHERE inversor_num = @inversor_num) THROW 50404, N'El inversor no existe.', 1;
    IF @motor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Motores WHERE motor_id = @motor_id) THROW 50404, N'El motor no existe.', 1;

    BEGIN TRANSACTION;
    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, CAST(SYSUTCDATETIME() AS DATETIME2(0)));
    DECLARE @cambio_inv BIT = 0, @cambio_ub BIT = 0, @n INT, @despues NVARCHAR(MAX);

    IF @inversor_num IS NOT NULL
    BEGIN
        IF @motor_id IS NULL AND (SELECT COUNT(*) FROM v2.AsignacionesEquipo WHERE equipo_num = @equipo_num AND motor_id IS NOT NULL AND hasta IS NULL) = 1
            SELECT @motor_id = motor_id FROM v2.AsignacionesEquipo WHERE equipo_num = @equipo_num AND motor_id IS NOT NULL AND hasta IS NULL;
        DECLARE @mv INT, @mv_eq SMALLINT, @mv_desde DATETIME2, @mv_motor SMALLINT;
        SELECT @mv = movimiento_num, @mv_eq = equipo_num, @mv_desde = desde, @mv_motor = motor_id
        FROM v2.MovimientosEquipo WITH (UPDLOCK, HOLDLOCK) WHERE inversor_num = @inversor_num AND hasta IS NULL;
        IF NOT (@mv IS NOT NULL AND @mv_eq = @equipo_num AND ISNULL(@mv_motor, 0) = ISNULL(@motor_id, 0))
        BEGIN
            IF @mv IS NOT NULL AND @ahora <= @mv_desde THROW 50400, N'La fecha del nuevo movimiento debe ser posterior al inicio del vigente en ese inversor.', 1;
            IF @mv IS NOT NULL UPDATE v2.MovimientosEquipo SET hasta = @ahora WHERE movimiento_num = @mv;
            IF ISNULL(@inv_esp, 1) <= 1
                UPDATE v2.MovimientosEquipo SET hasta = @ahora
                WHERE equipo_num = @equipo_num AND hasta IS NULL AND inversor_num IS NOT NULL AND inversor_num <> @inversor_num AND desde < @ahora;
            SET @n = (SELECT ISNULL(MAX(movimiento_num), 0) + 1 FROM v2.MovimientosEquipo WITH (UPDLOCK, HOLDLOCK));
            INSERT INTO v2.MovimientosEquipo (movimiento_num, equipo_num, inversor_num, ubicacion_id, rol, desde, hasta, fuente, confianza, quien, nota, motor_id)
            VALUES (@n, @equipo_num, @inversor_num, NULL,
                    (SELECT TOP (1) rol FROM v2.AsignacionesEquipo WHERE equipo_num = @equipo_num AND sistema_id IS NOT NULL AND hasta IS NULL),
                    @ahora, NULL, 'TOMA', 100, @actor_id, @nota, @motor_id);
            SET @cambio_inv = 1;
        END
    END

    IF @ubicacion_id IS NOT NULL
    BEGIN
        DECLARE @ub INT, @ub_ant SMALLINT, @fuente_ant VARCHAR(10), @desde_ant DATETIME2;
        SELECT @ub = movimiento_num, @ub_ant = ubicacion_id, @fuente_ant = fuente, @desde_ant = desde
        FROM v2.MovimientosEquipo WITH (UPDLOCK, HOLDLOCK) WHERE equipo_num = @equipo_num AND hasta IS NULL AND ubicacion_id IS NOT NULL;
        IF NOT (@ub IS NOT NULL AND @ub_ant = @ubicacion_id AND @fuente_ant = @fuente)
        BEGIN
            IF @ub IS NOT NULL AND @ahora <= @desde_ant THROW 50400, N'La fecha de la nueva ubicacion debe ser posterior al inicio de la ubicacion vigente.', 1;
            IF @ub IS NOT NULL UPDATE v2.MovimientosEquipo SET hasta = @ahora WHERE movimiento_num = @ub;
            SET @n = (SELECT ISNULL(MAX(movimiento_num), 0) + 1 FROM v2.MovimientosEquipo WITH (UPDLOCK, HOLDLOCK));
            INSERT INTO v2.MovimientosEquipo (movimiento_num, equipo_num, inversor_num, ubicacion_id, rol, desde, hasta, fuente, confianza, quien, nota, motor_id)
            VALUES (@n, @equipo_num, NULL, @ubicacion_id, NULL, @ahora, NULL, @fuente, @confianza_pct, @actor_id, @nota, NULL);
            SET @cambio_ub = 1;
        END
    END

    IF @cambio_inv = 1 OR @cambio_ub = 1
    BEGIN
        SET @despues = (SELECT @etiqueta AS activo, @ub_codigo AS ubicacion, @inversor_num AS inversor_num, @fuente AS fuente, @confianza_pct AS confianza_pct, @ahora AS desde
                        FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @mot NVARCHAR(300) = ISNULL(@nota, N'Mover equipo');
        DECLARE @eid NVARCHAR(100) = CAST(@equipo_num AS NVARCHAR(100));
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'EQUIPO_MOVER', 'MovimientosEquipo', @eid, NULL, @despues, @mot, @ip_origen;
    END
    COMMIT TRANSACTION;

    SELECT @tipo_activo AS tipo_activo, @equipo_num AS equipo_num, @etiqueta AS activo_id, @ubicacion_id AS ubicacion_id, @ub_codigo AS ubicacion, @inversor_num AS inversor_num,
           CAST(CASE WHEN @ubicacion_id IS NOT NULL THEN @fuente ELSE 'TOMA' END AS VARCHAR(7)) AS fuente, @ahora AS desde,
           CAST(CASE WHEN @cambio_inv = 1 OR @cambio_ub = 1 THEN 1 ELSE 0 END AS BIT) AS cambio;
END
GO
