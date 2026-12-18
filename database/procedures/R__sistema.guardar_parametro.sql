SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sistema.guardar_parametro.sql  (F07, esquema nuevo v2; requiere V072 sistema.Parametros y V071 seguridad.Usuarios)
-- Version _v2 de sp_vx_parametro_guardar: cambia un parametro con vigencia en sistema.Parametros (una sola tabla; ya no hay
-- ConfiguracionSistema / ConfiguracionCalculo / ParametrosHistorial). Cierra la fila abierta (vigente_hasta = @vigente_desde) y abre
-- otra con valor_anterior, valor, cambiado_por (quien), vigente_desde (cuando) y motivo.
--   @ambito  GLOBAL, PLANTA, LINEA, TIPO_EQUIPO, EQUIPO, MODELO_INVERSOR, INVERSOR, VARIABLE o NODO (50400 si no). GLOBAL no lleva
--            @ambito_id; los demas si: planta_num, sistema_id (LINEA), equipo_num, inversor_num, modelo_inversor_id, variable_num,
--            caja_num (NODO: el nodo viejo es la caja) o el codigo del tipo. Se comprueba que exista en las tablas v2 (50404).
--   @vigente_desde  NULL = ahora (UTC); debe ser posterior al inicio de la vigencia actual (50400).
--   @valor   no vacio; igual al vigente: no hace nada (cambio = 0). (El umbral de retencion "nunca" = '' va por
--            retencion.guardar_umbral_purga.)
--   Solo ADMINISTRADOR (50403) y @motivo obligatorio (50400). Audita PARAMETRO_GUARDAR en seguridad.Auditoria (entidad nueva 'Parametros').
--   @sin_auditoria = 1 solo desde otro procedimiento (@@NESTLEVEL > 1): no verifica ni audita.
--   NODO + INTERVALO_ENVIO_MIN (1..1440): ademas actualiza red.Cajas.intervalo_envio_min cuando la vigencia ya empezo.
-- No hay lectores directos que sincronizar (antes ConfiguracionSistema/Calculo): la fila abierta de sistema.Parametros ES el valor.
-- Devuelve: clave, ambito, ambito_id, valor, valor_anterior, vigente_desde, cambio (0/1).
-- Re-ejecutable (CREATE OR ALTER). Solo se crea en VERTEX_V2.
-- ============================================================
CREATE OR ALTER PROCEDURE sistema.guardar_parametro
    @clave         VARCHAR(80),
    @ambito        VARCHAR(16)    = 'GLOBAL',
    @ambito_id     VARCHAR(40)    = NULL,
    @valor         NVARCHAR(1000),
    @motivo        NVARCHAR(300)  = NULL,
    @usuario_id    UNIQUEIDENTIFIER = NULL,
    @vigente_desde DATETIME2(3)   = NULL,
    @ip_origen     VARCHAR(45)    = NULL,
    @sin_auditoria BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @clave = LTRIM(RTRIM(ISNULL(@clave, '')));
    SET @ambito = UPPER(LTRIM(RTRIM(ISNULL(@ambito, 'GLOBAL'))));
    SET @ambito_id = NULLIF(LTRIM(RTRIM(@ambito_id)), '');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(100), @es_admin BIT = 0, @contexto VARCHAR(20) = CASE DB_NAME() WHEN N'VERTEX_DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @id_texto NVARCHAR(200) = CONCAT(@clave, N'|', @ambito, N'|', ISNULL(@ambito_id, N''));
    IF @sin_auditoria = 1 AND @@NESTLEVEL < 2
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    IF @sin_auditoria = 0
    BEGIN
        SELECT @username = u.username, @es_admin = MAX(CASE WHEN r.codigo = 'ADMINISTRADOR' THEN 1 ELSE 0 END)
        FROM seguridad.Usuarios u
        LEFT JOIN seguridad.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
        LEFT JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
        WHERE u.usuario_id = @usuario_id AND u.activo = 1
        GROUP BY u.username;
        IF @es_admin = 0
        BEGIN
            INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
            VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @usuario_id END, @username, 'PARAMETRO_GUARDAR', 'Parametros', @id_texto,
                    'DENEGADO', @contexto, N'Solo un administrador puede hacer este cambio.', @ip_origen);
            THROW 50403, N'No tienes permiso para esta accion.', 1;
        END
    END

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

    -- El ambito existe (tablas v2)
    IF @ambito <> 'GLOBAL'
    BEGIN
        DECLARE @existe BIT = CASE @ambito
            WHEN 'NODO'            THEN CASE WHEN EXISTS (SELECT 1 FROM red.Cajas WHERE CAST(caja_num AS VARCHAR(40)) = @ambito_id) THEN 1 ELSE 0 END
            WHEN 'EQUIPO'          THEN CASE WHEN EXISTS (SELECT 1 FROM planta.Equipos WHERE CAST(equipo_num AS VARCHAR(40)) = @ambito_id) THEN 1 ELSE 0 END
            WHEN 'LINEA'           THEN CASE WHEN EXISTS (SELECT 1 FROM planta.Sistemas WHERE CAST(sistema_id AS VARCHAR(40)) = @ambito_id) THEN 1 ELSE 0 END
            WHEN 'PLANTA'          THEN CASE WHEN EXISTS (SELECT 1 FROM planta.Plantas WHERE CAST(planta_num AS VARCHAR(40)) = @ambito_id) THEN 1 ELSE 0 END
            WHEN 'INVERSOR'        THEN CASE WHEN EXISTS (SELECT 1 FROM red.Inversores WHERE CAST(inversor_num AS VARCHAR(40)) = @ambito_id) THEN 1 ELSE 0 END
            WHEN 'MODELO_INVERSOR' THEN CASE WHEN EXISTS (SELECT 1 FROM red.ModelosInversor WHERE CAST(modelo_inversor_id AS VARCHAR(40)) = @ambito_id) THEN 1 ELSE 0 END
            WHEN 'VARIABLE'        THEN CASE WHEN EXISTS (SELECT 1 FROM red.Variables WHERE CAST(variable_num AS VARCHAR(40)) = @ambito_id) THEN 1 ELSE 0 END
            ELSE 1 END;
        IF @existe = 0
            THROW 50404, N'El ambito indicado no existe.', 1;
    END

    -- Claves de solo lectura no se editan
    IF EXISTS (SELECT 1 FROM sistema.Parametros WHERE clave = @clave AND solo_lectura = 1)
        THROW 50400, N'Ese parametro es de solo lectura.', 1;

    -- Intervalo de envio de un nodo (caja): entero 1..1440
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

    DECLARE @num INT, @anterior NVARCHAR(1000), @desde_ant DATETIME2(3), @descripcion NVARCHAR(600), @solo_lectura BIT = 0;
    SELECT @num = parametro_num, @anterior = valor, @desde_ant = vigente_desde, @descripcion = descripcion, @solo_lectura = solo_lectura
    FROM sistema.Parametros WITH (UPDLOCK, HOLDLOCK)
    WHERE clave = @clave AND ambito = @ambito AND ISNULL(ambito_id, '') = ISNULL(@ambito_id, '') AND vigente_hasta IS NULL;

    IF @num IS NOT NULL AND @anterior = @valor
    BEGIN
        COMMIT TRANSACTION;
        SELECT @clave AS clave, @ambito AS ambito, @ambito_id AS ambito_id, @valor AS valor, @anterior AS valor_anterior,
               @desde_ant AS vigente_desde, CAST(0 AS BIT) AS cambio;
        RETURN;
    END
    IF @num IS NOT NULL AND @vigente_desde <= @desde_ant
        THROW 50400, N'La vigencia nueva debe ser posterior al inicio de la vigencia actual del parametro.', 1;

    IF @num IS NULL
        SELECT TOP (1) @descripcion = descripcion FROM sistema.Parametros WHERE clave = @clave ORDER BY vigente_desde DESC;
    ELSE
        UPDATE sistema.Parametros SET vigente_hasta = @vigente_desde WHERE parametro_num = @num;

    INSERT INTO sistema.Parametros (clave, ambito, ambito_id, valor, valor_anterior, vigente_desde, cambiado_por, motivo, descripcion, solo_lectura)
    VALUES (@clave, @ambito, @ambito_id, @valor, @anterior, @vigente_desde, @usuario_id, @motivo, @descripcion, @solo_lectura);

    IF @intervalo IS NOT NULL AND @vigente_desde <= @ahora
        UPDATE red.Cajas SET intervalo_envio_min = @intervalo WHERE CAST(caja_num AS VARCHAR(40)) = @ambito_id;

    IF @sin_auditoria = 0
    BEGIN
        DECLARE @a NVARCHAR(MAX) = (SELECT @anterior AS valor, @desde_ant AS vigente_desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @d NVARCHAR(MAX) = (SELECT @valor AS valor, @vigente_desde AS vigente_desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, motivo, ip_origen)
        VALUES (@usuario_id, @username, 'PARAMETRO_GUARDAR', 'Parametros', @id_texto, 'EXITO', @contexto, @a, @d, @motivo, @motivo, @ip_origen);
    END

    COMMIT TRANSACTION;

    SELECT @clave AS clave, @ambito AS ambito, @ambito_id AS ambito_id, @valor AS valor, @anterior AS valor_anterior,
           @vigente_desde AS vigente_desde, CAST(1 AS BIT) AS cambio;
END
GO
