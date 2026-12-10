SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- V035__causa_cambio_referencia.sql (F07 · 10/12/2026, pedido del usuario)
-- Causa de paro «Cambio de referencia»: cambio de producto entre dos lotes del mismo formato (p. ej. Cervino blanco -> Solera, ambos 30x60).
-- Es planificada y no es falla, como CAMBIO_FORMATO. Idempotente. Reversa: UPDATE dbo.CausasParo SET activo = 0 WHERE codigo = 'CAMBIO_REFERENCIA' (dec. 85: no se borra).
IF NOT EXISTS (SELECT 1 FROM dbo.CausasParo WHERE codigo = 'CAMBIO_REFERENCIA')
BEGIN
    INSERT dbo.CausasParo (codigo, nombre, grupo, planificado, es_falla, firma)
    VALUES ('CAMBIO_REFERENCIA', CONCAT(N'Cambio de referencia', N''), 'PROGRAMA', 1, 0, NULL);
    PRINT '++ Causa CAMBIO_REFERENCIA creada.';
END
GO
