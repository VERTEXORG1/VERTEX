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
-- R__sp_vx_nodo_registrar_editar_v2.sql  (F07, esquema v2; version de R__sp_vx_nodo_registrar_editar.sql)
-- ESCRITA, SIN APLICAR. EDITA los datos del ESP32 de una caja (por su MAC). Solo ADMINISTRADOR (50403). @motivo obligatorio. MAC invalida 50400; intervalo 1..1440 (50400). Nada cambia: cambio = 0, sin auditoria. Audita NODO_EDITAR (entidad Cajas, entidad_id = codigo de la caja).
-- CAMBIOS DE FIRMA (dudas de diseno): ya NO REGISTRA (un ESP32 solo existe dentro de una caja: nueva caja = sp_vx_caja_guardar_v2; cambiar ESP32 = sp_vx_nodo_asignar_caja_v2; MAC desconocida = 50404). Se QUITAN @nombre, @dispositivo_codigo (el codigo es 'NODO-'+mac), @tipo y @lugar_id (no existen en v2.Cajas). @fecha_instalacion DATE (-> instalada_en) y @intervalo_envio_min se conservan.
--   Salida: mac, nombre, fecha_instalacion, intervalo_envio_min, dispositivo, creado (siempre 0), cambio, tipo ('CAJA'), lugar_id (NULL) + caja, caja_num.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_nodo_registrar_editar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_nodo_registrar_editar_v2
    @actor_id            UNIQUEIDENTIFIER,
    @mac                 VARCHAR(17),
    @fecha_instalacion   DATE         = NULL,
    @intervalo_envio_min INT          = NULL,
    @motivo              NVARCHAR(300),
    @ip_origen           VARCHAR(45)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @mac    = UPPER(REPLACE(REPLACE(LTRIM(RTRIM(@mac)), ':', ''), '-', ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'NODO_REGISTRAR_EDITAR', 'Cajas', @mac, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @mac IS NULL OR LEN(@mac) <> 12 OR @mac LIKE '%[^0-9A-F]%'
        THROW 50400, N'La huella del nodo (MAC) debe tener 12 caracteres hexadecimales (0-9, A-F).', 1;
    IF @intervalo_envio_min IS NOT NULL AND @intervalo_envio_min NOT BETWEEN 1 AND 1440
        THROW 50400, N'El intervalo de envio debe estar entre 1 y 1440 minutos.', 1;
    BEGIN TRANSACTION;
    DECLARE @caja_num SMALLINT, @cod VARCHAR(8), @i_ant SMALLINT, @f_ant DATETIME2(0);
    SELECT @caja_num = caja_num, @cod = codigo, @i_ant = intervalo_envio_min, @f_ant = instalada_en FROM v2.Cajas WITH (UPDLOCK, HOLDLOCK) WHERE mac = @mac;
    IF @caja_num IS NULL THROW 50404, N'No hay ninguna caja con ese ESP32: para registrarlo cree la caja (sp_vx_caja_guardar_v2) o reasigne el ESP32 de una caja (sp_vx_nodo_asignar_caja_v2).', 1;
    DECLARE @i_n SMALLINT = ISNULL(CAST(@intervalo_envio_min AS SMALLINT), @i_ant);
    DECLARE @f_n DATETIME2(0) = CASE WHEN @fecha_instalacion IS NOT NULL AND @fecha_instalacion <> CAST(@f_ant AS DATE)
                                     THEN CAST(@fecha_instalacion AS DATETIME2(0)) ELSE @f_ant END;
    DECLARE @cambio BIT = CASE WHEN @i_n <> @i_ant OR ISNULL(@f_n, '19000101') <> ISNULL(@f_ant, '19000101') THEN 1 ELSE 0 END;
    IF @cambio = 1
    BEGIN
        UPDATE v2.Cajas SET intervalo_envio_min = @i_n, instalada_en = @f_n WHERE caja_num = @caja_num;
        DECLARE @antes NVARCHAR(MAX) = (SELECT @mac AS mac, @i_ant AS intervalo_envio_min, @f_ant AS instalada_en FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @despues NVARCHAR(MAX) = (SELECT @mac AS mac, @i_n AS intervalo_envio_min, @f_n AS instalada_en FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'NODO_EDITAR', 'Cajas', @cod, @antes, @despues, @motivo, @ip_origen;
    END
    COMMIT TRANSACTION;
    SELECT c.mac, CAST(CONCAT(N'NODO ', c.codigo) AS NVARCHAR(100)) AS nombre, CAST(c.instalada_en AS DATE) AS fecha_instalacion, c.intervalo_envio_min,
           CAST(CONCAT('NODO-', c.mac) AS VARCHAR(50)) AS dispositivo, CAST(0 AS BIT) AS creado, @cambio AS cambio, CAST('CAJA' AS VARCHAR(14)) AS tipo,
           CAST(NULL AS INT) AS lugar_id, c.codigo AS caja, c.caja_num
    FROM v2.Cajas c WHERE c.caja_num = @caja_num;
END
GO
SET NOEXEC OFF;
GO
