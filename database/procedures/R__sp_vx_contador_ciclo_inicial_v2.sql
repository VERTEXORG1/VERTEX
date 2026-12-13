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
-- R__sp_vx_contador_ciclo_inicial_v2.sql  (F07, esquema v2; version de R__sp_vx_contador_ciclo_inicial.sql)  ESCRITA, SIN APLICAR.
-- Abre el CICLO INICIAL (ciclo = 1) de un CERO que ya funciona pero nunca tuvo contador (v2.CiclosMotor clase 'C'). Misma logica y errores: 50400 / 50403 / 50404 / 50409.
-- CAMBIO DE FIRMA: @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. Salida: contador_id -> ciclo_id INT, equipo_id -> equipo_num, motor_id SMALLINT, ciclo_numero (= ciclo), inicio_ciclo (= inicio), horas_acumuladas, motivo_inicio, activo, creado.
-- Reglas: motor = el motor abierto del CERO en v2.AsignacionesEquipo (hasta NULL; con varios, el de menor funcion_motor_id). inicio = desde de esa asignacion si es <= primera lectura; si no, primera lectura - 1 s
--   (v2.LecturasInversor5min). Idempotente: con un ciclo clase C activo del equipo devuelve ese con creado = 0. Si ya tuvo ciclos y ninguno activo: 50409. Motor con contador activo en otro equipo (UX_v2_Ciclos_activo): 50409.
--   horas_acumuladas = 0 (las llena el recalculo de horas desde v2.ResumenDiarioEquipo / v2.SesionesMarcha). intervencion_num NULL. Actor: roles de mantenimiento (como sp_vx_registrar_intervencion_v2).
-- Audita CONTADOR_CICLO_INICIAL. Re-ejecutable. REVERSA: DROP PROCEDURE dbo.sp_vx_contador_ciclo_inicial_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_contador_ciclo_inicial_v2
    @equipo_num     SMALLINT,
    @registrado_por UNIQUEIDENTIFIER,
    @motivo         NVARCHAR(300) = NULL,
    @origen         VARCHAR(10)   = 'MANUAL',
    @ip_origen      VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'Ciclo inicial: puesta en servicio')));
    SET @origen = UPPER(ISNULL(@origen, 'MANUAL'));

    DECLARE @id_texto NVARCHAR(100) = CAST(@equipo_num AS NVARCHAR(100)), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @registrado_por, 'ADMINISTRADOR,ING_MANTENIMIENTO,TECNICO,TECNICO_ELECTRICO,TECNICO_MECANICO,DIRECTOR_PRODUCCION',
                                      'CONTADOR_CICLO_INICIAL', 'CiclosMotor', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF LEN(@motivo) < 1 THROW 50400, N'El motivo no puede quedar vacio.', 1;
    IF @origen NOT IN ('MANUAL', 'MINADO') THROW 50400, N'Origen no valido.', 1;

    IF NOT EXISTS (SELECT 1 FROM v2.Equipos WHERE equipo_num = @equipo_num) THROW 50404, N'El CERO no existe.', 1;

    DECLARE @motor_id SMALLINT, @instalado DATETIME2(7), @primera DATETIME2(7), @inicio DATETIME2(3);
    DECLARE @propia BIT = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    IF @propia = 1 BEGIN TRANSACTION;

    -- idempotencia: ya hay un contador activo del CERO -> se devuelve sin escribir
    IF EXISTS (SELECT 1 FROM v2.CiclosMotor WITH (UPDLOCK, HOLDLOCK) WHERE clase = 'C' AND equipo_num = @equipo_num AND activo = 1)
    BEGIN
        IF @propia = 1 COMMIT TRANSACTION;
        SELECT TOP (1) k.ciclo_id, k.equipo_num, k.motor_id, k.ciclo AS ciclo_numero, k.inicio AS inicio_ciclo, k.horas_acumuladas, k.motivo_inicio, k.activo, CAST(0 AS BIT) AS creado
        FROM v2.CiclosMotor k WHERE k.clase = 'C' AND k.equipo_num = @equipo_num AND k.activo = 1;
        RETURN;
    END

    IF EXISTS (SELECT 1 FROM v2.CiclosMotor WHERE clase = 'C' AND equipo_num = @equipo_num)
        THROW 50409, N'El CERO ya tuvo ciclos y ninguno esta activo: un ciclo nuevo se abre reiniciando con una intervencion.', 1;

    SELECT TOP (1) @motor_id = a.motor_id, @instalado = a.desde
    FROM v2.AsignacionesEquipo a
    WHERE a.equipo_num = @equipo_num AND a.motor_id IS NOT NULL AND a.hasta IS NULL
    ORDER BY a.funcion_motor_id, a.desde DESC;
    IF @motor_id IS NULL THROW 50404, N'El CERO no tiene un motor vigente.', 1;

    IF EXISTS (SELECT 1 FROM v2.CiclosMotor WITH (UPDLOCK) WHERE clase = 'C' AND motor_id = @motor_id AND activo = 1)
        THROW 50409, N'El motor vigente ya tiene un contador activo en otro CERO.', 1;

    SELECT @primera = MIN(l.instante) FROM v2.LecturasInversor5min l WHERE l.equipo_num = @equipo_num;
    IF @primera IS NULL THROW 50404, N'El CERO no tiene lecturas: no hay historia que contar.', 1;

    SET @inicio = CAST(CASE WHEN @instalado IS NOT NULL AND @instalado <= @primera THEN @instalado ELSE DATEADD(SECOND, -1, @primera) END AS DATETIME2(3));

    DECLARE @nuevo TABLE (ciclo_id INT);
    INSERT INTO v2.CiclosMotor (clase, equipo_num, motor_id, ciclo, inicio, horas_acumuladas, motivo_inicio, intervencion_num, activo, creado_en)
    OUTPUT inserted.ciclo_id INTO @nuevo
    VALUES ('C', @equipo_num, @motor_id, 1, @inicio, 0, LEFT(@motivo, 400), NULL, 1, SYSUTCDATETIME());
    DECLARE @ciclo_id INT = (SELECT ciclo_id FROM @nuevo);

    DECLARE @despues NVARCHAR(MAX) = (SELECT @motor_id AS motor_id, 1 AS ciclo_numero, @inicio AS inicio_ciclo, @origen AS origen FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo_aud NVARCHAR(300) = LEFT(CONCAT(N'Ciclo inicial | ', @motivo), 300);
    EXEC dbo.sp_vx_auditar_v2 @registrado_por, @username, @contexto, 'CONTADOR_CICLO_INICIAL', 'CiclosMotor', @id_texto, NULL, @despues, @motivo_aud, @ip_origen;

    IF @propia = 1 COMMIT TRANSACTION;

    SELECT k.ciclo_id, k.equipo_num, k.motor_id, k.ciclo AS ciclo_numero, k.inicio AS inicio_ciclo, k.horas_acumuladas, k.motivo_inicio, k.activo, CAST(1 AS BIT) AS creado
    FROM v2.CiclosMotor k WHERE k.ciclo_id = @ciclo_id;
END
GO
