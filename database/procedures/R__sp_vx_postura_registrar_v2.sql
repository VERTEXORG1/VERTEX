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
-- R__sp_vx_postura_registrar_v2.sql  (F07, esquema v2; version de R__sp_vx_postura_registrar.sql)
-- ESCRITA, SIN APLICAR. Registra un evento de postura de un CERO (ACOSTADO o INCLINADO) segun la baliza: ahora es una fila de v2.Eventos con tipo POSTURA
-- (equipo_num, instante = inicio, fin, postura, angulo_max_gr; inversor_num NULL, como pide el CHECK). Misma logica y errores (50400/50403/50404).
--   Abrir: @postura + @angulo_max_gr + @inicio; @fin NULL deja abierto y cierra (fin = @inicio) el evento POSTURA abierto anterior del CERO.
--   Cerrar: @postura NULL y @fin dado cierra el evento abierto. Solo ADMINISTRADOR. Audita POSTURA_REGISTRAR (entidad Eventos).
-- FIRMA: igual (@equipo_codigo sigue siendo el codigo). Devuelve las mismas columnas; postura_id = v2.Eventos.evento_id (id nuevo, sigue el rango existente).
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_postura_registrar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_postura_registrar_v2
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

    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'POSTURA_REGISTRAR', 'Eventos', @equipo_codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    DECLARE @equipo_num SMALLINT = (SELECT equipo_num FROM v2.Equipos WHERE codigo = @equipo_codigo);
    IF @equipo_num IS NULL THROW 50404, N'El CERO no existe.', 1;
    IF @postura IS NOT NULL AND @postura NOT IN ('ACOSTADO', 'INCLINADO') THROW 50400, N'La postura debe ser ACOSTADO o INCLINADO.', 1;

    BEGIN TRANSACTION;

    DECLARE @id BIGINT, @ini DATETIME2(0), @post VARCHAR(9), @ang TINYINT;

    IF @postura IS NULL
    BEGIN
        IF @fin IS NULL THROW 50400, N'Para cerrar un evento indique @fin; para abrir uno indique @postura.', 1;
        SELECT @id = evento_id, @ini = instante, @post = postura, @ang = angulo_max_gr
        FROM v2.Eventos WITH (UPDLOCK, HOLDLOCK) WHERE tipo = 'POSTURA' AND equipo_num = @equipo_num AND fin IS NULL;
        IF @id IS NULL THROW 50404, N'El CERO no tiene un evento de postura abierto.', 1;
        IF @fin <= @ini THROW 50400, N'El fin debe ser posterior al inicio.', 1;
        UPDATE v2.Eventos SET fin = @fin WHERE evento_id = @id;
    END
    ELSE
    BEGIN
        IF @inicio IS NULL OR @angulo_max_gr IS NULL THROW 50400, N'El inicio y el angulo maximo son obligatorios.', 1;
        IF @fin IS NOT NULL AND @fin <= @inicio THROW 50400, N'El fin debe ser posterior al inicio.', 1;
        IF EXISTS (SELECT 1 FROM v2.Eventos WITH (UPDLOCK, HOLDLOCK) WHERE tipo = 'POSTURA' AND equipo_num = @equipo_num AND fin IS NULL AND instante >= @inicio)
            THROW 50400, N'Hay un evento abierto que empieza despues del inicio indicado.', 1;
        UPDATE v2.Eventos SET fin = @inicio WHERE tipo = 'POSTURA' AND equipo_num = @equipo_num AND fin IS NULL;
        INSERT INTO v2.Eventos (tipo, equipo_num, instante, fin, postura, angulo_max_gr) VALUES ('POSTURA', @equipo_num, @inicio, @fin, @postura, @angulo_max_gr);
        SELECT @id = SCOPE_IDENTITY(), @ini = @inicio, @post = @postura, @ang = @angulo_max_gr;
    END

    DECLARE @despues NVARCHAR(MAX) = (SELECT @equipo_codigo AS cero, @post AS postura, @ini AS inicio,
                                             (SELECT fin FROM v2.Eventos WHERE evento_id = @id) AS fin, @ang AS angulo_max_gr
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'POSTURA_REGISTRAR', 'Eventos', @equipo_codigo, NULL, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT evento_id AS postura_id, @equipo_codigo AS cero, postura, instante AS inicio, fin, angulo_max_gr, CAST(1 AS BIT) AS cambio FROM v2.Eventos WHERE evento_id = @id;
END
GO
