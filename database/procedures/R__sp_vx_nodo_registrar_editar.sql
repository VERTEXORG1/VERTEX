SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_nodo_registrar_editar.sql
-- Registra un nodo (ESP32) por su MAC o, si ya existe, edita sus datos (V012).
-- Solo administrador (50403). @motivo obligatorio (50400).
--   - @mac: 12 hex, con o sin separadores (: o -); se guarda en mayusculas sin ellos (50400 si no).
--   - @nombre obligatorio al registrar; al editar, NULL conserva el actual.
--   - @fecha_instalacion NULL: al registrar = hoy (UTC); al editar conserva la actual.
--   - @intervalo_envio_min NULL: al registrar = 5; al editar conserva el actual. 1..1440 (50400).
--   - @dispositivo_codigo NULL conserva el enlace; '' lo quita; si no, debe existir en Dispositivos (50404).
--   - La version del programa (firmware_version) NO se edita aqui: la informa el ESP32.
--   - Si nada cambia: cambio = 0 y no escribe Auditoria.
-- Audita NODO_REGISTRAR o NODO_EDITAR con antes/despues.
-- Devuelve: mac, nombre, fecha_instalacion, intervalo_envio_min, dispositivo, creado (0/1), cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_nodo_registrar_editar
    @actor_id            UNIQUEIDENTIFIER,
    @mac                 VARCHAR(17),
    @nombre              NVARCHAR(100) = NULL,
    @fecha_instalacion   DATE = NULL,
    @intervalo_envio_min INT = NULL,
    @dispositivo_codigo  VARCHAR(50) = NULL,
    @motivo              NVARCHAR(300),
    @ip_origen           VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @mac    = UPPER(REPLACE(REPLACE(LTRIM(RTRIM(@mac)), ':', ''), '-', ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'NODO_REGISTRAR_EDITAR', 'Nodos', @mac, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;
    IF @mac IS NULL OR LEN(@mac) <> 12 OR @mac LIKE '%[^0-9A-F]%'
        THROW 50400, N'La huella del nodo (MAC) debe tener 12 caracteres hexadecimales (0-9, A-F).', 1;
    IF @intervalo_envio_min IS NOT NULL AND @intervalo_envio_min NOT BETWEEN 1 AND 1440
        THROW 50400, N'El intervalo de envio debe estar entre 1 y 1440 minutos.', 1;

    DECLARE @disp_id UNIQUEIDENTIFIER = NULL;
    IF @dispositivo_codigo IS NOT NULL AND LTRIM(RTRIM(@dispositivo_codigo)) <> ''
    BEGIN
        SELECT @disp_id = dispositivo_id FROM dbo.Dispositivos WHERE codigo = LTRIM(RTRIM(@dispositivo_codigo));
        IF @disp_id IS NULL
            THROW 50404, N'El dispositivo no existe.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @nodo_id UNIQUEIDENTIFIER, @n_ant NVARCHAR(100), @f_ant DATE, @i_ant INT, @d_ant UNIQUEIDENTIFIER;
    SELECT @nodo_id = nodo_id, @n_ant = nombre, @f_ant = fecha_instalacion, @i_ant = intervalo_envio_min, @d_ant = dispositivo_id
    FROM dbo.Nodos WITH (UPDLOCK, HOLDLOCK) WHERE mac = @mac;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @creado BIT = 0;

    IF @nodo_id IS NULL
    BEGIN
        IF @nombre IS NULL
            THROW 50400, N'El nombre del nodo es obligatorio.', 1;
        SET @creado = 1;
        SET @fecha_instalacion = ISNULL(@fecha_instalacion, CAST(@ahora AS DATE));
        SET @intervalo_envio_min = ISNULL(@intervalo_envio_min, 5);

        INSERT INTO dbo.Nodos (mac, nombre, fecha_instalacion, intervalo_envio_min, dispositivo_id)
        VALUES (@mac, @nombre, @fecha_instalacion, @intervalo_envio_min, @disp_id);

        DECLARE @despues_n NVARCHAR(MAX) = (SELECT @mac AS mac, @nombre AS nombre, @fecha_instalacion AS fecha_instalacion,
                                                   @intervalo_envio_min AS intervalo_envio_min, @dispositivo_codigo AS dispositivo
                                            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'NODO_REGISTRAR', 'Nodos', @mac,
                                      NULL, @despues_n, @motivo, @ip_origen;
    END
    ELSE
    BEGIN
        DECLARE @nombre_n NVARCHAR(100) = ISNULL(@nombre, @n_ant);
        DECLARE @fecha_n DATE = ISNULL(@fecha_instalacion, @f_ant);
        DECLARE @inter_n INT = ISNULL(@intervalo_envio_min, @i_ant);
        DECLARE @disp_n UNIQUEIDENTIFIER =
            CASE WHEN @dispositivo_codigo IS NULL THEN @d_ant ELSE @disp_id END;   -- '' => NULL (quita el enlace)

        IF @nombre_n = @n_ant AND ISNULL(@fecha_n, '19000101') = ISNULL(@f_ant, '19000101') AND @inter_n = @i_ant
           AND ISNULL(@disp_n, '00000000-0000-0000-0000-000000000000') = ISNULL(@d_ant, '00000000-0000-0000-0000-000000000000')
        BEGIN
            COMMIT TRANSACTION;
            SELECT n.mac, n.nombre, n.fecha_instalacion, n.intervalo_envio_min, d.codigo AS dispositivo,
                   CAST(0 AS BIT) AS creado, CAST(0 AS BIT) AS cambio
            FROM dbo.Nodos n LEFT JOIN dbo.Dispositivos d ON d.dispositivo_id = n.dispositivo_id WHERE n.mac = @mac;
            RETURN;
        END

        DECLARE @d_ant_cod VARCHAR(50) = (SELECT codigo FROM dbo.Dispositivos WHERE dispositivo_id = @d_ant);
        DECLARE @d_nue_cod VARCHAR(50) = (SELECT codigo FROM dbo.Dispositivos WHERE dispositivo_id = @disp_n);

        UPDATE dbo.Nodos
        SET nombre = @nombre_n, fecha_instalacion = @fecha_n, intervalo_envio_min = @inter_n,
            dispositivo_id = @disp_n, actualizado_en = @ahora
        WHERE nodo_id = @nodo_id;

        DECLARE @antes NVARCHAR(MAX) = (SELECT @mac AS mac, @n_ant AS nombre, @f_ant AS fecha_instalacion,
                                               @i_ant AS intervalo_envio_min, @d_ant_cod AS dispositivo
                                        FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @despues NVARCHAR(MAX) = (SELECT @mac AS mac, @nombre_n AS nombre, @fecha_n AS fecha_instalacion,
                                                 @inter_n AS intervalo_envio_min, @d_nue_cod AS dispositivo
                                          FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'NODO_EDITAR', 'Nodos', @mac,
                                      @antes, @despues, @motivo, @ip_origen;
    END

    COMMIT TRANSACTION;

    SELECT n.mac, n.nombre, n.fecha_instalacion, n.intervalo_envio_min, d.codigo AS dispositivo,
           @creado AS creado, CAST(1 AS BIT) AS cambio
    FROM dbo.Nodos n LEFT JOIN dbo.Dispositivos d ON d.dispositivo_id = n.dispositivo_id WHERE n.mac = @mac;
END
GO
