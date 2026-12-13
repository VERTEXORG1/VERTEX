SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF DB_NAME() <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'Solo se aplica en VERTEX_V2.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- ============================================================
-- R__sp_vx_caja_activar_v2.sql  (F07, esquema v2; version de R__sp_vx_caja_activar.sql)
-- ESCRITA, SIN APLICAR. Enciende una caja. Solo ADMINISTRADOR (50403). @motivo obligatorio (50400); caja inexistente 50404; codigo repetido en varios sistemas 50409 (nuevo; el codigo es unico solo por sistema).
-- Si ya esta activa no hace nada (cambio = 0). @desde = inicio real (NULL = ahora UTC; no futuro, 50400). Audita CAJA_ACTIVAR (entidad Cajas) con antes/despues.
-- CAMBIOS: v2.Cajas NO tiene activada_en ni actualizada_en: el instante de activacion (@desde) viaja en valor_nuevo de v2.Auditoria; la salida activada_en = ese instante si hubo cambio; si no, la ultima activacion
--   auditada o, a falta de ella, instalada_en. Firma sin cambios (la caja se busca por codigo, no por guid). Salida: caja, activa, cambio, activada_en (+ caja_num al final).
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_caja_activar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_caja_activar_v2
    @actor_id    UNIQUEIDENTIFIER,
    @caja_codigo VARCHAR(8),
    @motivo      NVARCHAR(300),
    @ip_origen   VARCHAR(45) = NULL,
    @desde       DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @caja_codigo = UPPER(LTRIM(RTRIM(@caja_codigo)));
    SET @motivo      = NULLIF(LTRIM(RTRIM(@motivo)), N'');
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR', 'CAJA_ACTIVAR', 'Cajas', @caja_codigo, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @motivo IS NULL
        THROW 50400, N'El motivo es obligatorio.', 1;

    BEGIN TRANSACTION;
    DECLARE @n INT = (SELECT COUNT(*) FROM v2.Cajas WITH (UPDLOCK, HOLDLOCK) WHERE codigo = @caja_codigo);
    IF @n = 0 THROW 50404, N'La caja no existe.', 1;
    IF @n > 1 THROW 50409, N'El codigo de caja esta repetido en varios sistemas.', 1;
    DECLARE @caja_num SMALLINT, @activa BIT, @instalada DATETIME2(3);
    SELECT @caja_num = caja_num, @activa = activa, @instalada = instalada_en FROM v2.Cajas WHERE codigo = @caja_codigo;

    IF @activa = 1
    BEGIN
        DECLARE @ultima DATETIME2(3) = (SELECT TOP (1) fecha FROM v2.Auditoria
                                        WHERE accion = 'CAJA_ACTIVAR' AND entidad = 'Cajas' AND entidad_id = @caja_codigo AND resultado = 'EXITO'
                                        ORDER BY fecha DESC);
        COMMIT TRANSACTION;
        SELECT @caja_codigo AS caja, CAST(1 AS BIT) AS activa, CAST(0 AS BIT) AS cambio, ISNULL(@ultima, @instalada) AS activada_en, @caja_num AS caja_num;
        RETURN;
    END

    DECLARE @ahora DATETIME2(3) = ISNULL(@desde, SYSUTCDATETIME());
    IF @desde > SYSUTCDATETIME() THROW 50400, N'@desde no puede ser futuro.', 1;
    UPDATE v2.Cajas SET activa = 1 WHERE caja_num = @caja_num;

    DECLARE @antes NVARCHAR(MAX) = (SELECT @caja_codigo AS caja, CAST(0 AS BIT) AS activa FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @despues NVARCHAR(MAX) = (SELECT @caja_codigo AS caja, CAST(1 AS BIT) AS activa, @ahora AS activada_en FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'CAJA_ACTIVAR', 'Cajas', @caja_codigo, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;
    SELECT @caja_codigo AS caja, CAST(1 AS BIT) AS activa, CAST(1 AS BIT) AS cambio, @ahora AS activada_en, @caja_num AS caja_num;
END
GO

SET NOEXEC OFF;
GO
