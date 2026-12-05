SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_revision_confirmar.sql  (F07 / S2, V025, C3-30)
-- «Confirmar revision»: apaga Equipos.revisar_antes_uso sin abrir una orden. Exige @nota (10+ caracteres).
-- Cierra ademas la advertencia de CambiosEstado que encendio la marca (estado CERRADO por el USUARIO), para que pueda
-- registrarse otra. Equipo inexistente 50404; marca apagada 50409. Audita REVISION_CONFIRMAR.
-- Devuelve: equipo_id, codigo, revisar_antes_uso, cambio_cerrado.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_revision_confirmar
    @actor_id  UNIQUEIDENTIFIER,
    @equipo_id UNIQUEIDENTIFIER,
    @nota      NVARCHAR(500),
    @ip_origen VARCHAR(45) = NULL,
    @instante  DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @nota = LTRIM(RTRIM(@nota));
    DECLARE @id_texto NVARCHAR(100) = CAST(@equipo_id AS NVARCHAR(100)), @username NVARCHAR(50), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_mantenimiento_verificar @actor_id, 'REVISION_CONFIRMAR', 'Equipos', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @nota IS NULL OR LEN(@nota) < 10
        THROW 50400, N'Escribe la nota de la revision (minimo 10 caracteres).', 1;

    BEGIN TRANSACTION;
    DECLARE @marca BIT, @cambio UNIQUEIDENTIFIER, @codigo VARCHAR(30), @desde DATETIME2(0);
    SELECT @marca = revisar_antes_uso, @cambio = revisar_cambio_id, @codigo = codigo, @desde = revisar_desde
    FROM dbo.Equipos WITH (UPDLOCK, HOLDLOCK) WHERE equipo_id = @equipo_id;
    IF @codigo IS NULL THROW 50404, N'El equipo no existe.', 1;
    IF @marca = 0 THROW 50409, N'El equipo no esta marcado para revisar.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    UPDATE dbo.Equipos SET revisar_antes_uso = 0, revisar_cambio_id = NULL, revisar_desde = NULL WHERE equipo_id = @equipo_id;
    DECLARE @cerrado BIT = 0;
    IF @cambio IS NOT NULL
    BEGIN
        UPDATE dbo.CambiosEstado SET estado = 'CERRADO', cerrado_por = 'USUARIO', cerrado_en = @ahora, nota = ISNULL(nota, LEFT(@nota, 500))
        WHERE cambio_id = @cambio AND estado <> 'CERRADO';
        SET @cerrado = CASE WHEN @@ROWCOUNT > 0 THEN 1 ELSE 0 END;
    END
    DECLARE @antes NVARCHAR(MAX) = (SELECT CAST(1 AS BIT) AS revisar_antes_uso, @desde AS revisar_desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @despues NVARCHAR(MAX) = (SELECT CAST(0 AS BIT) AS revisar_antes_uso FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(@codigo, N': ', @nota), 300);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'REVISION_CONFIRMAR', 'Equipos', @id_texto, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @equipo_id AS equipo_id, @codigo AS codigo, CAST(0 AS BIT) AS revisar_antes_uso, @cerrado AS cambio_cerrado;
END
GO
