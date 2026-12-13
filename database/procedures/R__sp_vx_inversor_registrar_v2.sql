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
-- R__sp_vx_inversor_registrar_v2.sql  (F07, esquema v2; version de R__sp_vx_inversor_registrar.sql)
-- ESCRITA, SIN APLICAR. Registra un inversor (modelo + serie) o, si la serie existe, edita sus datos. Solo ADMINISTRADOR (50403). @motivo, @serie y @modelo obligatorios (50400); serie en mayusculas. Sin cambios: cambio = 0 y no audita. Audita INVERSOR_REGISTRAR o INVERSOR_EDITAR (entidad Inversores).
-- El modelo se resuelve por @perfil_codigo (en v2 el perfil ES el modelo: se compara con ModelosInversor.modelo; 50404; @marca desambigua, 50400 si varios) o por @modelo/@marca (50400 MODELO_DESCONOCIDO). Al editar, si @modelo/@marca difieren del actual se resuelve igual.
-- CAMBIOS DE FIRMA: @corriente_motor_programada_ca -> mismo nombre, columna corriente_programada_ca; @potencia_kw -> Inversores.kw. Se QUITA @motor_codigo (v2.Inversores no tiene motor: el motor lo fija sp_vx_inversor_asignar_toma_v2 en MovimientosEquipo.motor_id). NUEVOS al final: @caja_codigo y @posicion_en_caja (obligatorios al CREAR, 50400: en v2 un inversor es una toma y vive en una caja; UNIQUE caja+posicion, 50409), @direccion_modbus pasa a obligatorio al crear. En edicion no se cambia de caja/posicion (usar sp_vx_inversor_asignar_toma_v2).
--   Salida: serie, modelo, perfil (= modelo), creado, cambio, marca, motor (codigo del motor del movimiento vigente; NULL si no hay) + inversor_num, caja, posicion_en_caja.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_inversor_registrar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_inversor_registrar_v2
    @actor_id      UNIQUEIDENTIFIER,
    @modelo        NVARCHAR(100),
    @serie         VARCHAR(50),
    @perfil_codigo VARCHAR(120) = NULL,
    @motivo        NVARCHAR(300),
    @ip_origen     VARCHAR(45) = NULL,
    @marca         NVARCHAR(60) = NULL,
    @corriente_nominal_ca          SMALLINT = NULL,
    @corriente_motor_programada_ca SMALLINT = NULL,
    @direccion_modbus              TINYINT = NULL,
    @potencia_kw                   DECIMAL(6, 2) = NULL,
    @firmware                      VARCHAR(20) = NULL,
    @caja_codigo                   VARCHAR(8) = NULL,
    @posicion_en_caja              TINYINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @serie  = UPPER(NULLIF(LTRIM(RTRIM(@serie)), ''));
    SET @modelo = NULLIF(LTRIM(RTRIM(@modelo)), N'');
    SET @marca  = NULLIF(LTRIM(RTRIM(@marca)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @caja_codigo = UPPER(NULLIF(LTRIM(RTRIM(@caja_codigo)), ''));
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'INVERSOR_REGISTRAR', 'Inversores', @serie, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @serie IS NULL OR @modelo IS NULL THROW 50400, N'El modelo y la serie del inversor son obligatorios.', 1;
    IF @direccion_modbus IS NOT NULL AND @direccion_modbus NOT BETWEEN 1 AND 247 THROW 50400, N'La direccion Modbus debe estar entre 1 y 247.', 1;
    DECLARE @modelo_id SMALLINT = NULL, @n INT;
    IF @perfil_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@perfil_codigo)) = '' THROW 50400, N'El inversor necesita un modelo: el perfil no se puede quitar.', 1;
        SET @n = (SELECT COUNT(*) FROM v2.ModelosInversor m WHERE m.modelo = LTRIM(RTRIM(@perfil_codigo)) AND (@marca IS NULL OR m.marca = @marca));
        IF @n = 0 THROW 50404, N'El perfil de registros (modelo de inversor) no existe.', 1;
        IF @n > 1 THROW 50400, N'El perfil corresponde a varios modelos de inversor: indique @marca.', 1;
        SELECT @modelo_id = m.modelo_inversor_id FROM v2.ModelosInversor m WHERE m.modelo = LTRIM(RTRIM(@perfil_codigo)) AND (@marca IS NULL OR m.marca = @marca);
    END
    DECLARE @caja_num SMALLINT = NULL;
    IF @caja_codigo IS NOT NULL
    BEGIN
        SET @n = (SELECT COUNT(*) FROM v2.Cajas WHERE codigo = @caja_codigo);
        IF @n = 0 THROW 50404, N'La caja no existe.', 1;
        IF @n > 1 THROW 50409, N'El codigo de caja esta repetido en varios sistemas.', 1;
        SELECT @caja_num = caja_num FROM v2.Cajas WHERE codigo = @caja_codigo;
    END
    BEGIN TRANSACTION;
    DECLARE @inversor_num SMALLINT, @mod_ant SMALLINT;
    SELECT @inversor_num = inversor_num, @mod_ant = modelo_inversor_id FROM v2.Inversores WITH (UPDLOCK, HOLDLOCK) WHERE serie = @serie;
    DECLARE @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    IF @inversor_num IS NULL
    BEGIN
        SET @creado = 1;
        IF @caja_num IS NULL OR @posicion_en_caja IS NULL OR @posicion_en_caja < 1 OR @direccion_modbus IS NULL
            THROW 50400, N'Para crear el inversor indique @caja_codigo, @posicion_en_caja (1 o mas) y @direccion_modbus.', 1;
        IF EXISTS (SELECT 1 FROM v2.Inversores WHERE caja_num = @caja_num AND posicion_en_caja = @posicion_en_caja)
            THROW 50409, N'Esa posicion de la caja ya tiene un inversor.', 1;
        IF EXISTS (SELECT 1 FROM v2.Inversores WHERE caja_num = @caja_num AND direccion_modbus = @direccion_modbus)
            THROW 50409, N'Esa direccion Modbus ya la usa otro inversor de la caja.', 1;
        IF @modelo_id IS NULL
        BEGIN
            SET @n = (SELECT COUNT(*) FROM v2.ModelosInversor WHERE modelo = @modelo AND (@marca IS NULL OR marca = @marca));
            IF @n = 0 THROW 50400, N'MODELO_DESCONOCIDO: el modelo de inversor no existe; registrelo con sp_vx_modelo_inversor_guardar_v2 o indique @perfil_codigo.', 1;
            IF @n > 1 THROW 50400, N'Varios modelos de inversor coinciden con ese nombre: indique @marca.', 1;
            SELECT @modelo_id = modelo_inversor_id FROM v2.ModelosInversor WHERE modelo = @modelo AND (@marca IS NULL OR marca = @marca);
        END
        INSERT INTO v2.Inversores (caja_num, posicion_en_caja, direccion_modbus, modelo_inversor_id, serie, kw, corriente_nominal_ca, corriente_programada_ca, firmware)
        VALUES (@caja_num, @posicion_en_caja, @direccion_modbus, @modelo_id, @serie, @potencia_kw, @corriente_nominal_ca, @corriente_motor_programada_ca, @firmware);
        SET @inversor_num = CAST(SCOPE_IDENTITY() AS SMALLINT);
        SET @despues = (SELECT @serie AS serie, @modelo_id AS modelo_inversor_id, @caja_codigo AS caja, @posicion_en_caja AS posicion_en_caja FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'INVERSOR_REGISTRAR', 'Inversores', @serie, NULL, @despues, @motivo, @ip_origen;
    END
    ELSE
    BEGIN
        SET @antes = (SELECT serie, modelo_inversor_id, corriente_nominal_ca, corriente_programada_ca, direccion_modbus, kw, firmware
                      FROM v2.Inversores WHERE inversor_num = @inversor_num FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        IF @modelo_id IS NULL
        BEGIN
            DECLARE @cur_modelo NVARCHAR(400), @cur_marca NVARCHAR(120);
            SELECT @cur_modelo = modelo, @cur_marca = marca FROM v2.ModelosInversor WHERE modelo_inversor_id = @mod_ant;
            IF @cur_modelo IS NULL OR @modelo <> @cur_modelo OR (@marca IS NOT NULL AND @marca <> @cur_marca)
            BEGIN
                SET @n = (SELECT COUNT(*) FROM v2.ModelosInversor WHERE modelo = @modelo AND (@marca IS NULL OR marca = @marca));
                IF @n = 0 THROW 50400, N'MODELO_DESCONOCIDO: el modelo de inversor no existe; registrelo con sp_vx_modelo_inversor_guardar_v2 o indique @perfil_codigo.', 1;
                IF @n > 1 THROW 50400, N'Varios modelos de inversor coinciden con ese nombre: indique @marca.', 1;
                SELECT @modelo_id = modelo_inversor_id FROM v2.ModelosInversor WHERE modelo = @modelo AND (@marca IS NULL OR marca = @marca);
            END
        END
        IF @direccion_modbus IS NOT NULL AND EXISTS (SELECT 1 FROM v2.Inversores i JOIN v2.Inversores m ON m.inversor_num = @inversor_num
                                                     WHERE i.caja_num = m.caja_num AND i.direccion_modbus = @direccion_modbus AND i.inversor_num <> @inversor_num)
            THROW 50409, N'Esa direccion Modbus ya la usa otro inversor de la caja.', 1;
        UPDATE v2.Inversores
        SET modelo_inversor_id = ISNULL(@modelo_id, modelo_inversor_id), corriente_nominal_ca = ISNULL(@corriente_nominal_ca, corriente_nominal_ca),
            corriente_programada_ca = ISNULL(@corriente_motor_programada_ca, corriente_programada_ca),
            direccion_modbus = ISNULL(@direccion_modbus, direccion_modbus), kw = ISNULL(@potencia_kw, kw), firmware = ISNULL(@firmware, firmware)
        WHERE inversor_num = @inversor_num;
        SET @despues = (SELECT serie, modelo_inversor_id, corriente_nominal_ca, corriente_programada_ca, direccion_modbus, kw, firmware
                        FROM v2.Inversores WHERE inversor_num = @inversor_num FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        IF @antes <> @despues
            EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'INVERSOR_EDITAR', 'Inversores', @serie, @antes, @despues, @motivo, @ip_origen;
    END
    COMMIT TRANSACTION;
    SELECT i.serie, mi.modelo, mi.modelo AS perfil, @creado AS creado,
           CAST(CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END AS BIT) AS cambio, mi.marca,
           (SELECT TOP (1) mo.codigo FROM v2.MovimientosEquipo mv JOIN v2.Motores mo ON mo.motor_id = mv.motor_id
            WHERE mv.inversor_num = i.inversor_num AND mv.hasta IS NULL ORDER BY mv.desde DESC) AS motor,
           i.inversor_num, c.codigo AS caja, i.posicion_en_caja
    FROM v2.Inversores i JOIN v2.ModelosInversor mi ON mi.modelo_inversor_id = i.modelo_inversor_id JOIN v2.Cajas c ON c.caja_num = i.caja_num
    WHERE i.inversor_num = @inversor_num;
END
GO
SET NOEXEC OFF;
GO
