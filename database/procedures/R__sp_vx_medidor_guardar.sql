SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_medidor_guardar.sql  (F07 / S2 etapa 3, V028)
-- Crea o edita un medidor de energia (contador de LINEA, AREA o PLANTA). Solo ADMINISTRADOR (50403).
--   @medidor_id NULL = crear; con valor = editar ese medidor (50404 si no existe).
--   @planta_id  NULL = la de la linea/area o la unica planta. @codigo (unico por planta, 50409 si se repite).
--   @alcance 'LINEA' (exige linea: @linea_id o @linea = numero de linea), 'AREA' (exige @area_id) o 'PLANTA'.
--   @activo 1/0 (un medidor no se borra: se desactiva). @motivo obligatorio (10 a 300 caracteres, 50400).
-- Audita MEDIDOR_GUARDAR con antes y despues. Devuelve 1 fila: medidor_id, planta_id, codigo, alcance, linea_id, area_id, activo.
-- Re-ejecutable. Requiere V028.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_medidor_guardar
    @actor_id   UNIQUEIDENTIFIER,
    @codigo     VARCHAR(20),
    @alcance    VARCHAR(6),
    @motivo     NVARCHAR(300),
    @medidor_id INT = NULL,
    @planta_id  UNIQUEIDENTIFIER = NULL,
    @linea_id   UNIQUEIDENTIFIER = NULL,
    @linea      INT = NULL,
    @area_id    UNIQUEIDENTIFIER = NULL,
    @activo     BIT = 1,
    @ip_origen  VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = ISNULL(@codigo, N'');
    EXEC dbo.sp_vx_actor_admin_verificar @actor_id, 'MEDIDOR_GUARDAR', 'MedidoresEnergia', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;

    SET @codigo = UPPER(LTRIM(RTRIM(ISNULL(@codigo, ''))));
    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF @codigo = '' OR @alcance IS NULL OR @alcance NOT IN ('LINEA', 'AREA', 'PLANTA')
        THROW 50400, N'Indica el codigo y el alcance (LINEA, AREA o PLANTA) del medidor.', 1;
    IF LEN(@motivo) < 10 THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;
    SET @activo = ISNULL(@activo, 1);

    IF @alcance = 'LINEA' AND @linea_id IS NULL AND @linea IS NOT NULL
        SELECT TOP (1) @linea_id = l.linea_id FROM dbo.Lineas l JOIN dbo.Plantas p ON p.planta_id = l.planta_id
        WHERE l.numero = @linea AND (@planta_id IS NULL OR l.planta_id = @planta_id) ORDER BY p.planta_num;
    IF @alcance = 'LINEA' AND (@linea_id IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Lineas WHERE linea_id = @linea_id))
        THROW 50400, N'Un medidor de linea necesita una linea que exista.', 1;
    IF @alcance = 'AREA' AND (@area_id IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Areas WHERE area_id = @area_id))
        THROW 50400, N'Un medidor de area necesita un area que exista.', 1;
    IF @alcance <> 'LINEA' SET @linea_id = NULL;
    IF @alcance <> 'AREA'  SET @area_id = NULL;
    IF @planta_id IS NULL
        SET @planta_id = COALESCE((SELECT planta_id FROM dbo.Lineas WHERE linea_id = @linea_id), (SELECT planta_id FROM dbo.Areas WHERE area_id = @area_id),
                                  CASE WHEN (SELECT COUNT(*) FROM dbo.Plantas) = 1 THEN (SELECT planta_id FROM dbo.Plantas) END);
    IF @planta_id IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Plantas WHERE planta_id = @planta_id)
        THROW 50400, N'Indica la planta del medidor.', 1;

    BEGIN TRANSACTION;
    DECLARE @antes NVARCHAR(MAX) = NULL;
    IF @medidor_id IS NOT NULL
    BEGIN
        SELECT @antes = (SELECT m.codigo, m.alcance, m.linea_id, m.area_id, m.activo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES)
        FROM dbo.MedidoresEnergia m WITH (UPDLOCK, HOLDLOCK) WHERE m.medidor_id = @medidor_id;
        IF @antes IS NULL THROW 50404, N'El medidor no existe.', 1;
    END
    IF EXISTS (SELECT 1 FROM dbo.MedidoresEnergia WHERE planta_id = @planta_id AND codigo = @codigo AND medidor_id <> ISNULL(@medidor_id, -1))
        THROW 50409, N'Ya hay un medidor con ese codigo en la planta.', 1;

    IF @medidor_id IS NULL
    BEGIN
        INSERT INTO dbo.MedidoresEnergia (planta_id, codigo, alcance, linea_id, area_id, activo) VALUES (@planta_id, @codigo, @alcance, @linea_id, @area_id, @activo);
        SET @medidor_id = SCOPE_IDENTITY();
    END
    ELSE
        UPDATE dbo.MedidoresEnergia SET planta_id = @planta_id, codigo = @codigo, alcance = @alcance, linea_id = @linea_id, area_id = @area_id, activo = @activo
        WHERE medidor_id = @medidor_id;

    DECLARE @nuevo NVARCHAR(MAX) = (SELECT @codigo AS codigo, @alcance AS alcance, @linea_id AS linea_id, @area_id AS area_id, @activo AS activo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    SET @id_texto = @codigo;
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'MEDIDOR_GUARDAR', 'MedidoresEnergia', @id_texto, @antes, @nuevo, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT medidor_id, planta_id, codigo, alcance, linea_id, area_id, activo FROM dbo.MedidoresEnergia WHERE medidor_id = @medidor_id;
END
GO
