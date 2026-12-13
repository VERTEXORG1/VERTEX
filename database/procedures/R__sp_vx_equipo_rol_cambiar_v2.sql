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
-- R__sp_vx_equipo_rol_cambiar_v2.sql  (F07, esquema v2; version de R__sp_vx_equipo_rol_cambiar.sql)
-- ESCRITA, SIN APLICAR. Cambia el rol de un equipo (PRINCIPAL o RESERVA) con historial en v2.AsignacionesEquipo (objeto rol: sistema + rol): cierra el vigente (hasta = @desde) y abre el nuevo.
-- Solo ADMINISTRADOR (50403). Solo tipos con usa_roles = 1 (50400). @motivo obligatorio (50400). @desde NULL = ahora UTC, posterior al inicio del rol vigente (50400).
-- Mismo rol y sistema que el vigente: cambio = 0 y no escribe. @silencioso = 1 no devuelve resultado. Audita EQUIPO_ROL_CAMBIAR. Devuelve: equipo, rol, principal (NULL), linea (codigo del sistema), desde, cambio.
-- ORDEN DE PARAMETROS IGUAL A LA VIEJA (lo llama sp_vx_equipo_guardar_v2 en posicional): actor, equipo_codigo, rol, principal_codigo, linea_codigo, planta_codigo, desde, origen, motivo, ip_origen, silencioso.
-- CAMBIOS: el rol AUXILIAR YA NO EXISTE (V051): @rol solo PRINCIPAL o RESERVA y @principal_codigo debe venir NULL (si no, 50400); se conserva el parametro por compatibilidad posicional.
--   @linea_codigo es el codigo del SISTEMA (v2.Sistemas; con @planta_codigo si el codigo se repite entre plantas); NULL = el sistema del equipo. La asignacion de rol exige sistema (CHECK): sin
--   sistema indicado ni del equipo: 50400. @origen ya no se guarda (EquipoRolHistorial.origen no se migro): va en la auditoria. asignacion_num = MAX + 1.
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_equipo_rol_cambiar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_equipo_rol_cambiar_v2
    @actor_id         UNIQUEIDENTIFIER,
    @equipo_codigo    VARCHAR(30),
    @rol              VARCHAR(9),
    @principal_codigo VARCHAR(30) = NULL,
    @linea_codigo     VARCHAR(30) = NULL,
    @planta_codigo    VARCHAR(20) = NULL,
    @desde            DATETIME2(3) = NULL,
    @origen           VARCHAR(10) = 'MANUAL',
    @motivo           NVARCHAR(300),
    @ip_origen        VARCHAR(45) = NULL,
    @silencioso       BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @equipo_codigo = UPPER(NULLIF(LTRIM(RTRIM(@equipo_codigo)), ''));
    SET @rol = UPPER(NULLIF(LTRIM(RTRIM(@rol)), ''));
    SET @linea_codigo = UPPER(NULLIF(LTRIM(RTRIM(@linea_codigo)), ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'EQUIPO_ROL_CAMBIAR', 'AsignacionesEquipo', @equipo_codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @rol IS NULL OR @rol NOT IN ('PRINCIPAL', 'RESERVA') THROW 50400, N'El rol debe ser PRINCIPAL o RESERVA (AUXILIAR ya no existe).', 1;
    IF NULLIF(LTRIM(RTRIM(@principal_codigo)), '') IS NOT NULL THROW 50400, N'Ya no hay equipo principal: el rol AUXILIAR no existe.', 1;

    DECLARE @equipo_num SMALLINT, @usa_roles BIT, @sis_eq SMALLINT;
    SELECT @equipo_num = e.equipo_num, @usa_roles = t.usa_roles, @sis_eq = e.sistema_id
    FROM v2.Equipos e JOIN v2.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num WHERE e.codigo = @equipo_codigo;
    IF @equipo_num IS NULL THROW 50404, N'El equipo no existe.', 1;
    IF @usa_roles = 0 THROW 50400, N'El tipo de este equipo no usa roles.', 1;

    DECLARE @sistema_id SMALLINT = @sis_eq;
    IF @linea_codigo IS NOT NULL
    BEGIN
        DECLARE @s TABLE (sistema_id SMALLINT PRIMARY KEY);
        INSERT INTO @s (sistema_id)
        SELECT s.sistema_id FROM v2.Sistemas s
        JOIN v2.Secciones sc ON sc.seccion_id = s.seccion_id
        JOIN v2.Plantas p ON p.planta_num = sc.planta_num
        WHERE s.codigo = @linea_codigo AND (@planta_codigo IS NULL OR p.codigo = UPPER(LTRIM(RTRIM(@planta_codigo))));
        IF (SELECT COUNT(*) FROM @s) > 1 THROW 50400, N'El sistema existe en varias plantas: indique @planta_codigo.', 1;
        SET @sistema_id = (SELECT TOP (1) sistema_id FROM @s);
        IF @sistema_id IS NULL THROW 50404, N'El sistema no existe.', 1;
    END
    IF @sistema_id IS NULL THROW 50400, N'El rol necesita un sistema: indique @linea_codigo o asigne el sistema al equipo.', 1;

    BEGIN TRANSACTION;
    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());
    DECLARE @hist INT, @rol_ant VARCHAR(9), @sis_ant SMALLINT, @desde_ant DATETIME2;
    SELECT @hist = asignacion_num, @rol_ant = rol, @sis_ant = sistema_id, @desde_ant = desde
    FROM v2.AsignacionesEquipo WITH (UPDLOCK, HOLDLOCK) WHERE equipo_num = @equipo_num AND sistema_id IS NOT NULL AND hasta IS NULL;
    IF @hist IS NOT NULL AND @rol_ant = @rol AND @sis_ant = @sistema_id
    BEGIN
        COMMIT TRANSACTION;
        IF @silencioso = 0
            SELECT @equipo_codigo AS equipo, @rol AS rol, CAST(NULL AS VARCHAR(30)) AS principal, (SELECT codigo FROM v2.Sistemas WHERE sistema_id = @sistema_id) AS linea,
                   @desde_ant AS desde, CAST(0 AS BIT) AS cambio;
        RETURN;
    END
    IF @hist IS NOT NULL AND @ahora <= @desde_ant THROW 50400, N'La fecha del nuevo rol debe ser posterior al inicio del rol vigente.', 1;
    IF @hist IS NOT NULL UPDATE v2.AsignacionesEquipo SET hasta = @ahora WHERE asignacion_num = @hist;
    DECLARE @n INT = (SELECT ISNULL(MAX(asignacion_num), 0) + 1 FROM v2.AsignacionesEquipo WITH (UPDLOCK, HOLDLOCK));
    INSERT INTO v2.AsignacionesEquipo (asignacion_num, equipo_num, sistema_id, rol, desde, motivo, quien)
    VALUES (@n, @equipo_num, @sistema_id, @rol, @ahora, @motivo, @actor_id);
    DECLARE @antes NVARCHAR(MAX) = CASE WHEN @hist IS NULL THEN NULL ELSE (SELECT @rol_ant AS rol, @sis_ant AS sistema_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES) END;
    DECLARE @despues NVARCHAR(MAX) = (SELECT @rol AS rol, @sistema_id AS sistema_id, @ahora AS desde, ISNULL(@origen, 'MANUAL') AS origen FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'EQUIPO_ROL_CAMBIAR', 'AsignacionesEquipo', @equipo_codigo, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    IF @silencioso = 0
        SELECT @equipo_codigo AS equipo, @rol AS rol, CAST(NULL AS VARCHAR(30)) AS principal, (SELECT codigo FROM v2.Sistemas WHERE sistema_id = @sistema_id) AS linea,
               @ahora AS desde, CAST(1 AS BIT) AS cambio;
END
GO
