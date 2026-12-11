SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V040__detector_relevos_incremental.sql   (F07 / detector de relevos incremental, 10/12/2026)
-- Solo parametros de ConfiguracionSistema (sin tablas ni columnas nuevas). Idempotente (IF NOT EXISTS; no pisa un valor ya cambiado).
--   * DETECTOR_RELEVOS_MARGEN_MIN = 60 : minutos que la ventana retrocede desde la marca (lecturas que llegan algo tarde).
--   * DETECTOR_RELEVOS_HASTA : marca de agua (ultimo instante procesado, ISO 126). NO se crea aqui: la crea el procedimiento en su primera
--     corrida (sin marca = recorrido total) y la mueve dentro de su transaccion. Para forzar un recorrido total: @completo = 1.
-- Objeto reescrito en procedures/: sp_vx_cambios_estado_detectar (@completo BIT = 0, @hasta DATETIME2(3) = NULL; compatible con quien lo llama sin parametros).
-- Reversa: scripts/40_revertir_V040.sql. Requiere V039.
-- ============================================================
IF NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema WHERE clave = 'DETECTOR_RELEVOS_MARGEN_MIN')
BEGIN
    INSERT INTO dbo.ConfiguracionSistema (clave, valor, descripcion, solo_lectura)
    VALUES ('DETECTOR_RELEVOS_MARGEN_MIN', N'60',
            N'Detector de relevos incremental (V040): minutos que se retrocede desde la marca de agua para tolerar lecturas tardias.', 0);
    PRINT '++ DETECTOR_RELEVOS_MARGEN_MIN = 60 creado.';
END
GO
PRINT '-- V040 lista.';
GO
