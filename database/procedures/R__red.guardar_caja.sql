SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__red.guardar_caja.sql  (F07, esquema v2; version de R__sp_vx_caja_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de una caja. Solo ADMINISTRADOR (50403). Clave (@planta_codigo, @sistema_codigo, @posicion). El codigo de la caja (L<n>-C<pp>) lo calcula este procedimiento (red.Cajas.codigo es columna normal).
--   @tramo_codigo liga la caja a un tramo del mismo sistema ('' la desliga); @activa 1 enciende, 0 apaga. NULL conserva el valor actual. @motivo obligatorio (50400). Sin cambios: cambio = 0 y no audita. Audita CAJA_GUARDAR (entidad Cajas).
-- CAMBIOS DE FIRMA: @linea_codigo -> @sistema_codigo; se QUITAN @puntos (en v2 un punto ES un inversor: se crea con red.registrar_inversor, ya no hay puntos vacios) y @ubicacion (fundida en observaciones, V050);
--   @guardamotor_riel pasa a Cajas.riel (NVARCHAR(40), igual nombre de parametro). NUEVOS (todos opcionales, al final): @mac CHAR(12), @firmware VARCHAR(40), @intervalo_envio_min SMALLINT. Una caja NUEVA exige @mac (50400; 50409 si ya la usa otra caja):
--   red.Cajas.mac es NOT NULL porque el ESP32 es parte de la caja. En una caja existente @mac solo puede repetir la actual: para cambiar de ESP32 usar red.asignar_nodo_caja (audita CAJA_NODO_ASIGNAR). Intervalo por omision: parametro INTERVALO_ENVIO_MIN
--   (sistema.Parametros, GLOBAL) y, si no existe, 5 minutos. Se quita el bloqueo CAJA_CON_NODO al apagar (toda caja trae ESP32). instalada_en = ahora al crear. activada_en / actualizada_en ya no existen.
--   Salida: caja, linea (= Sistemas.numero), posicion, activa, puntos_activos (= inversores activos de la caja), tramo, creado, cambio (+ caja_num).
-- Requiere R__planta.planta_por_codigo.sql, R__planta.linea_por_codigo.sql, R__sistema.valor_parametro.sql y R__seguridad.verificar_actor.sql. REVERSA: DROP PROCEDURE red.guardar_caja;
-- ============================================================
CREATE OR ALTER PROCEDURE red.guardar_caja
    @actor_id            UNIQUEIDENTIFIER,
    @sistema_codigo      VARCHAR(30),
    @posicion            TINYINT,
    @planta_codigo       VARCHAR(20)   = NULL,
    @observaciones       NVARCHAR(500) = NULL,
    @guardamotor_riel    NVARCHAR(40)  = NULL,
    @tramo_codigo        VARCHAR(20)   = NULL,
    @activa              BIT           = NULL,
    @mac                 CHAR(12)      = NULL,
    @firmware            VARCHAR(40)   = NULL,
    @intervalo_envio_min SMALLINT      = NULL,
    @motivo              NVARCHAR(300),
    @ip_origen           VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @mac    = UPPER(NULLIF(LTRIM(RTRIM(@mac)), ''));
    DECLARE @clave NVARCHAR(100) = CONCAT(@sistema_codigo, N'/P', @posicion);
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC seguridad.verificar_actor @actor_id, 'ADMINISTRADOR', 'CAJA_GUARDAR', 'Cajas', @clave, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @posicion IS NULL OR @posicion NOT BETWEEN 1 AND 99 THROW 50400, N'La posicion de la caja debe estar entre 1 y 99 (el codigo L<n>-C<pp> usa dos cifras).', 1;
    DECLARE @planta_num TINYINT = planta.planta_por_codigo(@planta_codigo);
    IF @planta_num IS NULL THROW 50404, N'La planta no existe o no se pudo resolver.', 1;
    DECLARE @sistema_id SMALLINT = planta.linea_por_codigo(@planta_num, @sistema_codigo);
    IF @sistema_id IS NULL THROW 50404, N'El sistema no existe.', 1;
    DECLARE @numero_sistema TINYINT = (SELECT numero FROM planta.Sistemas WHERE sistema_id = @sistema_id);
    DECLARE @tramo_id SMALLINT = NULL, @desligar_tramo BIT = 0;
    IF @tramo_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@tramo_codigo)) = '' SET @desligar_tramo = 1;
        ELSE
        BEGIN
            SELECT @tramo_id = tramo_id FROM planta.Tramos WHERE sistema_id = @sistema_id AND codigo = UPPER(LTRIM(RTRIM(@tramo_codigo)));
            IF @tramo_id IS NULL THROW 50404, N'El tramo no existe en ese sistema.', 1;
        END
    END
    IF @intervalo_envio_min IS NOT NULL AND @intervalo_envio_min NOT BETWEEN 1 AND 1440
        THROW 50400, N'El intervalo de envio va de 1 a 1440 minutos.', 1;

    BEGIN TRANSACTION;
    DECLARE @caja_num SMALLINT, @mac_actual CHAR(12), @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @caja_num = caja_num, @mac_actual = mac FROM red.Cajas WITH (UPDLOCK, HOLDLOCK) WHERE sistema_id = @sistema_id AND posicion = @posicion;
    IF @caja_num IS NULL
    BEGIN
        IF @mac IS NULL THROW 50400, N'Una caja nueva necesita la MAC de su ESP32.', 1;
        IF LEN(@mac) <> 12 OR @mac LIKE '%[^0-9A-F]%' THROW 50400, N'La MAC debe tener 12 caracteres hexadecimales.', 1;
        IF EXISTS (SELECT 1 FROM red.Cajas WHERE mac = @mac) THROW 50409, N'Esa MAC ya esta asignada a otra caja.', 1;
        DECLARE @intervalo SMALLINT = ISNULL(@intervalo_envio_min, ISNULL(TRY_CAST(sistema.valor_parametro('INTERVALO_ENVIO_MIN', 'GLOBAL', NULL, NULL) AS SMALLINT), 5));
        IF @intervalo NOT BETWEEN 1 AND 1440 THROW 50400, N'El intervalo de envio va de 1 a 1440 minutos.', 1;
        SET @creado = 1;
        INSERT INTO red.Cajas (sistema_id, posicion, codigo, mac, firmware, intervalo_envio_min, instalada_en)
        VALUES (@sistema_id, @posicion, CONCAT('L', @numero_sistema, '-C', RIGHT(CONCAT('0', @posicion), 2)), @mac, @firmware, @intervalo,
                CAST(SYSUTCDATETIME() AS DATETIME2(0)));
        SET @caja_num = CAST(SCOPE_IDENTITY() AS SMALLINT);
    END
    ELSE
    BEGIN
        IF @mac IS NOT NULL AND @mac <> @mac_actual
            THROW 50400, N'Para cambiar el ESP32 de una caja use la asignacion de nodo (red.asignar_nodo_caja).', 1;
        SET @antes = (SELECT activa, observaciones, riel, tramo_id, firmware, intervalo_envio_min,
                             (SELECT COUNT(*) FROM red.Inversores i WHERE i.caja_num = c.caja_num AND i.activo = 1) AS puntos
                      FROM red.Cajas c WHERE caja_num = @caja_num FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END

    UPDATE red.Cajas
    SET observaciones = ISNULL(@observaciones, observaciones), riel = ISNULL(@guardamotor_riel, riel),
        tramo_id = CASE WHEN @desligar_tramo = 1 THEN NULL ELSE ISNULL(@tramo_id, tramo_id) END,
        firmware = ISNULL(@firmware, firmware), intervalo_envio_min = ISNULL(@intervalo_envio_min, intervalo_envio_min),
        activa = ISNULL(@activa, activa)
    WHERE caja_num = @caja_num;

    SET @despues = (SELECT activa, observaciones, riel, tramo_id, firmware, intervalo_envio_min,
                           (SELECT COUNT(*) FROM red.Inversores i WHERE i.caja_num = c.caja_num AND i.activo = 1) AS puntos
                    FROM red.Cajas c WHERE caja_num = @caja_num FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
    BEGIN
        DECLARE @cod VARCHAR(8) = (SELECT codigo FROM red.Cajas WHERE caja_num = @caja_num);
        EXEC seguridad.auditar @actor_id, @username, @contexto, 'CAJA_GUARDAR', 'Cajas', @cod, @antes, @despues, @motivo, @ip_origen;
    END
    COMMIT TRANSACTION;

    SELECT c.codigo AS caja, s.numero AS linea, c.posicion, c.activa,
           (SELECT COUNT(*) FROM red.Inversores i WHERE i.caja_num = c.caja_num AND i.activo = 1) AS puntos_activos,
           tr.codigo AS tramo, @creado AS creado, @cambio AS cambio, c.caja_num
    FROM red.Cajas c
    JOIN planta.Sistemas s ON s.sistema_id = c.sistema_id
    LEFT JOIN planta.Tramos tr ON tr.tramo_id = c.tramo_id
    WHERE c.caja_num = @caja_num;
END
GO

GO
