SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__red.asignar_inversor_punto.sql  (F07, esquema v2; version de R__sp_vx_inversor_asignar_punto.sql)
-- ESCRITA, SIN APLICAR. Pone un inversor en una posicion (punto) de una caja ACTIVA, con el equipo (CERO) y el motor que mueve. Solo ADMINISTRADOR (50403). @motivo obligatorio. Inversor/caja/equipo/motor inexistente 50404; caja apagada 50400 'CAJA_APAGADA'.
-- MODELO v2: la posicion fisica es Inversores.caja_num/posicion_en_caja (no hay tabla de puntos); el CERO y el motor que mueve son la fila vigente (hasta NULL) de MovimientosEquipo (fuente PUNTO, confianza 100, motor_id). Equipo sin @cero_codigo = sin fila vigente.
--   - Motor: @motor_codigo debe estar montado en el equipo (AsignacionesEquipo vigente con motor; 50400/50404). Sin @motor_codigo: el unico motor; si hay varios, el que no tiene inversor; si no se decide, 50400 'MOTOR_REQUERIDO'. Equipo sin motores: motor_id NULL.
--   - Mover el inversor a otra caja/posicion y @confirmar_traslado = 0: 50409 'TRASLADO_REQUIERE_CONFIRMACION'. Si la posicion destino la ocupa otro inversor, INTERCAMBIAN posiciones (un inversor no puede quedar sin posicion: Inversores.caja_num es NOT NULL); el desplazado pierde su CERO vigente (como el «retiro» del viejo) y sale como inversor_reemplazado. Direcciones Modbus repetidas en la caja: 50409.
--   - Si ese CERO + motor ya lo mueve otro inversor y @confirmar_traslado = 0: 50409 'CERO_EN_OTRO_PUNTO'; confirmado, se cierra esa fila. Mismo lugar, CERO y motor: cambio = 0. Marca el inversor conectado (tiene_punto = 1).
--   - @desde (NULL = ahora UTC): no futuro (50400) ni solapado con movimientos del inversor, del desplazado o del equipo (50400). @silencioso = 1 no devuelve resultado.
-- CAMBIOS DE FIRMA: se QUITA @numero_en_caja (en v2 el numero en la caja ES posicion_en_caja = @punto_numero). @punto_numero = posicion_en_caja. Audita INVERSOR_ASIGNAR_PUNTO (entidad Inversores).
--   Salida: serie, caja, punto, cero, desde, cambio, trasladado, inversor_reemplazado, motor (+ inversor_num).
-- REVERSA: DROP PROCEDURE red.asignar_inversor_punto;
-- ============================================================
CREATE OR ALTER PROCEDURE red.asignar_inversor_punto
    @actor_id           UNIQUEIDENTIFIER,
    @serie              VARCHAR(50),
    @caja_codigo        VARCHAR(8),
    @punto_numero        TINYINT,
    @cero_codigo        VARCHAR(30) = NULL,
    @motivo             NVARCHAR(300),
    @confirmar_traslado BIT = 0,
    @ip_origen          VARCHAR(45) = NULL,
    @motor_codigo       VARCHAR(30) = NULL,
    @silencioso         BIT = 0,
    @desde              DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @serie       = UPPER(LTRIM(RTRIM(@serie)));
    SET @caja_codigo = UPPER(LTRIM(RTRIM(@caja_codigo)));
    SET @cero_codigo = NULLIF(LTRIM(RTRIM(@cero_codigo)), '');
    SET @motor_codigo = UPPER(NULLIF(LTRIM(RTRIM(@motor_codigo)), ''));
    SET @motivo      = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'INVERSOR_ASIGNAR_PUNTO', 'Inversores', @serie, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @punto_numero IS NULL OR @punto_numero < 1 THROW 50400, N'El punto debe ser 1 o mas.', 1;
    DECLARE @inv SMALLINT, @inv_caja SMALLINT, @inv_pos TINYINT, @inv_mb TINYINT;
    SELECT @inv = inversor_num, @inv_caja = caja_num, @inv_pos = posicion_en_caja, @inv_mb = direccion_modbus FROM red.Inversores WHERE serie = @serie;
    IF @inv IS NULL THROW 50404, N'El inversor no esta registrado.', 1;
    DECLARE @n INT = (SELECT COUNT(*) FROM red.Cajas WHERE codigo = @caja_codigo);
    IF @n = 0 THROW 50404, N'La caja no existe.', 1;
    IF @n > 1 THROW 50409, N'El codigo de caja esta repetido en varios sistemas.', 1;
    DECLARE @caja_num SMALLINT, @caja_activa BIT;
    SELECT @caja_num = caja_num, @caja_activa = activa FROM red.Cajas WHERE codigo = @caja_codigo;
    IF @caja_activa = 0
    BEGIN
        DECLARE @m1 NVARCHAR(300) = N'CAJA_APAGADA: la caja ' + @caja_codigo + N' esta apagada. Enciendala antes de asignarle inversores.';
        THROW 50400, @m1, 1;
    END
    DECLARE @equipo_num SMALLINT = NULL;
    IF @cero_codigo IS NOT NULL
    BEGIN
        SELECT @equipo_num = equipo_num FROM planta.Equipos WHERE codigo = @cero_codigo;
        IF @equipo_num IS NULL THROW 50404, N'El equipo no existe.', 1;
        IF NOT EXISTS (SELECT 1 FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
                       WHERE e.equipo_num = @equipo_num AND t.inversores_esperados > 0)
            THROW 50400, N'Este tipo de equipo no lleva inversor.', 1;
    END
    IF @cero_codigo IS NULL AND @motor_codigo IS NOT NULL THROW 50400, N'Para indicar un motor hay que indicar el CERO.', 1;
    BEGIN TRANSACTION;
    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());
    IF @desde > SYSUTCDATETIME() THROW 50400, N'@desde no puede ser futuro.', 1;
    DECLARE @mv_num INT, @mv_equipo SMALLINT, @mv_motor SMALLINT, @mv_desde DATETIME2(0);
    SELECT TOP (1) @mv_num = movimiento_num, @mv_equipo = equipo_num, @mv_motor = motor_id, @mv_desde = desde
    FROM planta.MovimientosEquipo WITH (UPDLOCK, HOLDLOCK) WHERE inversor_num = @inv AND hasta IS NULL ORDER BY desde DESC;
    DECLARE @motor_id SMALLINT = NULL;
    IF @equipo_num IS NOT NULL
    BEGIN
        DECLARE @motores TABLE (motor_id SMALLINT, codigo VARCHAR(30));
        INSERT INTO @motores SELECT DISTINCT m.motor_id, m.codigo FROM planta.AsignacionesEquipo a JOIN mantenimiento.Motores m ON m.motor_id = a.motor_id
                             WHERE a.equipo_num = @equipo_num AND a.hasta IS NULL;
        IF @motor_codigo IS NOT NULL
        BEGIN
            SELECT @motor_id = motor_id FROM @motores WHERE codigo = @motor_codigo;
            IF @motor_id IS NULL
            BEGIN
                IF EXISTS (SELECT 1 FROM mantenimiento.Motores WHERE codigo = @motor_codigo) THROW 50400, N'El motor no esta montado en ese CERO.', 1;
                THROW 50404, N'El motor no existe.', 1;
            END
        END
        ELSE IF (SELECT COUNT(*) FROM @motores) = 1
            SELECT @motor_id = motor_id FROM @motores;
        ELSE IF (SELECT COUNT(*) FROM @motores) > 1
        BEGIN
            DECLARE @libres TABLE (motor_id SMALLINT);
            INSERT INTO @libres SELECT m.motor_id FROM @motores m
            WHERE NOT EXISTS (SELECT 1 FROM planta.MovimientosEquipo x WHERE x.equipo_num = @equipo_num AND x.motor_id = m.motor_id AND x.hasta IS NULL AND x.inversor_num <> @inv);
            IF (SELECT COUNT(*) FROM @libres) = 1 SELECT @motor_id = motor_id FROM @libres;
            ELSE THROW 50400, N'MOTOR_REQUERIDO: el CERO tiene varios motores; indique @motor_codigo.', 1;
        END
    END
    DECLARE @mueve BIT = CASE WHEN @inv_caja <> @caja_num OR @inv_pos <> @punto_numero THEN 1 ELSE 0 END;
    DECLARE @igual_cero BIT = CASE WHEN ISNULL(@mv_equipo, 0) = ISNULL(@equipo_num, 0) AND ISNULL(@mv_motor, 0) = ISNULL(@motor_id, 0) THEN 1 ELSE 0 END;
    DECLARE @motor_cod VARCHAR(30) = (SELECT codigo FROM mantenimiento.Motores WHERE motor_id = @motor_id);
    IF @mueve = 0 AND @igual_cero = 1
    BEGIN
        COMMIT TRANSACTION;
        IF @silencioso = 0
            SELECT @serie AS serie, @caja_codigo AS caja, @punto_numero AS punto, @cero_codigo AS cero, @mv_desde AS desde, CAST(0 AS BIT) AS cambio, CAST(0 AS BIT) AS trasladado,
                   CAST(NULL AS VARCHAR(50)) AS inversor_reemplazado, @motor_cod AS motor, @inv AS inversor_num;
        RETURN;
    END
    IF @mueve = 1 AND @confirmar_traslado = 0
    BEGIN
        DECLARE @inv_caja_cod VARCHAR(8) = (SELECT codigo FROM red.Cajas WHERE caja_num = @inv_caja);
        DECLARE @m2 NVARCHAR(400) = N'TRASLADO_REQUIERE_CONFIRMACION: el inversor ' + @serie + N' esta en el punto ' + CAST(@inv_pos AS NVARCHAR(3)) + N' de ' + @inv_caja_cod
            + N'. Confirme el traslado al punto ' + CAST(@punto_numero AS NVARCHAR(3)) + N' de ' + @caja_codigo + N'.';
        THROW 50409, @m2, 1;
    END
    DECLARE @c_inv SMALLINT = NULL, @c_serie VARCHAR(50), @c_mv INT;
    IF @equipo_num IS NOT NULL
    BEGIN
        SELECT TOP (1) @c_mv = x.movimiento_num, @c_inv = x.inversor_num, @c_serie = i.serie
        FROM planta.MovimientosEquipo x WITH (UPDLOCK, HOLDLOCK) JOIN red.Inversores i ON i.inversor_num = x.inversor_num
        WHERE x.equipo_num = @equipo_num AND x.hasta IS NULL AND ISNULL(x.motor_id, -1) = ISNULL(@motor_id, -1) AND x.inversor_num <> @inv;
        IF @c_inv IS NOT NULL AND @confirmar_traslado = 0
        BEGIN
            DECLARE @m3 NVARCHAR(400) = N'CERO_EN_OTRO_PUNTO: ' + @cero_codigo + N' ya lo mueve el inversor ' + @c_serie + N'. Confirme el cambio.';
            THROW 50409, @m3, 1;
        END
    END
    DECLARE @occ SMALLINT = NULL, @occ_serie VARCHAR(50), @occ_mb TINYINT;
    SELECT @occ = inversor_num, @occ_serie = serie, @occ_mb = direccion_modbus FROM red.Inversores WITH (UPDLOCK, HOLDLOCK)
    WHERE caja_num = @caja_num AND posicion_en_caja = @punto_numero AND inversor_num <> @inv;
    IF EXISTS (SELECT 1 FROM planta.MovimientosEquipo WHERE (inversor_num = @inv OR inversor_num = @occ OR (@equipo_num IS NOT NULL AND equipo_num = @equipo_num))
               AND ((hasta IS NULL AND desde >= @ahora) OR hasta > @ahora))
        THROW 50400, N'@desde se solapa con una vigencia del inversor, del inversor desplazado o del CERO.', 1;
    IF @mueve = 1
    BEGIN
        IF @inv_caja <> @caja_num AND EXISTS (SELECT 1 FROM red.Inversores WHERE caja_num = @caja_num AND direccion_modbus = @inv_mb AND inversor_num <> ISNULL(@occ, 0))
            THROW 50409, N'La direccion Modbus del inversor ya la usa otro inversor de la caja destino.', 1;
        IF @occ IS NOT NULL AND @inv_caja <> @caja_num AND (@occ_mb = @inv_mb OR EXISTS (SELECT 1 FROM red.Inversores WHERE caja_num = @inv_caja AND direccion_modbus = @occ_mb AND inversor_num <> @inv))
            THROW 50409, N'La direccion Modbus del inversor desplazado ya la usa otro inversor de la caja de origen.', 1;
        IF @occ IS NULL
            UPDATE red.Inversores SET caja_num = @caja_num, posicion_en_caja = @punto_numero WHERE inversor_num = @inv;
        ELSE
        BEGIN
            DECLARE @tmp INT = (SELECT ISNULL(MAX(posicion_en_caja), 0) + 1 FROM red.Inversores WHERE caja_num = @inv_caja);
            IF @tmp > 255 THROW 50400, N'La caja de origen no tiene una posicion libre para el intercambio.', 1;
            UPDATE red.Inversores SET posicion_en_caja = @tmp WHERE inversor_num = @inv;
            UPDATE red.Inversores SET caja_num = @inv_caja, posicion_en_caja = @inv_pos WHERE inversor_num = @occ;
            UPDATE red.Inversores SET caja_num = @caja_num, posicion_en_caja = @punto_numero WHERE inversor_num = @inv;
        END
    END
    IF @occ IS NOT NULL UPDATE planta.MovimientosEquipo SET hasta = @ahora WHERE inversor_num = @occ AND hasta IS NULL;
    IF @c_mv IS NOT NULL UPDATE planta.MovimientosEquipo SET hasta = @ahora WHERE movimiento_num = @c_mv;
    IF @igual_cero = 0
    BEGIN
        IF @mv_num IS NOT NULL UPDATE planta.MovimientosEquipo SET hasta = @ahora WHERE movimiento_num = @mv_num;
        IF @equipo_num IS NOT NULL
            INSERT INTO planta.MovimientosEquipo (movimiento_num, equipo_num, inversor_num, desde, fuente, confianza, quien, nota, motor_id)
            SELECT ISNULL(MAX(movimiento_num), 0) + 1, @equipo_num, @inv, @ahora, 'PUNTO', 100, @actor_id, @motivo, @motor_id
            FROM planta.MovimientosEquipo WITH (UPDLOCK, HOLDLOCK);
    END
    UPDATE red.Inversores SET conectado = 1 WHERE inversor_num = @inv;
    DECLARE @inv_caja_c VARCHAR(8) = (SELECT codigo FROM red.Cajas WHERE caja_num = @inv_caja), @mv_equipo_c VARCHAR(30) = (SELECT codigo FROM planta.Equipos WHERE equipo_num = @mv_equipo);
    DECLARE @antes NVARCHAR(MAX) = (SELECT @inv_caja_c AS caja_del_inversor, @inv_pos AS punto_del_inversor, @mv_equipo_c AS cero_del_inversor,
                                           @occ_serie AS inversor_del_punto_destino, @c_serie AS inversor_que_tenia_el_cero FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @serie AS serie, @caja_codigo AS caja, @punto_numero AS punto, @cero_codigo AS cero, @motor_cod AS motor, @ahora AS desde
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'INVERSOR_ASIGNAR_PUNTO', 'Inversores', @serie, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    IF @silencioso = 0
        SELECT @serie AS serie, @caja_codigo AS caja, @punto_numero AS punto, @cero_codigo AS cero, @ahora AS desde, CAST(1 AS BIT) AS cambio, @mueve AS trasladado,
               @occ_serie AS inversor_reemplazado, @motor_cod AS motor, @inv AS inversor_num;
END
GO
GO
