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
-- R__sp_vx_modelo_inversor_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_modelo_inversor_guardar.sql)
-- ESCRITA, SIN APLICAR. Alta o edicion de un modelo de inversor. Solo ADMINISTRADOR (50403). Clave (@marca, @modelo). Al crear: @protocolo obligatorio (MODBUS_RTU, MODBUS_TCP u OTRO). NULL conserva el valor actual. @motivo obligatorio. Nada cambia: cambio = 0. Audita MODELO_INVERSOR_GUARDAR (entidad ModelosInversor).
-- CAMBIOS: solo dbo.ModelosInversor -> v2.ModelosInversor (tabla igual; notas pasa a NVARCHAR(600): @notas NVARCHAR(600)). Firma y salida iguales.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_modelo_inversor_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_modelo_inversor_guardar_v2
    @actor_id         UNIQUEIDENTIFIER,
    @marca            NVARCHAR(60),
    @modelo           NVARCHAR(60),
    @protocolo        VARCHAR(12)   = NULL,
    @funciones_modbus VARCHAR(20)   = NULL,
    @baudios          INT           = NULL,
    @paridad          CHAR(1)       = NULL,
    @notas            NVARCHAR(600) = NULL,
    @activo           BIT           = NULL,
    @motivo           NVARCHAR(300),
    @ip_origen        VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @marca  = NULLIF(LTRIM(RTRIM(@marca)), N'');
    SET @modelo = NULLIF(LTRIM(RTRIM(@modelo)), N'');
    SET @protocolo = UPPER(NULLIF(LTRIM(RTRIM(@protocolo)), ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @clave NVARCHAR(130) = CONCAT(@marca, N' ', @modelo);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'MODELO_INVERSOR_GUARDAR', 'ModelosInversor', @clave, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @marca IS NULL OR @modelo IS NULL THROW 50400, N'La marca y el modelo son obligatorios.', 1;
    IF @protocolo IS NOT NULL AND @protocolo NOT IN ('MODBUS_RTU', 'MODBUS_TCP', 'OTRO')
        THROW 50400, N'El protocolo debe ser MODBUS_RTU, MODBUS_TCP u OTRO.', 1;
    BEGIN TRANSACTION;
    DECLARE @id SMALLINT, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    SELECT @id = modelo_inversor_id FROM v2.ModelosInversor WITH (UPDLOCK, HOLDLOCK) WHERE marca = @marca AND modelo = @modelo;
    IF @id IS NULL
    BEGIN
        IF @protocolo IS NULL THROW 50400, N'El protocolo es obligatorio al crear un modelo.', 1;
        SET @creado = 1;
        DECLARE @nuevo TABLE (id SMALLINT);
        INSERT INTO v2.ModelosInversor (marca, modelo, protocolo) OUTPUT inserted.modelo_inversor_id INTO @nuevo VALUES (@marca, @modelo, @protocolo);
        SELECT @id = id FROM @nuevo;
    END
    ELSE
        SET @antes = (SELECT marca, modelo, protocolo, funciones_modbus, baudios, paridad, notas, activo FROM v2.ModelosInversor WHERE modelo_inversor_id = @id
                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    UPDATE v2.ModelosInversor
    SET protocolo = ISNULL(@protocolo, protocolo), funciones_modbus = ISNULL(@funciones_modbus, funciones_modbus),
        baudios = ISNULL(@baudios, baudios), paridad = ISNULL(@paridad, paridad), notas = ISNULL(@notas, notas), activo = ISNULL(@activo, activo)
    WHERE modelo_inversor_id = @id;
    SET @despues = (SELECT marca, modelo, protocolo, funciones_modbus, baudios, paridad, notas, activo FROM v2.ModelosInversor WHERE modelo_inversor_id = @id
                    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'MODELO_INVERSOR_GUARDAR', 'ModelosInversor', @clave, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT modelo_inversor_id, marca, modelo, protocolo, funciones_modbus, baudios, paridad, activo, @creado AS creado, @cambio AS cambio
    FROM v2.ModelosInversor WHERE modelo_inversor_id = @id;
END
GO
SET NOEXEC OFF;
GO
