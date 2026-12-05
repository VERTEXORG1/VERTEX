SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_parametro_guardar.sql  (F07 · S2 · V019)
-- Cambia un parametro con vigencia: cierra la fila vigente de ParametrosHistorial (vigente_hasta = @vigente_desde) y abre
-- otra con el valor nuevo, en la misma transaccion que la auditoria. dbo.fn_vx_parametro lee de aqui.
--   @ambito  GLOBAL, PLANTA, LINEA, TIPO_EQUIPO, EQUIPO, MODELO_INVERSOR, INVERSOR, VARIABLE o NODO (50400 si no).
--            GLOBAL no lleva @ambito_id; los demas si (nodo_num, equipo_num, linea_num, planta_num, inversor_num,
--            modelo_inversor_id, variable_id o el codigo del tipo). Se comprueba que exista (50404).
--   @vigente_desde  NULL = ahora (UTC). Debe ser posterior al inicio de la vigencia actual (50400): los cambios van hacia
--            adelante; el minado envia el instante historico del cambio (p. ej. mitad de noviembre).
--   @valor   no vacio. Mismo valor que el vigente: no hace nada (cambio = 0).
--   Solo ADMINISTRADOR (50403) y @motivo obligatorio (50400). Audita PARAMETRO_GUARDAR.
--   Llamado desde otro procedimiento (@@NESTLEVEL > 1) con @sin_auditoria = 1 no verifica ni audita (lo hace el que llama).
-- Sincroniza los lectores directos: en GLOBAL, ConfiguracionSistema / ConfiguracionCalculo (si la clave existe y no es de solo
-- lectura); en NODO con INTERVALO_ENVIO_MIN (1..1440), Nodos.intervalo_envio_min. Solo cuando la vigencia ya empezo.
-- Devuelve: clave, ambito, ambito_id, valor, valor_anterior, vigente_desde, cambio (0/1).
-- Re-ejecutable. Requiere V019.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_parametro_guardar
    @clave         VARCHAR(80),
    @ambito        VARCHAR(16)   = 'GLOBAL',
    @ambito_id     VARCHAR(40)   = NULL,
    @valor         NVARCHAR(500),
    @motivo        NVARCHAR(300) = NULL,
    @usuario_id    UNIQUEIDENTIFIER = NULL,
    @vigente_desde DATETIME2(3)  = NULL,
    @ip_origen     VARCHAR(45)   = NULL,
    @sin_auditoria BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @clave = LTRIM(RTRIM(ISNULL(@clave, '')));
    SET @ambito = UPPER(LTRIM(RTRIM(ISNULL(@ambito, 'GLOBAL'))));
    SET @ambito_id = NULLIF(LTRIM(RTRIM(@ambito_id)), '');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    DECLARE @id_texto NVARCHAR(100) = CONCAT(@clave, N'|', @ambito, N'|', ISNULL(@ambito_id, N''));
    IF @sin_auditoria = 1 AND @@NESTLEVEL < 2
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    IF @sin_auditoria = 0
        EXEC dbo.sp_vx_actor_admin_verificar @usuario_id, 'PARAMETRO_GUARDAR', 'ParametrosHistorial', @id_texto, @ip_origen,
                                             @username OUTPUT, @contexto OUTPUT;

    IF @clave = '' OR LEN(@clave) > 80
        THROW 50400, N'La clave del parametro es obligatoria (hasta 80 caracteres).', 1;
    IF @ambito NOT IN ('GLOBAL', 'PLANTA', 'LINEA', 'TIPO_EQUIPO', 'EQUIPO', 'MODELO_INVERSOR', 'INVERSOR', 'VARIABLE', 'NODO')
        THROW 50400, N'Ambito invalido: GLOBAL, PLANTA, LINEA, TIPO_EQUIPO, EQUIPO, MODELO_INVERSOR, INVERSOR, VARIABLE o NODO.', 1;
    IF @ambito = 'GLOBAL' AND @ambito_id IS NOT NULL
        THROW 50400, N'Un parametro GLOBAL no lleva identificador de ambito.', 1;
    IF @ambito <> 'GLOBAL' AND @ambito_id IS NULL
        THROW 50400, N'Falta el identificador del ambito.', 1;
    IF @valor IS NULL OR LTRIM(RTRIM(@valor)) = N''
        THROW 50400, N'El valor es obligatorio.', 1;
    SET @valor = LTRIM(RTRIM(@valor));
    IF @sin_auditoria = 0 AND @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    -- El ambito existe
    IF @ambito <> 'GLOBAL'
    BEGIN
        DECLARE @existe BIT = CASE @ambito
            WHEN 'NODO'            THEN CASE WHEN EXISTS (SELECT 1 FROM dbo.Nodos WHERE CAST(nodo_num AS VARCHAR(40)) = @ambito_id) THEN 1 ELSE 0 END
            WHEN 'EQUIPO'          THEN CASE WHEN EXISTS (SELECT 1 FROM dbo.Equipos WHERE CAST(equipo_num AS VARCHAR(40)) = @ambito_id) THEN 1 ELSE 0 END
            WHEN 'LINEA'           THEN CASE WHEN EXISTS (SELECT 1 FROM dbo.Lineas WHERE CAST(linea_num AS VARCHAR(40)) = @ambito_id) THEN 1 ELSE 0 END
            WHEN 'PLANTA'          THEN CASE WHEN EXISTS (SELECT 1 FROM dbo.Plantas WHERE CAST(planta_num AS VARCHAR(40)) = @ambito_id) THEN 1 ELSE 0 END
            WHEN 'INVERSOR'        THEN CASE WHEN EXISTS (SELECT 1 FROM dbo.Inversores WHERE CAST(inversor_num AS VARCHAR(40)) = @ambito_id) THEN 1 ELSE 0 END
            WHEN 'MODELO_INVERSOR' THEN CASE WHEN EXISTS (SELECT 1 FROM dbo.ModelosInversor WHERE CAST(modelo_inversor_id AS VARCHAR(40)) = @ambito_id) THEN 1 ELSE 0 END
            WHEN 'VARIABLE'        THEN CASE WHEN EXISTS (SELECT 1 FROM dbo.Variables WHERE CONVERT(VARCHAR(40), variable_id) = @ambito_id) THEN 1 ELSE 0 END
            ELSE 1 END;
        IF @existe = 0
            THROW 50404, N'El ambito indicado no existe.', 1;
    END

    -- Claves del sistema de solo lectura no se editan
    IF EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = @clave AND solo_lectura = 1)
        THROW 50400, N'Ese parametro es de solo lectura.', 1;

    -- Intervalo de envio de un nodo: entero 1..1440 (como Nodos.CK_Nodos_intervalo)
    DECLARE @intervalo INT = NULL;
    IF @ambito = 'NODO' AND @clave = 'INTERVALO_ENVIO_MIN'
    BEGIN
        SET @intervalo = TRY_CAST(@valor AS INT);
        IF @intervalo IS NULL OR @intervalo NOT BETWEEN 1 AND 1440
            THROW 50400, N'El intervalo de envio debe ser un entero entre 1 y 1440 minutos.', 1;
    END

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    SET @vigente_desde = ISNULL(@vigente_desde, @ahora);

    BEGIN TRANSACTION;

    DECLARE @hist_id INT, @anterior NVARCHAR(500), @desde_ant DATETIME2(3);
    SELECT @hist_id = param_hist_id, @anterior = valor, @desde_ant = vigente_desde
    FROM dbo.ParametrosHistorial WITH (UPDLOCK, HOLDLOCK)
    WHERE clave = @clave AND ambito = @ambito AND ISNULL(ambito_id, '') = ISNULL(@ambito_id, '') AND vigente_hasta IS NULL;

    IF @hist_id IS NOT NULL AND @anterior = @valor
    BEGIN
        COMMIT TRANSACTION;
        SELECT @clave AS clave, @ambito AS ambito, @ambito_id AS ambito_id, @valor AS valor, @anterior AS valor_anterior,
               @desde_ant AS vigente_desde, CAST(0 AS BIT) AS cambio;
        RETURN;
    END
    IF @hist_id IS NOT NULL AND @vigente_desde <= @desde_ant
        THROW 50400, N'La vigencia nueva debe ser posterior al inicio de la vigencia actual del parametro.', 1;

    IF @hist_id IS NOT NULL
        UPDATE dbo.ParametrosHistorial SET vigente_hasta = @vigente_desde WHERE param_hist_id = @hist_id;

    INSERT INTO dbo.ParametrosHistorial (clave, ambito, ambito_id, valor, vigente_desde, cambiado_por, motivo)
    VALUES (@clave, @ambito, @ambito_id, @valor, @vigente_desde, @usuario_id, @motivo);

    -- Lectores directos (solo si la vigencia ya empezo)
    IF @vigente_desde <= @ahora
    BEGIN
        IF @ambito = 'GLOBAL'
        BEGIN
            UPDATE dbo.ConfiguracionSistema SET valor = @valor, actualizado_en = @ahora, actualizado_por = @usuario_id
            WHERE clave = @clave AND solo_lectura = 0;
            UPDATE dbo.ConfiguracionCalculo SET valor = @valor WHERE clave = @clave AND vigente = 1;
        END
        IF @intervalo IS NOT NULL
            UPDATE dbo.Nodos SET intervalo_envio_min = @intervalo, actualizado_en = @ahora
            WHERE CAST(nodo_num AS VARCHAR(40)) = @ambito_id;
    END

    IF @sin_auditoria = 0
    BEGIN
        DECLARE @a NVARCHAR(MAX) = (SELECT @anterior AS valor, @desde_ant AS vigente_desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @d NVARCHAR(MAX) = (SELECT @valor AS valor, @vigente_desde AS vigente_desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        EXEC dbo.sp_vx_planta_auditar @usuario_id, @username, @contexto, 'PARAMETRO_GUARDAR', 'ParametrosHistorial', @id_texto,
                                      @a, @d, @motivo, @ip_origen;
    END

    COMMIT TRANSACTION;

    SELECT @clave AS clave, @ambito AS ambito, @ambito_id AS ambito_id, @valor AS valor, @anterior AS valor_anterior,
           @vigente_desde AS vigente_desde, CAST(1 AS BIT) AS cambio;
END
GO
