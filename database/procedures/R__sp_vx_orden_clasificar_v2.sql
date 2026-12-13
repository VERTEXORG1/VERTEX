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
-- R__sp_vx_orden_clasificar_v2.sql  (F07, esquema v2; version de R__sp_vx_orden_clasificar.sql)
-- ESCRITA, SIN APLICAR. El director de mantenimiento fija la especialidad (ELECTRICA o MECANICA) de una orden de una carga en BORRADOR. Solo ADMINISTRADOR o ING_MANTENIMIENTO (50403).
-- Misma logica y errores (50400/50403/50404/50409). CAMBIO DE FIRMA: @orden_id UNIQUEIDENTIFIER -> @orden_num INT (v2.Intervenciones.intervencion_num).
-- Audita ORDEN_CLASIFICAR. Devuelve: intervencion_num, numero_sap, especialidad, carga_id, sin_clasificar (de la carga).
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_orden_clasificar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_orden_clasificar_v2
    @actor_id      UNIQUEIDENTIFIER,
    @orden_num     INT,
    @especialidad  VARCHAR(12),
    @ip_origen     VARCHAR(45) = NULL,
    @instante      DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_texto NVARCHAR(100) = CAST(@orden_num AS NVARCHAR(100)), @username NVARCHAR(200), @contexto VARCHAR(20);
    DECLARE @acc VARCHAR(80) = 'ORDEN_CLASIFICAR';
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR,ING_MANTENIMIENTO', @acc, 'Intervenciones', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    -- ELECTRICO / ELECTRICA -> ELECTRICA; MECANICO / MECANICA -> MECANICA (sin tildes ni mayusculas)
    DECLARE @esp VARCHAR(9) = CASE WHEN UPPER(LTRIM(RTRIM(@especialidad))) COLLATE Latin1_General_100_CI_AI IN ('ELECTRICA', 'ELECTRICO') THEN 'ELECTRICA'
                                   WHEN UPPER(LTRIM(RTRIM(@especialidad))) COLLATE Latin1_General_100_CI_AI IN ('MECANICA', 'MECANICO') THEN 'MECANICA' END;
    IF @esp IS NULL
        THROW 50400, N'La especialidad es ELECTRICA o MECANICA.', 1;

    BEGIN TRANSACTION;

    DECLARE @carga_id INT, @antes_esp VARCHAR(9), @numero VARCHAR(20), @estado_carga VARCHAR(10);
    SELECT @carga_id = i.carga_id, @antes_esp = i.especialidad, @numero = i.numero_sap
    FROM v2.Intervenciones i WITH (UPDLOCK, HOLDLOCK) WHERE i.intervencion_num = @orden_num;
    IF @@ROWCOUNT = 0
        THROW 50404, N'La orden no existe.', 1;
    IF @carga_id IS NULL
        THROW 50409, N'La orden no viene de una carga de SAP: no se clasifica aqui.', 1;
    SELECT @estado_carga = estado FROM v2.CargasOrdenesMant WITH (UPDLOCK, HOLDLOCK) WHERE carga_id = @carga_id;
    IF @estado_carga <> 'BORRADOR'
        THROW 50409, N'La carga ya esta confirmada: la especialidad no se cambia.', 1;

    UPDATE v2.Intervenciones
    SET especialidad = @esp, tipo_mantenimiento = CASE WHEN @esp = 'ELECTRICA' THEN 'ELECTRICO' ELSE 'MECANICO' END
    WHERE intervencion_num = @orden_num;

    DECLARE @sin INT = (SELECT COUNT(*) FROM v2.Intervenciones WHERE carga_id = @carga_id AND especialidad IS NULL);
    UPDATE v2.CargasOrdenesMant SET sin_clasificar = @sin WHERE carga_id = @carga_id;

    DECLARE @anterior NVARCHAR(MAX) = (SELECT @numero AS numero_sap, @antes_esp AS especialidad FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @numero AS numero_sap, @esp AS especialidad, @carga_id AS carga_id, @sin AS sin_clasificar FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = CONCAT(N'Orden SAP ', @numero, N' clasificada como ', @esp, N'; faltan ', @sin, N' por clasificar.');
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, @acc, 'Intervenciones', @id_texto, @anterior, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @orden_num AS intervencion_num, @numero AS numero_sap, @esp AS especialidad, @carga_id AS carga_id, @sin AS sin_clasificar;
END
GO
