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
-- R__sp_vx_lotes_vencer_v2.sql  (F07, esquema v2; version de R__sp_vx_lotes_vencer.sql)
-- ESCRITA, SIN APLICAR. Sella el vencimiento de los lotes EN_PROCESO abiertos despues de su fin vigente: fin_abierto_en = @instante, UNA sola vez.
-- Misma logica, firma (@instante, @selladas OUTPUT) y salida (sin conjuntos de resultados).
-- CAMBIOS: dbo.ProduccionLotes -> v2.ProduccionLotes; la fila FIN_ABIERTO va a v2.HistorialPlanes (tipo 'LOTE', origen SISTEMA);
--   la auditoria PROD_LOTE_VENCER (sin usuario) va a v2.Auditoria.
-- REVERSA: DROP PROCEDURE dbo.sp_vx_lotes_vencer_v2;
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.sp_vx_lotes_vencer_v2
    @instante DATETIME2(3) = NULL,
    @selladas INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @ahora DATETIME2(3) = ISNULL(@instante, SYSUTCDATETIME());
    DECLARE @contexto VARCHAR(20) = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @v TABLE (lote_id INT, codigo VARCHAR(20), fin_vigente DATETIME2(0));

    BEGIN TRANSACTION;

    UPDATE l
    SET fin_abierto_en = @ahora
    OUTPUT inserted.lote_id, inserted.codigo, COALESCE(inserted.fin_vigente, inserted.fin_prog) INTO @v (lote_id, codigo, fin_vigente)
    FROM v2.ProduccionLotes l
    WHERE l.estado = 'EN_PROCESO'
      AND l.fin_abierto_en IS NULL
      AND @ahora > COALESCE(l.fin_vigente, l.fin_prog);

    SET @selladas = @@ROWCOUNT;

    IF @selladas > 0
    BEGIN
        INSERT INTO v2.HistorialPlanes (tipo, lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
        SELECT 'LOTE', v.lote_id, 'FIN_ABIERTO', NULL, @ahora, 'SISTEMA', NULL, NULL,
               CONCAT(N'El lote paso su fin vigente (', CONVERT(VARCHAR(19), v.fin_vigente, 126), N' UTC) sin cierre.'), @ahora
        FROM @v v;

        INSERT INTO v2.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_nuevo, detalle)
        SELECT NULL, NULL, 'PROD_LOTE_VENCER', 'ProduccionLotes', v.codigo, 'EXITO', @contexto,
               (SELECT @ahora AS fin_abierto_en, v.fin_vigente AS fin_vigente FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
               CONCAT(v.codigo, N': paso su fin vigente ', CONVERT(VARCHAR(19), v.fin_vigente, 126), N' UTC sin cierre; el sistema sello fin_abierto_en ',
                      CONVERT(VARCHAR(19), @ahora, 126), N' UTC')
        FROM @v v;
    END

    COMMIT TRANSACTION;
END
GO
SET NOEXEC OFF;
GO
