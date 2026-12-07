SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__sp_vx_lotes_vencer.sql  (F07 / S3, V030, decision 102)
-- Sella el vencimiento de los lotes que siguen abiertos despues de su fin vigente. Lo llama la vuelta de 5 minutos
-- (el final de sp_vx_produccion_horas_confirmar, que es lo que ejecuta el temporizador del backend) y el minado con @instante.
-- Regla: un lote EN_PROCESO cuyo instante es mayor que COALESCE(fin_vigente, fin_prog) y que aun no tiene fin_abierto_en
-- recibe fin_abierto_en = @instante, UNA sola vez. Escribe la fila FIN_ABIERTO en ProduccionLoteFechas (origen SISTEMA)
-- y audita PROD_LOTE_VENCER (AUTOMATICO, sin usuario). El lote sigue abierto: las lecturas siguen llegando a el y la
-- franja roja va desde el fin vigente hasta el cierre (vw_vx_lotes_franja_roja).
-- Idempotente: la segunda vuelta no encuentra nada que sellar. Solo toca lotes EN_PROCESO (un lote DETENIDO no vence).
-- @selladas (OUTPUT): cuantos lotes se sellaron en esta vuelta. No devuelve conjuntos de resultados (se puede llamar
-- desde otro procedimiento que use INSERT ... EXEC).
-- Requiere V026 y V030. Re-ejecutable.
-- ============================================================

CREATE OR ALTER PROCEDURE dbo.sp_vx_lotes_vencer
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
    FROM dbo.ProduccionLotes l
    WHERE l.estado = 'EN_PROCESO'
      AND l.fin_abierto_en IS NULL
      AND @ahora > COALESCE(l.fin_vigente, l.fin_prog);

    SET @selladas = @@ROWCOUNT;

    IF @selladas > 0
    BEGIN
        INSERT INTO dbo.ProduccionLoteFechas (lote_id, campo, antes, despues, origen, fuente, cambiado_por, motivo, cambiado_en)
        SELECT v.lote_id, 'FIN_ABIERTO', NULL, @ahora, 'SISTEMA', NULL, NULL,
               CONCAT(N'El lote paso su fin vigente (', CONVERT(VARCHAR(19), v.fin_vigente, 126), N' UTC) sin cierre.'), @ahora
        FROM @v v;

        INSERT INTO dbo.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_nuevo, detalle)
        SELECT NULL, NULL, 'PROD_LOTE_VENCER', 'ProduccionLotes', v.codigo, 'EXITO', @contexto,
               (SELECT @ahora AS fin_abierto_en, v.fin_vigente AS fin_vigente FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
               CONCAT(v.codigo, N': paso su fin vigente ', CONVERT(VARCHAR(19), v.fin_vigente, 126), N' UTC sin cierre; el sistema sello fin_abierto_en ',
                      CONVERT(VARCHAR(19), @ahora, 126), N' UTC')
        FROM @v v;
    END

    COMMIT TRANSACTION;
END
GO
