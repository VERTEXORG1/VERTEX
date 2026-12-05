SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_nodo_registrar_editar.sql
-- Registra un nodo (ESP32) por su MAC o, si ya existe, edita sus datos (V012, V017, V024).
-- Solo administrador (50403). @motivo obligatorio (50400).
--   - @mac: 12 hex, con o sin separadores (: o -); se guarda en mayusculas sin ellos (50400 si no).
--   - @nombre obligatorio al registrar; al editar, NULL conserva el actual.
--   - @fecha_instalacion NULL: al registrar = hoy (UTC); al editar conserva la actual.
--   - @intervalo_envio_min NULL: al registrar = parametro INTERVALO_REGISTRO_MIN (fn_vx_parametro, ambito NODO, con su valor
--     global); al editar conserva el actual. 1..1440 (50400).
--   - [S2] V017: Nodos.dispositivo_id es NOT NULL (una sola identidad por nodo). @dispositivo_codigo NULL: al registrar se crea el
--     Dispositivo tipo NODO 'NODO-<mac>'; al editar conserva el enlace. Si se indica, debe existir (50404) y no estar enlazado a
--     otro nodo (50409). '' ya no quita el enlace (50400).
--   - Parametros nuevos al final: @tipo (CAJA, PILOTO o RECEPTOR_BANCO; al registrar, CAJA por defecto; 50400 si otro) y
--     @lugar_id (Lugares: donde vive el nodo, p. ej. el receptor de banco en Banco 1; 50404 si no existe; -1 lo quita).
--   - La version del programa (firmware_version) NO se edita aqui: la informa el ESP32.
--   - Si nada cambia: cambio = 0 y no escribe Auditoria.
-- Audita NODO_REGISTRAR o NODO_EDITAR con antes/despues.
-- Devuelve: mac, nombre, fecha_instalacion, intervalo_envio_min, dispositivo, creado (0/1), cambio (0/1), tipo, lugar_id.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_nodo_registrar_editar
    @actor_id            UNIQUEIDENTIFIER,
    @mac                 VARCHAR(17),
    @nombre              NVARCHAR(100) = NULL,
    @fecha_instalacion   DATE = NULL,
    @intervalo_envio_min INT = NULL,
    @dispositivo_codigo  VARCHAR(50) = NULL,
    @motivo              NVARCHAR(300),
    @ip_origen           VARCHAR(45) = NULL,
    @tipo                VARCHAR(14) = NULL,
    @lugar_id            INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @mac    = UPPER(REPLACE(REPLACE(LTRIM(RTRIM(@mac)), ':', ''), '-', ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @tipo   = UPPER(NULLIF(LTRIM(RTRIM(@tipo)), ''));

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'NODO_REGISTRAR_EDITAR', 'Nodos', @mac, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;
    IF @mac IS NULL OR LEN(@mac) <> 12 OR @mac LIKE '%[^0-9A-F]%'
        THROW 50400, N'La huella del nodo (MAC) debe tener 12 caracteres hexadecimales (0-9, A-F).', 1;
    IF @intervalo_envio_min IS NOT NULL AND @intervalo_envio_min NOT BETWEEN 1 AND 1440
        THROW 50400, N'El intervalo de envio debe estar entre 1 y 1440 minutos.', 1;
    IF @tipo IS NOT NULL AND @tipo NOT IN ('CAJA', 'PILOTO', 'RECEPTOR_BANCO')
        THROW 50400, N'El tipo de nodo debe ser CAJA, PILOTO o RECEPTOR_BANCO.', 1;
    IF @dispositivo_codigo IS NOT NULL AND LTRIM(RTRIM(@dispositivo_codigo)) = ''
        THROW 50400, N'El nodo necesita su dispositivo: no se puede quitar el enlace.', 1;
    IF @lugar_id IS NOT NULL AND @lugar_id <> -1 AND NOT EXISTS (SELECT 1 FROM dbo.Lugares WHERE lugar_id = @lugar_id)
        THROW 50404, N'El lugar no existe.', 1;

    DECLARE @disp_id UNIQUEIDENTIFIER = NULL;
    IF @dispositivo_codigo IS NOT NULL
    BEGIN
        SELECT @disp_id = dispositivo_id FROM dbo.Dispositivos WHERE codigo = LTRIM(RTRIM(@dispositivo_codigo));
        IF @disp_id IS NULL
            THROW 50404, N'El dispositivo no existe.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @nodo_id UNIQUEIDENTIFIER, @n_ant NVARCHAR(100), @f_ant DATE, @i_ant INT, @d_ant UNIQUEIDENTIFIER, @t_ant VARCHAR(14), @l_ant INT;
    SELECT @nodo_id = nodo_id, @n_ant = nombre, @f_ant = fecha_instalacion, @i_ant = intervalo_envio_min, @d_ant = dispositivo_id, @t_ant = tipo, @l_ant = lugar_id
    FROM dbo.Nodos WITH (UPDLOCK, HOLDLOCK) WHERE mac = @mac;

    IF @disp_id IS NOT NULL AND EXISTS (SELECT 1 FROM dbo.Nodos WHERE dispositivo_id = @disp_id AND ISNULL(nodo_id, '00000000-0000-0000-0000-000000000000') <> ISNULL(@nodo_id, '00000000-0000-0000-0000-000001000000'))
        THROW 50409, N'Ese dispositivo ya esta enlazado a otro nodo.', 1;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @creado BIT = 0;

    IF @nodo_id IS NULL
    BEGIN
        IF @nombre IS NULL
            THROW 50400, N'El nombre del nodo es obligatorio.', 1;
        SET @creado = 1;
        SET @fecha_instalacion = ISNULL(@fecha_instalacion, CAST(@ahora AS DATE));
        SET @intervalo_envio_min = ISNULL(@intervalo_envio_min, TRY_CAST(dbo.fn_vx_parametro('INTERVALO_REGISTRO_MIN', 'NODO', @mac, @ahora) AS INT));
        IF @intervalo_envio_min IS NULL OR @intervalo_envio_min NOT BETWEEN 1 AND 1440
            THROW 50400, N'Indique el intervalo de envio: el parametro INTERVALO_REGISTRO_MIN no esta definido.', 1;

        IF @disp_id IS NULL
        BEGIN
            DECLARE @cod_disp VARCHAR(50) = 'NODO-' + @mac;
            SELECT @disp_id = dispositivo_id FROM dbo.Dispositivos WHERE codigo = @cod_disp;
            IF @disp_id IS NULL
            BEGIN
                DECLARE @nd TABLE (dispositivo_id UNIQUEIDENTIFIER);
                INSERT INTO dbo.Dispositivos (codigo, nombre, tipo) OUTPUT inserted.dispositivo_id INTO @nd VALUES (@cod_disp, @nombre, 'NODO');
                SELECT @disp_id = dispositivo_id FROM @nd;
            END
            ELSE IF EXISTS (SELECT 1 FROM dbo.Nodos WHERE dispositivo_id = @disp_id)
                THROW 50409, N'El dispositivo NODO de esa MAC ya esta enlazado a otro nodo.', 1;
        END

        INSERT INTO dbo.Nodos (mac, nombre, fecha_instalacion, intervalo_envio_min, dispositivo_id, tipo, lugar_id)
        VALUES (@mac, @nombre, @fecha_instalacion, @intervalo_envio_min, @disp_id, ISNULL(@tipo, 'CAJA'), CASE WHEN @lugar_id = -1 THEN NULL ELSE @lugar_id END);

        DECLARE @disp_cod_n VARCHAR(50) = (SELECT codigo FROM dbo.Dispositivos WHERE dispositivo_id = @disp_id);
        DECLARE @despues_n NVARCHAR(MAX) = (SELECT @mac AS mac, @nombre AS nombre, @fecha_instalacion AS fecha_instalacion,
                                                   @intervalo_envio_min AS intervalo_envio_min, @disp_cod_n AS dispositivo,
                                                   ISNULL(@tipo, 'CAJA') AS tipo, @lugar_id AS lugar_id
                                            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'NODO_REGISTRAR', 'Nodos', @mac,
                                      NULL, @despues_n, @motivo, @ip_origen;
    END
    ELSE
    BEGIN
        DECLARE @nombre_n NVARCHAR(100) = ISNULL(@nombre, @n_ant);
        DECLARE @fecha_n DATE = ISNULL(@fecha_instalacion, @f_ant);
        DECLARE @inter_n INT = ISNULL(@intervalo_envio_min, @i_ant);
        DECLARE @disp_n UNIQUEIDENTIFIER = ISNULL(@disp_id, @d_ant);
        DECLARE @tipo_n VARCHAR(14) = ISNULL(@tipo, @t_ant);
        DECLARE @lugar_n INT = CASE WHEN @lugar_id = -1 THEN NULL ELSE ISNULL(@lugar_id, @l_ant) END;

        IF @nombre_n = @n_ant AND ISNULL(@fecha_n, '19000101') = ISNULL(@f_ant, '19000101') AND @inter_n = @i_ant
           AND @disp_n = @d_ant AND @tipo_n = @t_ant AND ISNULL(@lugar_n, 0) = ISNULL(@l_ant, 0)
        BEGIN
            COMMIT TRANSACTION;
            SELECT n.mac, n.nombre, n.fecha_instalacion, n.intervalo_envio_min, d.codigo AS dispositivo,
                   CAST(0 AS BIT) AS creado, CAST(0 AS BIT) AS cambio, n.tipo, n.lugar_id
            FROM dbo.Nodos n LEFT JOIN dbo.Dispositivos d ON d.dispositivo_id = n.dispositivo_id WHERE n.mac = @mac;
            RETURN;
        END

        IF @tipo_n = 'RECEPTOR_BANCO' AND @t_ant <> 'RECEPTOR_BANCO' AND EXISTS (SELECT 1 FROM dbo.AsignacionNodoCaja WHERE nodo_id = @nodo_id AND hasta IS NULL)
            THROW 50409, N'NODO_EN_CAJA: retire el nodo de su caja antes de hacerlo receptor de banco.', 1;

        DECLARE @d_ant_cod VARCHAR(50) = (SELECT codigo FROM dbo.Dispositivos WHERE dispositivo_id = @d_ant);
        DECLARE @d_nue_cod VARCHAR(50) = (SELECT codigo FROM dbo.Dispositivos WHERE dispositivo_id = @disp_n);

        UPDATE dbo.Nodos
        SET nombre = @nombre_n, fecha_instalacion = @fecha_n, intervalo_envio_min = @inter_n,
            dispositivo_id = @disp_n, tipo = @tipo_n, lugar_id = @lugar_n, actualizado_en = @ahora
        WHERE nodo_id = @nodo_id;

        DECLARE @antes NVARCHAR(MAX) = (SELECT @mac AS mac, @n_ant AS nombre, @f_ant AS fecha_instalacion,
                                               @i_ant AS intervalo_envio_min, @d_ant_cod AS dispositivo, @t_ant AS tipo, @l_ant AS lugar_id
                                        FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @despues NVARCHAR(MAX) = (SELECT @mac AS mac, @nombre_n AS nombre, @fecha_n AS fecha_instalacion,
                                                 @inter_n AS intervalo_envio_min, @d_nue_cod AS dispositivo, @tipo_n AS tipo, @lugar_n AS lugar_id
                                          FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'NODO_EDITAR', 'Nodos', @mac,
                                      @antes, @despues, @motivo, @ip_origen;
    END

    COMMIT TRANSACTION;

    SELECT n.mac, n.nombre, n.fecha_instalacion, n.intervalo_envio_min, d.codigo AS dispositivo,
           @creado AS creado, CAST(1 AS BIT) AS cambio, n.tipo, n.lugar_id
    FROM dbo.Nodos n LEFT JOIN dbo.Dispositivos d ON d.dispositivo_id = n.dispositivo_id WHERE n.mac = @mac;
END
GO
