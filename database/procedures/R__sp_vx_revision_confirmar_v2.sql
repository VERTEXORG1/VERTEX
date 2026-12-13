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
-- R__sp_vx_revision_confirmar_v2.sql  (F07, esquema v2; version de R__sp_vx_revision_confirmar.sql)
-- ESCRITA, SIN APLICAR. «Confirmar revision»: apaga v2.Equipos.revisar_antes_uso (y revisar_desde) sin abrir una orden. Exige @nota (10+ caracteres).
-- Cierra la advertencia POSIBLE_SEDIMENTACION abierta del equipo en v2.CambiosEstado (CERRADO por el USUARIO). v2.Equipos ya no guarda revisar_cambio_id:
--   la advertencia se localiza por equipo_num + advertencia_valor_id (catalogo ADVERTENCIA / POSIBLE_SEDIMENTACION) + estado <> CERRADO.
-- CAMBIO DE FIRMA: @equipo_id UNIQUEIDENTIFIER -> @equipo_num SMALLINT. Devuelve: equipo_num (antes equipo_id), codigo, revisar_antes_uso, cambio_cerrado.
-- Errores: 50400, 50403, 50404 (equipo), 50409 (marca ya apagada). Roles como paro_clasificar. Audita REVISION_CONFIRMAR.
-- Requiere R__sp_vx_actor_auditar_v2.sql. REVERSA: DROP PROCEDURE dbo.sp_vx_revision_confirmar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_revision_confirmar_v2
    @actor_id   UNIQUEIDENTIFIER,
    @equipo_num SMALLINT,
    @nota       NVARCHAR(500),
    @ip_origen  VARCHAR(45) = NULL,
    @instante   DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @nota = LTRIM(RTRIM(@nota));
    DECLARE @id_texto NVARCHAR(100) = CAST(@equipo_num AS NVARCHAR(100)), @username NVARCHAR(200), @contexto VARCHAR(20);
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, 'ADMINISTRADOR,ING_MANTENIMIENTO,TECNICO,TECNICO_ELECTRICO,TECNICO_MECANICO,DIRECTOR_PRODUCCION',
                                      'REVISION_CONFIRMAR', 'Equipos', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT;
    IF @nota IS NULL OR LEN(@nota) < 10
        THROW 50400, N'Escribe la nota de la revision (minimo 10 caracteres).', 1;

    BEGIN TRANSACTION;
    DECLARE @marca BIT, @codigo VARCHAR(30), @desde DATETIME2(0);
    SELECT @marca = revisar_antes_uso, @codigo = codigo, @desde = revisar_desde
    FROM v2.Equipos WITH (UPDLOCK, HOLDLOCK) WHERE equipo_num = @equipo_num;
    IF @codigo IS NULL THROW 50404, N'El equipo no existe.', 1;
    IF @marca = 0 THROW 50409, N'El equipo no esta marcado para revisar.', 1;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    UPDATE v2.Equipos SET revisar_antes_uso = 0, revisar_desde = NULL WHERE equipo_num = @equipo_num;

    DECLARE @a_sed SMALLINT = (SELECT catalogo_id FROM v2.Catalogos WHERE catalogo = 'ADVERTENCIA' AND codigo = 'POSIBLE_SEDIMENTACION');
    UPDATE v2.CambiosEstado SET estado = 'CERRADO', cerrado_por = 'USUARIO', cerrado_en = @ahora, nota = ISNULL(nota, LEFT(@nota, 500))
    WHERE equipo_num = @equipo_num AND tipo = 'ADVERTENCIA' AND advertencia_valor_id = @a_sed AND estado <> 'CERRADO';
    DECLARE @cerrado BIT = CASE WHEN @@ROWCOUNT > 0 THEN 1 ELSE 0 END;

    DECLARE @antes NVARCHAR(MAX) = (SELECT CAST(1 AS BIT) AS revisar_antes_uso, @desde AS revisar_desde FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @despues NVARCHAR(MAX) = (SELECT CAST(0 AS BIT) AS revisar_antes_uso FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(@codigo, N': ', @nota), 300);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'REVISION_CONFIRMAR', 'Equipos', @id_texto, @antes, @despues, @motivo, @ip_origen;
    COMMIT TRANSACTION;

    SELECT @equipo_num AS equipo_num, @codigo AS codigo, CAST(0 AS BIT) AS revisar_antes_uso, @cerrado AS cambio_cerrado;
END
GO
