:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- V097__desactivar_sospecha_defecto.sql
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -b -i V097__desactivar_sospecha_defecto.sql
-- QUE HACE (idempotente): la causa SOSPECHA_DEFECTO deja de ofrecerse (activo = 0): no se presume nada, quien revisa elige
--   una causa del catalogo. La fila se conserva porque los procedimientos la nombran; sin ella activa, el detector deja esos
--   casos sin causa sugerida. Al 20/12/2026 ningun registro la usaba (Paros, CasosGestion, AvisosBandeja, SesionesMarcha,
--   Intervenciones, EventosRed: 0 filas).
-- REVERSA: UPDATE bandeja.CausasParo SET activo = 1 WHERE codigo = 'SOSPECHA_DEFECTO'; DELETE sistema.MigracionesAplicadas WHERE version = N'V097'.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY
BEGIN TRANSACTION;
IF NOT EXISTS (SELECT 1 FROM bandeja.CausasParo WHERE codigo = 'SOSPECHA_DEFECTO')
    THROW 50897, N'V097: no existe la causa SOSPECHA_DEFECTO.', 1;
UPDATE bandeja.CausasParo SET activo = 0 WHERE codigo = 'SOSPECHA_DEFECTO' AND activo = 1;
IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V097')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V097', N'desactivar_sospecha_defecto', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V097__desactivar_sospecha_defecto'), 2)), 0);
COMMIT TRANSACTION;
SELECT causa_id, codigo, activo FROM bandeja.CausasParo WHERE codigo = 'SOSPECHA_DEFECTO';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
