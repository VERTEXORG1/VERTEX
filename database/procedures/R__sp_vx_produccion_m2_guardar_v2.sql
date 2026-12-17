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
-- R__sp_vx_produccion_m2_guardar_v2.sql  (F07, esquema v2; version de R__sp_vx_produccion_m2_guardar.sql)
-- ESCRITA, SIN APLICAR. Guarda los m2 de primera, segunda y rotura de una corrida CERRADA. Se escriben una sola vez (50409 si ya estan); nota 10 a 500; valores >= 0; tercera > 0 se rechaza.
-- Pestana PRODUCCION con nivel EDITAR (el ADMINISTRADOR siempre; V088) (50403). Corrida inexistente 50404. Audita PROD_M2_GUARDAR. Devuelve la fila guardada (mismas columnas).
-- CAMBIOS: ProduccionTramos + ProduccionTramoM2 -> v2.CorridasLote (m2_primera, m2_segunda, m2_tercera, m2_rotura, m2_nota, m2_guardado_por, m2_guardado_en en la misma fila):
--   "ya guardado" = m2_guardado_en NOT NULL, y el INSERT pasa a UPDATE de esa fila. Firma igual (@tramo_id INT). REVERSA: DROP PROCEDURE dbo.sp_vx_produccion_m2_guardar_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_produccion_m2_guardar_v2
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
    DECLARE @username NVARCHAR(200), @contexto VARCHAR(20), @id_texto NVARCHAR(100) = CAST(@tramo_id AS NVARCHAR(100));
    EXEC dbo.sp_vx_actor_verificar_v2 @actor_id, NULL, 'PROD_M2_GUARDAR', 'CorridasLote', @id_texto, @ip_origen, @username OUTPUT, @contexto OUTPUT, @pestanas = 'PRODUCCION';

    IF @m2_primera IS NULL OR @m2_segunda IS NULL OR @m2_rotura IS NULL
       OR @m2_primera < 0 OR @m2_segunda < 0 OR @m2_rotura < 0 OR @m2_tercera < 0
        THROW 50400, N'Digita los tres valores (cero o mas).', 1;
    IF @m2_tercera > 0
        THROW 50400, N'La calidad tercera no existe: solo primera, segunda y rotura.', 1;
    IF @nota IS NULL OR LEN(@nota) < 10
        THROW 50400, N'La nota es obligatoria (minimo 10 caracteres).', 1;

    BEGIN TRANSACTION;

    DECLARE @lote VARCHAR(20), @numero SMALLINT, @cierre DATETIME2(3), @ya DATETIME2(3);
    SELECT @lote = l.codigo, @numero = t.numero, @cierre = t.cierre_clic, @ya = t.m2_guardado_en
    FROM v2.CorridasLote t WITH (UPDLOCK, HOLDLOCK)
    JOIN v2.ProduccionLotes l ON l.lote_id = t.lote_id
    WHERE t.tramo_id = @tramo_id;
    IF @lote IS NULL
        THROW 50404, N'El tramo no existe.', 1;
    IF @cierre IS NULL
        THROW 50409, N'El tramo esta abierto: los m2 se guardan al pausar o cerrar el lote.', 1;
    IF @ya IS NOT NULL
        THROW 50409, N'Los m2 de este tramo ya se guardaron: solo el administrador los corrige.', 1;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    UPDATE v2.CorridasLote
    SET m2_primera = @m2_primera, m2_segunda = @m2_segunda, m2_rotura = @m2_rotura, m2_tercera = @m2_tercera,
        m2_nota = @nota, m2_guardado_por = @actor_id, m2_guardado_en = @ahora
    WHERE tramo_id = @tramo_id;

    DECLARE @despues NVARCHAR(MAX) = (SELECT @m2_primera AS m2_primera, @m2_segunda AS m2_segunda, @m2_rotura AS m2_rotura, @m2_tercera AS m2_tercera
                                      FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
    DECLARE @motivo NVARCHAR(300) = LEFT(CONCAT(@lote, N' tramo ', @numero, N': ', @nota), 300);
    EXEC dbo.sp_vx_auditar_v2 @actor_id, @username, @contexto, 'PROD_M2_GUARDAR', 'CorridasLote', @id_texto, NULL, @despues, @motivo, @ip_origen;

    COMMIT TRANSACTION;

    SELECT @tramo_id AS tramo_id, @m2_primera AS m2_primera, @m2_segunda AS m2_segunda, @m2_rotura AS m2_rotura,
           @nota AS nota, @username AS guardado_por, @ahora AS guardado_en, @m2_tercera AS m2_tercera;
END
GO

SET NOEXEC OFF;
GO
