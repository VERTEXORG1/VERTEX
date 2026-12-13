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
-- R__sp_vx_nodo_asignar_caja_v2.sql  (F07, esquema v2; version de R__sp_vx_nodo_asignar_caja.sql)
-- ESCRITA, SIN APLICAR. Pone un ESP32 (@mac) como el ESP32 de una caja ACTIVA. Solo ADMINISTRADOR (50403). @motivo obligatorio (50400). Caja inexistente 50404 (codigo repetido 50409); caja apagada 50400 'CAJA_APAGADA'; MAC invalida 50400.
-- En v2 el ESP32 es parte de la caja (Cajas.mac NOT NULL UNIQUE): asignar = REEMPLAZAR el ESP32 de la caja. Mismo @mac que el actual: cambio = 0.
--   - Caja con otro ESP32 y @confirmar_traslado = 0: 50409 'REEMPLAZO_REQUIERE_CONFIRMACION'.
--   - @mac ya en OTRA caja y @confirmar_traslado = 0: 50409 'TRASLADO_REQUIERE_CONFIRMACION'; confirmado, las dos cajas INTERCAMBIAN sus ESP32 (mac, firmware, clave_hash, instalada_en), porque ninguna caja puede quedar sin mac (la otra caja tampoco necesita estar activa).
--   - El ESP32 que entra queda sin clave (clave_hash = NULL: hay que aprovisionarlo) y con firmware = @firmware (NULL: lo informa el ESP32); instalada_en = @desde (NULL = ahora UTC; no futuro, 50400).
-- REGLA (la usa sp_vx_caja_detalle_obtener_v2): actualiza Cajas (mac, firmware, instalada_en) y audita accion 'CAJA_NODO_ASIGNAR', entidad 'Cajas', entidad_id = codigo de la caja, valor_anterior y valor_nuevo JSON {mac, firmware, instalada_en} (en el intercambio, una fila por caja).
-- CAMBIO DE FIRMA: NUEVO al final @firmware VARCHAR(40). Salida: mac, caja, desde, cambio, trasladado, caja_anterior (la otra caja si hubo intercambio), nodo_reemplazado (MAC que tenia la caja) + caja_num.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_nodo_asignar_caja_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_nodo_asignar_caja_v2
    @actor_id           UNIQUEIDENTIFIER,
    @mac                VARCHAR(17),
    @caja_codigo        VARCHAR(8),
    @motivo             NVARCHAR(300),
    @confirmar_traslado BIT          = 0,
    @ip_origen          VARCHAR(45)  = NULL,
    @desde              DATETIME2(3) = NULL,
    @firmware           VARCHAR(40)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @mac         = UPPER(REPLACE(REPLACE(LTRIM(RTRIM(@mac)), ':', ''), '-', ''));
    SET @caja_codigo = UPPER(LTRIM(RTRIM(@caja_codigo)));
    SET @motivo      = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'NODO_ASIGNAR_CAJA', 'Cajas', @caja_codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @mac IS NULL OR LEN(@mac) <> 12 OR @mac LIKE '%[^0-9A-F]%' THROW 50400, N'La MAC del ESP32 debe tener 12 caracteres hexadecimales.', 1;
    IF @desde > SYSUTCDATETIME() THROW 50400, N'@desde no puede ser futuro.', 1;
    BEGIN TRANSACTION;
    DECLARE @n INT = (SELECT COUNT(*) FROM v2.Cajas WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @caja_codigo);
    IF @n = 0 THROW 50404, N'La caja no existe.', 1;
    IF @n > 1 THROW 50409, N'El codigo de caja esta repetido en varios sistemas.', 1;
    DECLARE @caja_num SMALLINT, @activa BIT, @mac_ant CHAR(12), @fw_ant VARCHAR(40), @inst_ant DATETIME2(0), @clave_ant VARBINARY(MAX);
    SELECT @caja_num = caja_num, @activa = activa, @mac_ant = mac, @fw_ant = firmware, @inst_ant = instalada_en, @clave_ant = clave_hash
    FROM v2.Cajas WHERE codigo = @caja_codigo;
    IF @mac_ant = @mac
    BEGIN
        COMMIT TRANSACTION;
        SELECT @mac AS mac, @caja_codigo AS caja, @inst_ant AS desde, CAST(0 AS BIT) AS cambio, CAST(0 AS BIT) AS trasladado,
               CAST(NULL AS VARCHAR(8)) AS caja_anterior, CAST(NULL AS CHAR(12)) AS nodo_reemplazado, @caja_num AS caja_num;
        RETURN;
    END
    IF @activa = 0
    BEGIN
        DECLARE @m1 NVARCHAR(300) = N'CAJA_APAGADA: la caja ' + @caja_codigo + N' esta apagada. Enciendala antes de asignarle un ESP32.';
        THROW 50400, @m1, 1;
    END
    DECLARE @otra SMALLINT, @otra_cod VARCHAR(8), @fw_o VARCHAR(40), @inst_o DATETIME2(0), @clave_o VARBINARY(MAX);
    SELECT @otra = caja_num, @otra_cod = codigo, @fw_o = firmware, @inst_o = instalada_en, @clave_o = clave_hash FROM v2.Cajas WITH (UPDLOCK, HOLDLOCK) WHERE mac = @mac;
    IF @otra IS NOT NULL AND @confirmar_traslado = 0
    BEGIN
        DECLARE @m2 NVARCHAR(400) = N'TRASLADO_REQUIERE_CONFIRMACION: el ESP32 ' + @mac + N' esta en la caja ' + @otra_cod + N'. Confirme el intercambio con ' + @caja_codigo + N'.';
        THROW 50409, @m2, 1;
    END
    IF @otra IS NULL AND @confirmar_traslado = 0
    BEGIN
        DECLARE @m3 NVARCHAR(400) = N'REEMPLAZO_REQUIERE_CONFIRMACION: la caja ' + @caja_codigo + N' ya tiene el ESP32 ' + @mac_ant + N'. Confirme el reemplazo por ' + @mac + N'.';
        THROW 50409, @m3, 1;
    END
    DECLARE @ahora DATETIME2(0) = CAST(ISNULL(@desde, SYSUTCDATETIME()) AS DATETIME2(0));
    DECLARE @a1 NVARCHAR(MAX) = (SELECT @mac_ant AS mac, @fw_ant AS firmware, @inst_ant AS instalada_en FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @d1 NVARCHAR(MAX), @a2 NVARCHAR(MAX), @d2 NVARCHAR(MAX);
    IF @otra IS NULL
    BEGIN
        UPDATE v2.Cajas SET mac = @mac, firmware = @firmware, clave_hash = NULL, instalada_en = @ahora WHERE caja_num = @caja_num;
        SET @d1 = (SELECT @mac AS mac, @firmware AS firmware, @ahora AS instalada_en FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END
    ELSE
    BEGIN
        -- intercambio: la otra caja pasa por una MAC provisional (UNIQUE) y recibe el ESP32 que esta caja tenia
        DECLARE @prov CHAR(12) = 'F' + RIGHT(CONCAT('00000000000', CAST(@otra AS VARCHAR(11))), 11);
        UPDATE v2.Cajas SET mac = @prov WHERE caja_num = @otra;
        UPDATE v2.Cajas SET mac = @mac, firmware = @fw_o, clave_hash = @clave_o, instalada_en = @ahora WHERE caja_num = @caja_num;
        UPDATE v2.Cajas SET mac = @mac_ant, firmware = @fw_ant, clave_hash = @clave_ant, instalada_en = @ahora WHERE caja_num = @otra;
        SET @d1 = (SELECT @mac AS mac, @fw_o AS firmware, @ahora AS instalada_en FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        SET @a2 = (SELECT @mac AS mac, @fw_o AS firmware, @inst_o AS instalada_en FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        SET @d2 = (SELECT @mac_ant AS mac, @fw_ant AS firmware, @ahora AS instalada_en FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'CAJA_NODO_ASIGNAR', 'Cajas', @otra_cod, @a2, @d2, @motivo, @ip_origen;
    END
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'CAJA_NODO_ASIGNAR', 'Cajas', @caja_codigo, @a1, @d1, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT @mac AS mac, @caja_codigo AS caja, @ahora AS desde, CAST(1 AS BIT) AS cambio, CAST(CASE WHEN @otra IS NULL THEN 0 ELSE 1 END AS BIT) AS trasladado,
           @otra_cod AS caja_anterior, @mac_ant AS nodo_reemplazado, @caja_num AS caja_num;
END
GO
SET NOEXEC OFF;
GO
