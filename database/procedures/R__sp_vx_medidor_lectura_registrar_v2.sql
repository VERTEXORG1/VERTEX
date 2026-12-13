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
-- R__sp_vx_medidor_lectura_registrar_v2.sql  (F07, esquema v2; version de R__sp_vx_medidor_lectura_registrar.sql)
-- ESCRITA, SIN APLICAR. Registra el consumo de un medidor en un periodo (v2.LecturasMedidorEnergia). Solo ADMINISTRADOR (50403). @periodo_desde < @periodo_hasta, @kwh >= 0, @fuente CONTADOR | FACTURA | MINADO, @motivo 10 a 300 caracteres.
-- Repetir (medidor, periodo_desde) REEMPLAZA la lectura (antes/despues en Auditoria); traslape con otro periodo del medidor = 50409. Audita MEDIDOR_LECTURA_REGISTRAR.
-- CAMBIOS DE FIRMA (duda de diseno: en v2 el medidor ya no es tabla, es la clave medidor_codigo de la lectura): @medidor_id INT -> @medidor_codigo VARCHAR(20); NUEVOS @alcance (LINEA | AREA | PLANTA, obligatorio) y @sistema_id SMALLINT (obligatorio con LINEA, prohibido en los otros, como el CHECK de la tabla). Se quitan «medidor no existe / inactivo».
--   Salida: medidor_codigo, periodo_desde, periodo_hasta, kwh, fuente, reemplazada. REVERSA: DROP PROCEDURE dbo.sp_vx_medidor_lectura_registrar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_medidor_lectura_registrar_v2
    @actor_id        UNIQUEIDENTIFIER,
    @medidor_codigo  VARCHAR(20),
    @alcance         VARCHAR(6),
    @periodo_desde   DATE,
    @periodo_hasta   DATE,
    @kwh             DECIMAL(12, 1),
    @fuente          VARCHAR(10),
    @motivo          NVARCHAR(300),
    @sistema_id      SMALLINT    = NULL,
    @ip_origen       VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @medidor_codigo = UPPER(NULLIF(LTRIM(RTRIM(@medidor_codigo)), ''));
    SET @alcance = UPPER(LTRIM(RTRIM(ISNULL(@alcance, ''))));
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CONCAT(@medidor_codigo, N' ', CONVERT(CHAR(10), @periodo_desde, 126));
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'MEDIDOR_LECTURA_REGISTRAR', 'LecturasMedidorEnergia', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF @medidor_codigo IS NULL THROW 50400, N'Indique el codigo del medidor.', 1;
    IF @alcance NOT IN ('LINEA', 'AREA', 'PLANTA') THROW 50400, N'El alcance debe ser LINEA, AREA o PLANTA.', 1;
    IF @alcance = 'LINEA' AND (@sistema_id IS NULL OR NOT EXISTS (SELECT 1 FROM v2.Sistemas WHERE sistema_id = @sistema_id))
        THROW 50400, N'Una lectura de linea necesita un sistema que exista.', 1;
    IF @alcance <> 'LINEA' AND @sistema_id IS NOT NULL THROW 50400, N'Solo el alcance LINEA lleva sistema.', 1;
    IF @periodo_desde IS NULL OR @periodo_hasta IS NULL OR @periodo_hasta <= @periodo_desde
        THROW 50400, N'El periodo no es valido: el fin debe ser posterior al inicio.', 1;
    IF @kwh IS NULL OR @kwh < 0 THROW 50400, N'Los kWh deben ser 0 o mas.', 1;
    IF @fuente IS NULL OR @fuente NOT IN ('CONTADOR', 'FACTURA', 'MINADO') THROW 50400, N'La fuente debe ser CONTADOR, FACTURA o MINADO.', 1;
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    BEGIN TRANSACTION;
    IF EXISTS (SELECT 1 FROM v2.LecturasMedidorEnergia WITH (UPDLOCK, HOLDLOCK)
               WHERE medidor_codigo = @medidor_codigo AND desde <> @periodo_desde AND desde < @periodo_hasta AND hasta > @periodo_desde)
        THROW 50409, N'El periodo se traslapa con otra lectura del mismo medidor.', 1;
    DECLARE @antes NVARCHAR(MAX) = (SELECT l.hasta AS periodo_hasta, l.kwh, l.fuente FROM v2.LecturasMedidorEnergia l
                                    WHERE l.medidor_codigo = @medidor_codigo AND l.desde = @periodo_desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @reemp BIT = CASE WHEN @antes IS NULL THEN 0 ELSE 1 END;
    IF @reemp = 0
        INSERT INTO v2.LecturasMedidorEnergia (medidor_codigo, alcance, sistema_id, desde, hasta, kwh, fuente, registrado_por)
        VALUES (@medidor_codigo, @alcance, @sistema_id, @periodo_desde, @periodo_hasta, @kwh, @fuente, @actor_id);
    ELSE
        UPDATE v2.LecturasMedidorEnergia SET alcance = @alcance, sistema_id = @sistema_id, hasta = @periodo_hasta, kwh = @kwh, fuente = @fuente, registrado_por = @actor_id
        WHERE medidor_codigo = @medidor_codigo AND desde = @periodo_desde;
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @periodo_hasta AS periodo_hasta, @kwh AS kwh, @fuente AS fuente FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'MEDIDOR_LECTURA_REGISTRAR', 'LecturasMedidorEnergia', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT @medidor_codigo AS medidor_codigo, @periodo_desde AS periodo_desde, @periodo_hasta AS periodo_hasta, @kwh AS kwh, @fuente AS fuente, @reemp AS reemplazada;
END
GO
SET NOEXEC OFF;
GO
