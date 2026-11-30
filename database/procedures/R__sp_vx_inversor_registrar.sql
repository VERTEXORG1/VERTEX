SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_inversor_registrar.sql
-- Registra un inversor (modelo + serie) o, si la serie ya existe, edita su
-- modelo y perfil (V012). Solo administrador (50403). @motivo obligatorio (50400).
--   - @serie y @modelo obligatorios (50400). La serie se guarda en mayusculas.
--   - @perfil_codigo: codigo de PerfilesRegistros (50404 si no existe). Si es NULL:
--     al registrar se usa el perfil cuyo modelo_inversor coincide con @modelo
--     (o NULL si no hay); al editar se conserva el actual.
--   - Si nada cambia: cambio = 0 y no escribe Auditoria.
-- Audita INVERSOR_REGISTRAR o INVERSOR_EDITAR con antes/despues.
-- Devuelve: serie, modelo, perfil, creado (0/1), cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_inversor_registrar
    @actor_id      UNIQUEIDENTIFIER,
    @modelo        NVARCHAR(100),
    @serie         VARCHAR(50),
    @perfil_codigo VARCHAR(30) = NULL,
    @motivo        NVARCHAR(300),
    @ip_origen     VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @serie  = UPPER(NULLIF(LTRIM(RTRIM(@serie)), ''));
    SET @modelo = NULLIF(LTRIM(RTRIM(@modelo)), N'');
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'INVERSOR_REGISTRAR', 'Inversores', @serie, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;
    IF @serie IS NULL OR @modelo IS NULL
        THROW 50400, N'El modelo y la serie del inversor son obligatorios.', 1;

    DECLARE @perfil_id UNIQUEIDENTIFIER = NULL;
    IF @perfil_codigo IS NOT NULL AND LTRIM(RTRIM(@perfil_codigo)) <> ''
    BEGIN
        SELECT @perfil_id = perfil_id FROM dbo.PerfilesRegistros WHERE codigo = UPPER(LTRIM(RTRIM(@perfil_codigo)));
        IF @perfil_id IS NULL
            THROW 50404, N'El perfil de registros no existe.', 1;
    END

    BEGIN TRANSACTION;

    DECLARE @inversor_id UNIQUEIDENTIFIER, @m_ant NVARCHAR(100), @p_ant UNIQUEIDENTIFIER;
    SELECT @inversor_id = inversor_id, @m_ant = modelo, @p_ant = perfil_id
    FROM dbo.Inversores WITH (UPDLOCK, HOLDLOCK) WHERE serie = @serie;

    DECLARE @creado BIT = 0;

    IF @inversor_id IS NULL
    BEGIN
        SET @creado = 1;
        IF @perfil_id IS NULL AND @perfil_codigo IS NULL
            SELECT TOP 1 @perfil_id = perfil_id FROM dbo.PerfilesRegistros WHERE modelo_inversor = @modelo;

        INSERT INTO dbo.Inversores (modelo, serie, perfil_id) VALUES (@modelo, @serie, @perfil_id);

        DECLARE @despues_n NVARCHAR(MAX) = (SELECT @serie AS serie, @modelo AS modelo,
                                                   (SELECT codigo FROM dbo.PerfilesRegistros WHERE perfil_id = @perfil_id) AS perfil
                                            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'INVERSOR_REGISTRAR', 'Inversores', @serie,
                                      NULL, @despues_n, @motivo, @ip_origen;
    END
    ELSE
    BEGIN
        DECLARE @p_nue UNIQUEIDENTIFIER = CASE WHEN @perfil_codigo IS NULL THEN @p_ant ELSE @perfil_id END;   -- '' quita el perfil
        IF @m_ant = @modelo AND ISNULL(@p_nue, '00000000-0000-0000-0000-000000000000') = ISNULL(@p_ant, '00000000-0000-0000-0000-000000000000')
        BEGIN
            COMMIT TRANSACTION;
            SELECT i.serie, i.modelo, p.codigo AS perfil, CAST(0 AS BIT) AS creado, CAST(0 AS BIT) AS cambio
            FROM dbo.Inversores i LEFT JOIN dbo.PerfilesRegistros p ON p.perfil_id = i.perfil_id WHERE i.serie = @serie;
            RETURN;
        END

        UPDATE dbo.Inversores SET modelo = @modelo, perfil_id = @p_nue WHERE inversor_id = @inversor_id;

        DECLARE @antes NVARCHAR(MAX) = (SELECT @serie AS serie, @m_ant AS modelo,
                                               (SELECT codigo FROM dbo.PerfilesRegistros WHERE perfil_id = @p_ant) AS perfil
                                        FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        DECLARE @despues NVARCHAR(MAX) = (SELECT @serie AS serie, @modelo AS modelo,
                                                 (SELECT codigo FROM dbo.PerfilesRegistros WHERE perfil_id = @p_nue) AS perfil
                                          FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'INVERSOR_EDITAR', 'Inversores', @serie,
                                      @antes, @despues, @motivo, @ip_origen;
    END

    COMMIT TRANSACTION;

    SELECT i.serie, i.modelo, p.codigo AS perfil, @creado AS creado, CAST(1 AS BIT) AS cambio
    FROM dbo.Inversores i LEFT JOIN dbo.PerfilesRegistros p ON p.perfil_id = i.perfil_id WHERE i.serie = @serie;
END
GO
