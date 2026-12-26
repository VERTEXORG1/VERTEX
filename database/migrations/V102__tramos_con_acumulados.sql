:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V102__tramos_con_acumulados.sql
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador, ANTES de R__planta.recalcular_estados_equipo.sql:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -b -i V102__tramos_con_acumulados.sql
-- QUE HACE (idempotente): recrea CK_v2_Bloques_forma de planta.BloquesEstado. La parte 'R' no cambia. Un tramo 'T' admite ademas
--   reg_enc, reg_enc_marca (acumulados del ciclo al cerrar el tramo) y marca (1 = el ciclo ya entro en estado de evento):
--   o los tres NULL (tramo viejo) o los tres con valor. Sin tablas ni columnas nuevas. No cambia datos.
-- REVERSA (antes: UPDATE planta.BloquesEstado SET reg_enc = NULL, reg_enc_marca = NULL, marca = NULL WHERE clase = 'T'):
--   ALTER TABLE planta.BloquesEstado DROP CONSTRAINT CK_v2_Bloques_forma;
--   ALTER TABLE planta.BloquesEstado WITH CHECK ADD CONSTRAINT CK_v2_Bloques_forma CHECK (
--     (clase = 'R' AND reg_enc IS NOT NULL AND reg_enc_marca IS NOT NULL AND marca IS NOT NULL AND sin_dato IS NOT NULL AND fin IS NULL
--        AND bloque IS NULL AND segmento IS NULL AND regla IS NULL AND registros IS NULL AND marcas IS NULL)
--     OR (clase = 'T' AND fin IS NOT NULL AND bloque IS NOT NULL AND segmento IS NOT NULL AND regla IS NOT NULL AND registros IS NOT NULL
--        AND marcas IS NOT NULL AND reg_enc IS NULL AND reg_enc_marca IS NULL AND marca IS NULL AND sin_dato IS NULL));
--   DELETE sistema.MigracionesAplicadas WHERE version = N'V102';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY
BEGIN TRANSACTION;
IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V102')
BEGIN
    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE parent_object_id = OBJECT_ID(N'planta.BloquesEstado') AND name = N'CK_v2_Bloques_forma')
        ALTER TABLE planta.BloquesEstado DROP CONSTRAINT CK_v2_Bloques_forma;
    ALTER TABLE planta.BloquesEstado WITH CHECK ADD CONSTRAINT CK_v2_Bloques_forma CHECK (
        (clase = 'R' AND reg_enc IS NOT NULL AND reg_enc_marca IS NOT NULL AND marca IS NOT NULL AND sin_dato IS NOT NULL AND fin IS NULL
            AND bloque IS NULL AND segmento IS NULL AND regla IS NULL AND registros IS NULL AND marcas IS NULL)
        OR (clase = 'T' AND fin IS NOT NULL AND bloque IS NOT NULL AND segmento IS NOT NULL AND regla IS NOT NULL AND registros IS NOT NULL
            AND marcas IS NOT NULL AND sin_dato IS NULL
            AND ((reg_enc IS NULL AND reg_enc_marca IS NULL AND marca IS NULL)
                 OR (reg_enc IS NOT NULL AND reg_enc_marca IS NOT NULL AND marca IS NOT NULL))));
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V102', N'tramos_con_acumulados', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V102__tramos_con_acumulados'), 2)), 0);
END
COMMIT TRANSACTION;
SELECT name, is_not_trusted FROM sys.check_constraints WHERE parent_object_id = OBJECT_ID(N'planta.BloquesEstado');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
