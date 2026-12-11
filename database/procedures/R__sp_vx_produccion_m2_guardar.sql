SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_produccion_m2_guardar.sql
-- Guarda los m2 de primera, segunda y rotura de un tramo (V015). Se escriben una
-- sola vez (ProduccionTramoM2 solo admite INSERT): si ya estan, 50409; solo el
-- administrador los corrige (puerta del administrador, etapa posterior).
-- Solo tramos cerrados (02/12/2026): con el tramo abierto, 50409; los m2 se graban al
-- pausar o cerrar el lote (sp_vx_produccion_lote_accion con m2). Valores >= 0; nota de 10 a 500 caracteres. La clave la pide el backend.
-- Solo ADMINISTRADOR o DIRECTOR_PRODUCCION (50403). Tramo inexistente: 50404.
-- Audita PROD_M2_GUARDAR. Devuelve la fila guardada.
-- [V044] La calidad TERCERA no existe: @m2_tercera > 0 se rechaza (50400); NULL o 0 se aceptan y la columna queda sin uso.
-- [S2] (V026, C3-6) Parametro opcional @m2_tercera al final (calidad TERCERA, NULL = no se midio; >= 0 si llega);
--      el resultado agrega m2_tercera al final.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_m2_guardar
    @actor_id   UNIQUEIDENTIFIER,
    @tramo_id   INT,
    @m2_primera DECIMAL(12, 2),
    @m2_segunda DECIMAL(12, 2),
    @m2_rotura  DECIMAL(12, 2),
    @nota       NVARCHAR(500),
    @ip_origen  VARCHAR(45) = NULL,
    @m2_tercera DECIMAL(12, 2) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @nota = LTRIM(RTRIM(@nota));
    DECLARE @username NVARCHAR(50), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CAST(@tramo_id AS NVARCHAR(100));
    EXEC dbo.sp_vx_actor_produccion_verificar @actor_id, 'PROD_M2_GUARDAR', 'ProduccionTramos', @id_texto, @ip_origen,
                                              @username OUTPUT, @contexto OUTPUT;

    IF @m2_primera IS NULL OR @m2_segunda IS NULL OR @m2_rotura IS NULL
       OR @m2_primera < 0 OR @m2_segunda < 0 OR @m2_rotura < 0 OR @m2_tercera < 0
        THROW 50400, N'Digita los tres valores (cero o mas).', 1;
    IF @m2_tercera > 0
        THROW 50400, N'La calidad tercera no existe: solo primera, segunda y rotura.', 1;   -- [V044] 0 o NULL se aceptan (columna sin uso)
    IF @nota IS NULL OR LEN(@nota) < 10
        THROW 50400, N'La nota es obligatoria (minimo 10 caracteres).', 1;

    BEGIN TRANSACTION;

    DECLARE @lote VARCHAR(20), @numero SMALLINT, @cierre DATETIME2(3);
    SELECT @lote = l.codigo, @numero = t.numero, @cierre = t.cierre_clic
    FROM dbo.ProduccionTramos t
    JOIN dbo.ProduccionLotes l ON l.lote_id = t.lote_id
    WHERE t.tramo_id = @tramo_id;
    IF @lote IS NULL
        THROW 50404, N'El tramo no existe.', 1;
    IF @cierre IS NULL
        THROW 50409, N'El tramo esta abierto: los m2 se guardan al pausar o cerrar el lote.', 1;
    IF EXISTS (SELECT 1 FROM dbo.ProduccionTramoM2 WITH (UPDLOCK, HOLDLOCK) WHERE tramo_id = @tramo_id)
        THROW 50409, N'Los m2 de este tramo ya se guardaron: solo el administrador los corrige.', 1;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    INSERT INTO dbo.ProduccionTramoM2 (tramo_id, m2_primera, m2_segunda, m2_rotura, m2_tercera, nota, guardado_por, guardado_en)
    VALUES (@tramo_id, @m2_primera, @m2_segunda, @m2_rotura, @m2_tercera, @nota, @actor_id, @ahora);

    DECLARE @despues NVARCHAR(MAX) = (SELECT @m2_primera AS m2_primera, @m2_segunda AS m2_segunda, @m2_rotura AS m2_rotura, @m2_tercera AS m2_tercera
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(@lote, N' tramo ', @numero, N': ', @nota), 300);
    EXEC dbo.sp_vx_planta_auditar @actor_id, @username, @contexto, 'PROD_M2_GUARDAR', 'ProduccionTramos', @id_texto,
                                  NULL, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @tramo_id AS tramo_id, @m2_primera AS m2_primera, @m2_segunda AS m2_segunda, @m2_rotura AS m2_rotura,
           @nota AS nota, @username AS guardado_por, @ahora AS guardado_en, @m2_tercera AS m2_tercera;
END
GO
