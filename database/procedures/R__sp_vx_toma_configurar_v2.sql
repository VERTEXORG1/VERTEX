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
-- R__sp_vx_toma_configurar_v2.sql  (F07, esquema v2; version de R__sp_vx_toma_configurar.sql)
-- ESCRITA, SIN APLICAR. En v2 NO hay tabla de tomas: una toma ES un inversor (posicion_en_caja = numero de toma; V050/parte 1). Solo ADMINISTRADOR (50403). @motivo obligatorio. @accion AGREGAR | QUITAR (50400). Caja o toma inexistente 50404.
--   - AGREGAR (@numero obligatorio): reactiva (activo = 1, tiene_toma = 1) el inversor de esa posicion si estaba quitado; si ya estaba activo y llega @guardamotor distinto, lo cambia (audita TOMA_GUARDAMOTOR); si no, cambio = 0. Sin inversor en esa posicion: 50404 (una toma vacia ya no existe: se crea con sp_vx_inversor_registrar_v2).
--   - QUITAR (@numero obligatorio): activo = 0 y tiene_toma = 0 del inversor; si tiene un CERO vigente (MovimientosEquipo.hasta NULL) falla 50409 'TOMA_CON_CERO' (equivale a TOMA_CON_INVERSOR). Ya quitada: cambio = 0.
-- CAMBIOS DE FIRMA: @numero ya no es opcional en AGREGAR (no hay «primera toma libre»). @guardamotor -> Inversores.guardamotor (NVARCHAR(100)). Audita TOMA_AGREGAR / TOMA_QUITAR / TOMA_GUARDAMOTOR, entidad Inversores, entidad_id caja/T<n>. Salida: caja, numero, activa, cambio (+ inversor_num).
-- REVERSA: DROP PROCEDURE dbo.sp_vx_toma_configurar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_toma_configurar_v2
    @actor_id    UNIQUEIDENTIFIER,
    @caja_codigo VARCHAR(8),
    @accion      VARCHAR(10),
    @numero      TINYINT = NULL,
    @motivo      NVARCHAR(300),
    @ip_origen   VARCHAR(45) = NULL,
    @guardamotor NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @caja_codigo = UPPER(LTRIM(RTRIM(@caja_codigo)));
    SET @accion      = UPPER(LTRIM(RTRIM(@accion)));
    SET @motivo      = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    DECLARE @accion_aud VARCHAR(80) = CASE @accion WHEN 'AGREGAR' THEN 'TOMA_AGREGAR' WHEN 'QUITAR' THEN 'TOMA_QUITAR' ELSE 'TOMA_CONFIGURAR' END;
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', @accion_aud, 'Inversores', @caja_codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @accion NOT IN ('AGREGAR', 'QUITAR') THROW 50400, N'La accion debe ser AGREGAR o QUITAR.', 1;
    IF @numero IS NULL OR @numero < 1 THROW 50400, N'Indique el numero de la toma (1 o mas).', 1;
    BEGIN TRANSACTION;
    DECLARE @n INT = (SELECT COUNT(*) FROM v2.Cajas WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @caja_codigo);
    IF @n = 0 THROW 50404, N'La caja no existe.', 1;
    IF @n > 1 THROW 50409, N'El codigo de caja esta repetido en varios sistemas.', 1;
    DECLARE @caja_num SMALLINT = (SELECT caja_num FROM v2.Cajas WHERE codigo = @caja_codigo);
    DECLARE @inv SMALLINT, @activo BIT, @gm NVARCHAR(200);
    SELECT @inv = inversor_num, @activo = activo, @gm = guardamotor FROM v2.Inversores WITH (UPDLOCK, HOLDLOCK) WHERE caja_num = @caja_num AND posicion_en_caja = @numero;
    IF @inv IS NULL THROW 50404, N'La toma no existe: en v2 una toma es un inversor; registrelo con sp_vx_inversor_registrar_v2.', 1;
    DECLARE @entidad_id NVARCHAR(100) = @caja_codigo + N'/T' + CAST(@numero AS NVARCHAR(3)), @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    IF @accion = 'AGREGAR'
    BEGIN
        IF @activo = 1
        BEGIN
            IF @guardamotor IS NOT NULL AND ISNULL(@gm, N'') <> @guardamotor
            BEGIN
                SET @antes = (SELECT @caja_codigo AS caja, @numero AS numero, @gm AS guardamotor FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
                UPDATE v2.Inversores SET guardamotor = @guardamotor WHERE inversor_num = @inv;
                SET @despues = (SELECT @caja_codigo AS caja, @numero AS numero, @guardamotor AS guardamotor FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
                EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'TOMA_GUARDAMOTOR', 'Inversores', @entidad_id, @antes, @despues, @motivo, @ip_origen;
                COMMIT TRANSACTION;
                SELECT @caja_codigo AS caja, @numero AS numero, CAST(1 AS BIT) AS activa, CAST(1 AS BIT) AS cambio, @inv AS inversor_num;
                RETURN;
            END
            COMMIT TRANSACTION;
            SELECT @caja_codigo AS caja, @numero AS numero, CAST(1 AS BIT) AS activa, CAST(0 AS BIT) AS cambio, @inv AS inversor_num;
            RETURN;
        END
        UPDATE v2.Inversores SET activo = 1, tiene_toma = 1, guardamotor = ISNULL(@guardamotor, guardamotor) WHERE inversor_num = @inv;
        SET @antes = (SELECT @caja_codigo AS caja, @numero AS numero, CAST(0 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        SET @despues = (SELECT @caja_codigo AS caja, @numero AS numero, CAST(1 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END
    ELSE
    BEGIN
        IF @activo = 0
        BEGIN
            COMMIT TRANSACTION;
            SELECT @caja_codigo AS caja, @numero AS numero, CAST(0 AS BIT) AS activa, CAST(0 AS BIT) AS cambio, @inv AS inversor_num;
            RETURN;
        END
        IF EXISTS (SELECT 1 FROM v2.MovimientosEquipo WHERE inversor_num = @inv AND hasta IS NULL)
        BEGIN
            DECLARE @msg NVARCHAR(400) = N'TOMA_CON_CERO: la toma ' + CAST(@numero AS NVARCHAR(3)) + N' de ' + @caja_codigo + N' mueve un CERO. Retire la asignacion antes de quitarla.';
            THROW 50409, @msg, 1;
        END
        UPDATE v2.Inversores SET activo = 0, tiene_toma = 0 WHERE inversor_num = @inv;
        SET @antes = (SELECT @caja_codigo AS caja, @numero AS numero, CAST(1 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        SET @despues = (SELECT @caja_codigo AS caja, @numero AS numero, CAST(0 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    END
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, @accion_aud, 'Inversores', @entidad_id, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT @caja_codigo AS caja, @numero AS numero, CAST(CASE WHEN @accion = 'AGREGAR' THEN 1 ELSE 0 END AS BIT) AS activa, CAST(1 AS BIT) AS cambio, @inv AS inversor_num;
END
GO
SET NOEXEC OFF;
GO
