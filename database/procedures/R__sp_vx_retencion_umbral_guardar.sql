SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_retencion_umbral_guardar.sql
-- Cambia el umbral de purga (ConfiguracionSistema.retencion_umbral_pct). Solo ADMINISTRADOR (50403).
--   @umbral_pct NULL = "nunca" (se guarda vacio); si no, entero 50..95 (50400).
--   @motivo obligatorio, 10 a 400 caracteres (50400).
-- Audita RETENCION_UMBRAL_CAMBIAR con antes y despues.
-- Devuelve 1 fila: umbral_pct (NULL = nunca), actualizado_en, actualizado_por.
-- Re-ejecutable. Requiere V016.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_retencion_umbral_guardar
    @umbral_pct INT           = NULL,
    @usuario_id UNIQUEIDENTIFIER,
    @motivo     NVARCHAR(400),
    @ip_origen  VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = N'retencion_umbral_pct';
    EXEC dbo.sp_vx_actor_admin_verificar @usuario_id, 'RETENCION_UMBRAL_CAMBIAR', 'ConfiguracionSistema', @id_texto, @ip_origen,
                                         @username OUTPUT, @contexto OUTPUT;

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF @umbral_pct IS NOT NULL AND @umbral_pct NOT BETWEEN 50 AND 95
        THROW 50400, N'El umbral debe estar entre 50 y 95, o ser "nunca".', 1;
    IF LEN(@motivo) < 10
        THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;

    BEGIN TRANSACTION;
    DECLARE @antes NVARCHAR(1000);
    SELECT @antes = valor FROM dbo.ConfiguracionSistema WITH (UPDLOCK, HOLDLOCK) WHERE clave = 'retencion_umbral_pct';
    IF @antes IS NULL
        THROW 50404, N'El ajuste no existe (falta aplicar V016).', 1;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @nuevo NVARCHAR(20) = CASE WHEN @umbral_pct IS NULL THEN N'' ELSE CAST(@umbral_pct AS NVARCHAR(20)) END;
    UPDATE dbo.ConfiguracionSistema
    SET valor = @nuevo, actualizado_en = @ahora, actualizado_por = @usuario_id
    WHERE clave = 'retencion_umbral_pct';

    DECLARE @a NVARCHAR(MAX) = (SELECT CASE WHEN @antes = N'' THEN NULL ELSE TRY_CAST(@antes AS INT) END AS umbral_pct FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @d NVARCHAR(MAX) = (SELECT @umbral_pct AS umbral_pct FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_planta_auditar @usuario_id, @username, @contexto, 'RETENCION_UMBRAL_CAMBIAR', 'ConfiguracionSistema', @id_texto,
                                  @a, @d, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @umbral_pct AS umbral_pct, @ahora AS actualizado_en, @username AS actualizado_por;
END
GO
