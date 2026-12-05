SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_medidor_lectura_registrar.sql  (F07 / S2 etapa 3, V028)
-- Registra el consumo de un medidor en un periodo (cobertura = kWh de inversores / kWh del contador). Solo ADMINISTRADOR (50403).
--   @medidor_id (50404 si no existe o esta inactivo -> 50400), @periodo_desde < @periodo_hasta (50400), @kwh >= 0,
--   @fuente 'CONTADOR' | 'FACTURA' | 'MINADO', @motivo obligatorio (10 a 300).
-- La clave es (medidor, periodo_desde): registrar otra vez el mismo inicio REEMPLAZA la lectura (p. ej. una factura que sustituye a
-- una lectura MINADO); el antes y el despues quedan en la auditoria. Un periodo que se traslape con otro periodo del mismo
-- medidor da 50409. registrado_por = el actor.
-- Audita MEDIDOR_LECTURA_REGISTRAR. Devuelve 1 fila: medidor_id, periodo_desde, periodo_hasta, kwh, fuente, reemplazada (0/1).
-- Re-ejecutable. Requiere V028.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_medidor_lectura_registrar
    @actor_id      UNIQUEIDENTIFIER,
    @medidor_id    INT,
    @periodo_desde DATE,
    @periodo_hasta DATE,
    @kwh           DECIMAL(12, 1),
    @fuente        VARCHAR(10),
    @motivo        NVARCHAR(300),
    @ip_origen     VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CONCAT(@medidor_id, N' ', CONVERT(CHAR(10), @periodo_desde, 126));
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'MEDIDOR_LECTURA_REGISTRAR', 'LecturasMedidorEnergia', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF @periodo_desde IS NULL OR @periodo_hasta IS NULL OR @periodo_hasta <= @periodo_desde
        THROW 50400, N'El periodo no es valido: el fin debe ser posterior al inicio.', 1;
    IF @kwh IS NULL OR @kwh < 0 THROW 50400, N'Los kWh deben ser 0 o mas.', 1;
    IF @fuente IS NULL OR @fuente NOT IN ('CONTADOR', 'FACTURA', 'MINADO') THROW 50400, N'La fuente debe ser CONTADOR, FACTURA o MINADO.', 1;
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    DECLARE @activo BIT = (SELECT activo FROM dbo.MedidoresEnergia WHERE medidor_id = @medidor_id);
    IF @activo IS NULL THROW 50404, N'El medidor no existe.', 1;
    IF @activo = 0 THROW 50400, N'El medidor esta inactivo.', 1;

    BEGIN TRANSACTION;
    IF EXISTS (SELECT 1 FROM dbo.LecturasMedidorEnergia WITH (UPDLOCK, HOLDLOCK)
               WHERE medidor_id = @medidor_id AND periodo_desde <> @periodo_desde AND periodo_desde < @periodo_hasta AND periodo_hasta > @periodo_desde)
        THROW 50409, N'El periodo se traslapa con otra lectura del mismo medidor.', 1;
    DECLARE @antes NVARCHAR(MAX) = (SELECT l.periodo_hasta, l.kwh, l.fuente FROM dbo.LecturasMedidorEnergia l
                                    WHERE l.medidor_id = @medidor_id AND l.periodo_desde = @periodo_desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @reemp BIT = CASE WHEN @antes IS NULL THEN 0 ELSE 1 END;
    IF @reemp = 0
        INSERT INTO dbo.LecturasMedidorEnergia (medidor_id, periodo_desde, periodo_hasta, kwh, fuente, registrado_por)
        VALUES (@medidor_id, @periodo_desde, @periodo_hasta, @kwh, @fuente, @actor_id);
    ELSE
        UPDATE dbo.LecturasMedidorEnergia SET periodo_hasta = @periodo_hasta, kwh = @kwh, fuente = @fuente, registrado_por = @actor_id
        WHERE medidor_id = @medidor_id AND periodo_desde = @periodo_desde;
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @periodo_hasta AS periodo_hasta, @kwh AS kwh, @fuente AS fuente FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'MEDIDOR_LECTURA_REGISTRAR', 'LecturasMedidorEnergia', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @medidor_id AS medidor_id, @periodo_desde AS periodo_desde, @periodo_hasta AS periodo_hasta, @kwh AS kwh, @fuente AS fuente, @reemp AS reemplazada;
END
GO
