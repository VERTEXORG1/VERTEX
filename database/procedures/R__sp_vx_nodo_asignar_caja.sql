SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_nodo_asignar_caja.sql
-- Asigna un nodo (ESP32) a una caja ACTIVA (V012). Solo administrador (50403).
-- Un nodo gobierna una sola caja a la vez. Cierra la asignacion anterior y abre
-- la nueva (misma hora UTC, sin traslape).
--   - @motivo obligatorio (50400). Nodo o caja inexistente: 50404. [S2] Un nodo RECEPTOR_BANCO no se asigna a una caja (50400).
--   - Caja apagada: 50400 y el mensaje empieza por 'CAJA_APAGADA'.
--   - Si el nodo esta abierto en OTRA caja y @confirmar_traslado = 0: 50409 con
--     mensaje 'TRASLADO_REQUIERE_CONFIRMACION' (el backend responde 409).
--   - Si la caja destino ya tiene OTRO nodo y @confirmar_traslado = 0: 50409 con
--     mensaje 'REEMPLAZO_REQUIERE_CONFIRMACION'. Confirmado, el otro nodo se retira.
--   - Si el nodo ya esta abierto en esa caja no hace nada (cambio = 0).
-- Audita NODO_ASIGNAR_CAJA con antes/despues.
-- Devuelve: mac, caja, desde, cambio (0/1), trasladado (0/1), caja_anterior, nodo_reemplazado.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_nodo_asignar_caja
    @actor_id           UNIQUEIDENTIFIER,
    @mac                VARCHAR(17),
    @caja_codigo        VARCHAR(8),
    @motivo             NVARCHAR(300),
    @confirmar_traslado BIT = 0,
    @ip_origen          VARCHAR(45) = NULL,
    @desde              DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @mac         = UPPER(REPLACE(REPLACE(LTRIM(RTRIM(@mac)), ':', ''), '-', ''));
    SET @caja_codigo = UPPER(LTRIM(RTRIM(@caja_codigo)));
    SET @motivo      = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'NODO_ASIGNAR_CAJA', 'Nodos', @mac, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    DECLARE @nodo_id UNIQUEIDENTIFIER, @caja_id UNIQUEIDENTIFIER, @caja_activa BIT;
    DECLARE @tipo_nodo VARCHAR(14);
    SELECT @nodo_id = nodo_id, @tipo_nodo = tipo FROM dbo.Nodos WHERE mac = @mac;
    IF @nodo_id IS NULL
        THROW 50404, N'El nodo no esta registrado.', 1;
    IF @tipo_nodo = 'RECEPTOR_BANCO'
        THROW 50400, N'Un receptor de banco no gobierna una caja: vive en un lugar (Nodos.lugar_id).', 1;   -- [S2] V017
    SELECT @caja_id = caja_id, @caja_activa = activa FROM dbo.CajasInversores WHERE codigo = @caja_codigo;
    IF @caja_id IS NULL
        THROW 50404, N'La caja no existe.', 1;
    IF @caja_activa = 0
    BEGIN
        DECLARE @m1 NVARCHAR(300) = N'CAJA_APAGADA: la caja ' + @caja_codigo + N' esta apagada. Enciendala antes de asignarle un nodo.';
        THROW 50400, @m1, 1;
    END

    BEGIN TRANSACTION;

    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());   -- [S3] @desde opcional (NULL = ahora UTC)
    IF @desde > SYSUTCDATETIME() THROW 50400, N'@desde no puede ser futuro.', 1;
    DECLARE @ant_caja UNIQUEIDENTIFIER, @ant_codigo VARCHAR(8), @ant_desde DATETIME2(3);
    DECLARE @otro_mac VARCHAR(12);

    SELECT @ant_caja = a.caja_id, @ant_codigo = c.codigo, @ant_desde = a.desde
    FROM dbo.AsignacionNodoCaja a WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.CajasInversores c ON c.caja_id = a.caja_id
    WHERE a.nodo_id = @nodo_id AND a.hasta IS NULL;

    IF @ant_caja = @caja_id
    BEGIN
        COMMIT TRANSACTION;
        SELECT @mac AS mac, @caja_codigo AS caja, @ant_desde AS desde,
               CAST(0 AS BIT) AS cambio, CAST(0 AS BIT) AS trasladado,
               CAST(NULL AS VARCHAR(8)) AS caja_anterior, CAST(NULL AS VARCHAR(12)) AS nodo_reemplazado;
        RETURN;
    END

    IF @ant_caja IS NOT NULL AND @confirmar_traslado = 0
    BEGIN
        DECLARE @m2 NVARCHAR(400) = N'TRASLADO_REQUIERE_CONFIRMACION: el nodo ' + @mac + N' gobierna la caja '
            + @ant_codigo + N'. Confirme el traslado a ' + @caja_codigo + N'.';
        THROW 50409, @m2, 1;
    END

    SELECT @otro_mac = n.mac
    FROM dbo.AsignacionNodoCaja a WITH (UPDLOCK, HOLDLOCK)
    JOIN dbo.Nodos n ON n.nodo_id = a.nodo_id
    WHERE a.caja_id = @caja_id AND a.hasta IS NULL;

    IF @otro_mac IS NOT NULL AND @confirmar_traslado = 0
    BEGIN
        DECLARE @m3 NVARCHAR(400) = N'REEMPLAZO_REQUIERE_CONFIRMACION: la caja ' + @caja_codigo + N' ya tiene el nodo '
            + @otro_mac + N'. Confirme el reemplazo por ' + @mac + N'.';
        THROW 50409, @m3, 1;
    END

    -- [S3] @desde no solapa vigencias del nodo ni de la caja
    IF EXISTS (SELECT 1 FROM dbo.AsignacionNodoCaja WHERE (nodo_id = @nodo_id OR caja_id = @caja_id) AND ((hasta IS NULL AND desde > @ahora) OR hasta > @ahora))
        THROW 50400, N'@desde se solapa con una vigencia del nodo o de la caja.', 1;

    UPDATE dbo.AsignacionNodoCaja SET hasta = @ahora
    WHERE hasta IS NULL AND (nodo_id = @nodo_id OR caja_id = @caja_id);

    INSERT INTO dbo.AsignacionNodoCaja (nodo_id, caja_id, desde, motivo, usuario_id)
    VALUES (@nodo_id, @caja_id, @ahora, @motivo, @actor_id);

    UPDATE dbo.CajasInversores SET actualizada_en = @ahora WHERE caja_id IN (@caja_id, ISNULL(@ant_caja, @caja_id));

    DECLARE @antes NVARCHAR(MAX) = (SELECT @ant_codigo AS caja_del_nodo, @otro_mac AS nodo_de_la_caja_destino FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @mac AS mac, @caja_codigo AS caja, @ahora AS desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'NODO_ASIGNAR_CAJA', 'Nodos', @mac,
                                  @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @mac AS mac, @caja_codigo AS caja, @ahora AS desde,
           CAST(1 AS BIT) AS cambio,
           CAST(CASE WHEN @ant_caja IS NULL THEN 0 ELSE 1 END AS BIT) AS trasladado,
           @ant_codigo AS caja_anterior, @otro_mac AS nodo_reemplazado;
END
GO
