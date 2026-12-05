SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_componente_guardar.sql  (F07 · S2 · V018)
-- Alta o edicion de una pieza (Componentes) y su instalacion en un equipo (EquipoComponenteHistorial). Solo administrador (50403).
--   - Identificacion: @componente_id (edita esa pieza, 50404 si no existe); si no, (@tipo_componente_codigo, @serie) busca la
--     pieza o la crea. Al crear: @tipo_componente_codigo obligatorio (50404 si no existe); @serie es obligatoria si el tipo es serializado.
--   - @estado: ACTIVO o BAJA (una pieza de baja se retira de su equipo).
--   - @equipo_codigo instala la pieza en ese equipo desde @desde (NULL = ahora UTC): cierra la instalacion vigente de la pieza
--     (otro equipo) y abre la nueva; @equipo_codigo = '' la retira. @intervencion_id liga la instalacion a una orden (opcional).
--   - @motivo obligatorio (50400). Nada cambia: cambio = 0. Audita COMPONENTE_GUARDAR.
-- Devuelve: componente_id, tipo, serie, descripcion, estado, equipo (instalacion vigente), creado (0/1), cambio (0/1).
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_componente_guardar
    @actor_id             UNIQUEIDENTIFIER,
    @tipo_componente_codigo VARCHAR(30)  = NULL,
    @serie                VARCHAR(50)    = NULL,
    @componente_id        INT            = NULL,
    @descripcion          NVARCHAR(200)  = NULL,
    @estado               VARCHAR(6)     = NULL,
    @equipo_codigo        VARCHAR(30)    = NULL,
    @desde                DATETIME2(3)   = NULL,
    @intervencion_id      UNIQUEIDENTIFIER = NULL,
    @motivo               NVARCHAR(300),
    @ip_origen            VARCHAR(45)    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @tipo_componente_codigo = UPPER(NULLIF(LTRIM(RTRIM(@tipo_componente_codigo)), ''));
    SET @serie = NULLIF(LTRIM(RTRIM(@serie)), '');
    SET @estado = UPPER(NULLIF(LTRIM(RTRIM(@estado)), ''));
    SET @motivo = NULLIF(LTRIM(RTRIM(@motivo)), N'');

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @clave NVARCHAR(100) = ISNULL(CAST(@componente_id AS NVARCHAR(20)), CONCAT(@tipo_componente_codigo, N'/', @serie));
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'COMPONENTE_GUARDAR', 'Componentes', @clave, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    IF @motivo IS NULL THROW 50400, N'El motivo es obligatorio.', 1;
    IF @estado IS NOT NULL AND @estado NOT IN ('ACTIVO', 'BAJA') THROW 50400, N'El estado debe ser ACTIVO o BAJA.', 1;

    DECLARE @tipo_id SMALLINT = NULL, @serializado BIT = 0;
    IF @tipo_componente_codigo IS NOT NULL
    BEGIN
        SELECT @tipo_id = tipo_componente_id, @serializado = es_serializado FROM dbo.TiposComponente WHERE codigo = @tipo_componente_codigo;
        IF @tipo_id IS NULL THROW 50404, N'El tipo de componente no existe.', 1;
    END

    DECLARE @equipo_id UNIQUEIDENTIFIER = NULL, @retirar BIT = 0;
    IF @equipo_codigo IS NOT NULL
    BEGIN
        IF LTRIM(RTRIM(@equipo_codigo)) = '' SET @retirar = 1;
        ELSE
        BEGIN
            SELECT @equipo_id = equipo_id FROM dbo.Equipos WHERE codigo = UPPER(LTRIM(RTRIM(@equipo_codigo)));
            IF @equipo_id IS NULL THROW 50404, N'El equipo no existe.', 1;
        END
    END

    BEGIN TRANSACTION;

    DECLARE @id INT = @componente_id, @creado BIT = 0, @antes NVARCHAR(MAX), @despues NVARCHAR(MAX);
    IF @id IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.Componentes WITH (UPDLOCK, HOLDLOCK) WHERE componente_id = @id) THROW 50404, N'El componente no existe.', 1;
    END
    ELSE IF @tipo_id IS NOT NULL AND @serie IS NOT NULL
        SELECT @id = componente_id FROM dbo.Componentes WITH (UPDLOCK, HOLDLOCK) WHERE tipo_componente_id = @tipo_id AND serie = @serie;

    IF @id IS NULL
    BEGIN
        IF @tipo_id IS NULL THROW 50400, N'El tipo de componente es obligatorio al crear una pieza.', 1;
        IF @serializado = 1 AND @serie IS NULL THROW 50400, N'Este tipo de componente es serializado: indique la serie.', 1;
        SET @creado = 1;
        DECLARE @nuevo TABLE (id INT);
        INSERT INTO dbo.Componentes (tipo_componente_id, serie) OUTPUT inserted.componente_id INTO @nuevo VALUES (@tipo_id, @serie);
        SELECT @id = id FROM @nuevo;
    END
    ELSE
        SET @antes = (SELECT serie, descripcion, estado, (SELECT TOP (1) h.equipo_id FROM dbo.EquipoComponenteHistorial h WHERE h.componente_id = c.componente_id AND h.hasta IS NULL) AS equipo_id
                      FROM dbo.Componentes c WHERE componente_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);

    UPDATE dbo.Componentes SET descripcion = ISNULL(@descripcion, descripcion), estado = ISNULL(@estado, estado), serie = ISNULL(@serie, serie)
    WHERE componente_id = @id;

    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());
    IF @equipo_id IS NOT NULL
    BEGIN
        IF (SELECT estado FROM dbo.Componentes WHERE componente_id = @id) = 'BAJA' THROW 50400, N'Una pieza de baja no se puede instalar.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.EquipoComponenteHistorial WHERE componente_id = @id AND equipo_id = @equipo_id AND hasta IS NULL)
        BEGIN
            UPDATE dbo.EquipoComponenteHistorial SET hasta = @ahora WHERE componente_id = @id AND hasta IS NULL;
            INSERT INTO dbo.EquipoComponenteHistorial (equipo_id, componente_id, desde, motivo, intervencion_id)
            VALUES (@equipo_id, @id, @ahora, @motivo, @intervencion_id);
        END
    END
    ELSE IF @retirar = 1 OR (SELECT estado FROM dbo.Componentes WHERE componente_id = @id) = 'BAJA'
        UPDATE dbo.EquipoComponenteHistorial SET hasta = @ahora WHERE componente_id = @id AND hasta IS NULL;

    SET @despues = (SELECT serie, descripcion, estado, (SELECT TOP (1) h.equipo_id FROM dbo.EquipoComponenteHistorial h WHERE h.componente_id = c.componente_id AND h.hasta IS NULL) AS equipo_id
                    FROM dbo.Componentes c WHERE componente_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @cambio BIT = CASE WHEN @creado = 1 OR @antes <> @despues THEN 1 ELSE 0 END;
    IF @cambio = 1
        EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'COMPONENTE_GUARDAR', 'Componentes', @clave,
                                      @antes, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT c.componente_id, t.codigo AS tipo, c.serie, c.descripcion, c.estado,
           (SELECT TOP (1) e.codigo FROM dbo.EquipoComponenteHistorial h JOIN dbo.Equipos e ON e.equipo_id = h.equipo_id
            WHERE h.componente_id = c.componente_id AND h.hasta IS NULL) AS equipo,
           @creado AS creado, @cambio AS cambio
    FROM dbo.Componentes c JOIN dbo.TiposComponente t ON t.tipo_componente_id = c.tipo_componente_id WHERE c.componente_id = @id;
END
GO
