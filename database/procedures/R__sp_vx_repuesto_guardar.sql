SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_repuesto_guardar.sql  (F07 / S2, V025)
-- Crea o edita un repuesto del catalogo (sin precio: los precios van en PreciosRepuesto, V028).
--   @repuesto_id (edita) o @codigo (busca; si no existe, crea con @nombre obligatorio). @tipo_componente = codigo de
--   TiposComponente; @unidad (UND, M, KG...); @tipo_equipo_id (numero de TiposEquipo); @perfil_id; @codigo_sap; @activo 1/0.
--   NULL = sin cambio al editar. Solo ADMINISTRADOR (50403). Audita REPUESTO_GUARDAR. Devuelve la fila y `creado`.
-- @motivo (opcional, ultimo parametro; mejoras 16/21): lo que escribio la persona viaja a Auditoria.motivo; sin el, el texto automatico de siempre.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_repuesto_guardar
    @actor_id        UNIQUEIDENTIFIER,
    @codigo          VARCHAR(30) = NULL,
    @repuesto_id     INT = NULL,
    @nombre          NVARCHAR(150) = NULL,
    @tipo_componente VARCHAR(30) = NULL,
    @unidad          VARCHAR(6) = NULL,
    @tipo_equipo_id  SMALLINT = NULL,
    @perfil_id       UNIQUEIDENTIFIER = NULL,
    @codigo_sap      VARCHAR(20) = NULL,
    @activo          BIT = NULL,
    @ip_origen       VARCHAR(45) = NULL,
    @motivo          NVARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    SET @codigo = UPPER(NULLIF(LTRIM(RTRIM(@codigo)), ''));
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    DECLARE @id_texto NVARCHAR(100) = ISNULL(@codigo, CAST(@repuesto_id AS NVARCHAR(100))), @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'REPUESTO_GUARDAR', 'Repuestos', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @codigo IS NOT NULL AND (@codigo LIKE '%[^A-Z0-9_-]%' OR LEN(@codigo) > 30)
        THROW 50400, N'El codigo lleva solo mayusculas, digitos, guion y guion bajo.', 1;
    DECLARE @comp SMALLINT;
    IF @tipo_componente IS NOT NULL
    BEGIN
        SELECT @comp = tipo_componente_id FROM dbo.TiposComponente WHERE codigo = UPPER(@tipo_componente);
        IF @comp IS NULL THROW 50400, N'El tipo de componente no existe.', 1;
    END
    IF @tipo_equipo_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.TiposEquipo WHERE tipo_equipo_num = @tipo_equipo_id)
        THROW 50400, N'El tipo de equipo no existe.', 1;
    IF @perfil_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.PerfilesEquipo WHERE perfil_id = @perfil_id)
        THROW 50400, N'El perfil no existe.', 1;

    BEGIN TRANSACTION;
    DECLARE @id INT = @repuesto_id, @creado BIT = 0, @antes NVARCHAR(MAX);
    IF @id IS NULL AND @codigo IS NOT NULL
        SELECT @id = repuesto_id FROM dbo.Repuestos WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @codigo;
    IF @id IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Repuestos WHERE repuesto_id = @id) THROW 50404, N'El repuesto no existe.', 1;
        IF @codigo IS NOT NULL AND @codigo <> (SELECT codigo FROM dbo.Repuestos WHERE repuesto_id = @id)
            THROW 50400, N'El codigo de un repuesto no se cambia.', 1;
        SET @antes = (SELECT codigo, nombre, tipo_componente_id, unidad, tipo_equipo_id, perfil_id, codigo_sap, activo FROM dbo.Repuestos WHERE repuesto_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        UPDATE dbo.Repuestos SET nombre = ISNULL(@nombre, nombre), tipo_componente_id = ISNULL(@comp, tipo_componente_id), unidad = ISNULL(@unidad, unidad),
               tipo_equipo_id = ISNULL(@tipo_equipo_id, tipo_equipo_id), perfil_id = ISNULL(@perfil_id, perfil_id),
               codigo_sap = ISNULL(@codigo_sap, codigo_sap), activo = ISNULL(@activo, activo) WHERE repuesto_id = @id;
    END
    ELSE
    BEGIN
        IF @codigo IS NULL OR @nombre IS NULL THROW 50400, N'Para crear un repuesto indica codigo y nombre.', 1;
        INSERT INTO dbo.Repuestos (codigo, nombre, tipo_componente_id, unidad, tipo_equipo_id, perfil_id, codigo_sap, activo)
        VALUES (@codigo, @nombre, @comp, ISNULL(@unidad, 'UND'), @tipo_equipo_id, @perfil_id, @codigo_sap, ISNULL(@activo, 1));
        SET @id = SCOPE_IDENTITY(); SET @creado = 1;
    END
    DECLARE @despues NVARCHAR(MAX) = (SELECT codigo, nombre, tipo_componente_id, unidad, tipo_equipo_id, perfil_id, codigo_sap, activo FROM dbo.Repuestos WHERE repuesto_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cod VARCHAR(30) = (SELECT codigo FROM dbo.Repuestos WHERE repuesto_id = @id);
    SET @motivo = ISNULL(@motivo, @cod);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'REPUESTO_GUARDAR', 'Repuestos', @cod, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT r.*, @creado AS creado FROM dbo.Repuestos r WHERE r.repuesto_id = @id;
END
GO
