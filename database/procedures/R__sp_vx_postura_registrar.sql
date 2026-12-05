SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_postura_registrar.sql  (F07 · S2 · V024, hardware N)
-- Registra un evento de postura de un CERO (ACOSTADO o INCLINADO) segun la baliza con acelerometro. Regla de negocio
-- (V022): acostado + sin conexion = mantenimiento. Solo administrador (50403).
--   - Abrir/registrar: @postura ACOSTADO o INCLINADO, @angulo_max_gr (0-255) y @inicio (obligatorio). @fin NULL deja el
--     evento abierto; en ese caso cierra antes (fin = @inicio) el evento abierto anterior del CERO. Con @fin lo registra cerrado
--     (@fin posterior a @inicio, 50400).
--   - Cerrar: @postura NULL y @fin dado cierra el evento abierto del CERO (50404 si no hay).
--   - @motivo opcional (queda en Auditoria). Audita POSTURA_REGISTRAR.
-- Devuelve: postura_id, cero, postura, inicio, fin, angulo_max_gr, cambio (1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_postura_registrar
    @actor_id      UNIQUEIDENTIFIER,
    @equipo_codigo VARCHAR(30),
    @postura       VARCHAR(9)   = NULL,
    @angulo_max_gr TINYINT      = NULL,
    @inicio        DATETIME2(0) = NULL,
    @fin           DATETIME2(0) = NULL,
    @motivo        NVARCHAR(300) = NULL,
    @ip_origen     VARCHAR(45)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @equipo_codigo = UPPER(NULLIF(LTRIM(RTRIM(@equipo_codigo)), ''));
    SET @postura = UPPER(NULLIF(LTRIM(RTRIM(@postura)), ''));
    SET @motivo = ISNULL(NULLIF(LTRIM(RTRIM(@motivo)), N''), N'Evento de postura');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'POSTURA_REGISTRAR', 'EventosPostura', @equipo_codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    DECLARE @equipo_id UNIQUEIDENTIFIER = (SELECT equipo_id FROM dbo.Equipos WHERE codigo = @equipo_codigo);
    IF @equipo_id IS NULL THROW 50404, N'El CERO no existe.', 1;
    IF @postura IS NOT NULL AND @postura NOT IN ('ACOSTADO', 'INCLINADO') THROW 50400, N'La postura debe ser ACOSTADO o INCLINADO.', 1;

    BEGIN TRANSACTION;

    DECLARE @id BIGINT, @ini DATETIME2(0), @post VARCHAR(9), @ang TINYINT;

    IF @postura IS NULL
    BEGIN
        IF @fin IS NULL THROW 50400, N'Para cerrar un evento indique @fin; para abrir uno indique @postura.', 1;
        SELECT @id = postura_id, @ini = inicio, @post = postura, @ang = angulo_max_gr
        FROM dbo.EventosPostura WITH (UPDLOCK, HOLDLOCK) WHERE equipo_id = @equipo_id AND fin IS NULL;
        IF @id IS NULL THROW 50404, N'El CERO no tiene un evento de postura abierto.', 1;
        IF @fin <= @ini THROW 50400, N'El fin debe ser posterior al inicio.', 1;
        UPDATE dbo.EventosPostura SET fin = @fin WHERE postura_id = @id;
    END
    ELSE
    BEGIN
        IF @inicio IS NULL OR @angulo_max_gr IS NULL THROW 50400, N'El inicio y el angulo maximo son obligatorios.', 1;
        IF @fin IS NOT NULL AND @fin <= @inicio THROW 50400, N'El fin debe ser posterior al inicio.', 1;
        IF EXISTS (SELECT 1 FROM dbo.EventosPostura WITH (UPDLOCK, HOLDLOCK) WHERE equipo_id = @equipo_id AND fin IS NULL AND inicio >= @inicio)
            THROW 50400, N'Hay un evento abierto que empieza despues del inicio indicado.', 1;
        UPDATE dbo.EventosPostura SET fin = @inicio WHERE equipo_id = @equipo_id AND fin IS NULL;
        INSERT INTO dbo.EventosPostura (equipo_id, inicio, fin, postura, angulo_max_gr) VALUES (@equipo_id, @inicio, @fin, @postura, @angulo_max_gr);
        SELECT @id = SCOPE_IDENTITY(), @ini = @inicio, @post = @postura, @ang = @angulo_max_gr;
    END

    DECLARE @despues NVARCHAR(MAX) = (SELECT @equipo_codigo AS cero, @post AS postura, @ini AS inicio,
                                             (SELECT fin FROM dbo.EventosPostura WHERE postura_id = @id) AS fin, @ang AS angulo_max_gr
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'POSTURA_REGISTRAR', 'EventosPostura', @equipo_codigo, NULL, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT postura_id, @equipo_codigo AS cero, postura, inicio, fin, angulo_max_gr, CAST(1 AS BIT) AS cambio FROM dbo.EventosPostura WHERE postura_id = @id;
END
GO
