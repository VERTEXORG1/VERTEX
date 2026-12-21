:on error exit
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V096__causas_cambio_frecuencia.sql   (ESCRITA, SIN EJECUTAR)
-- Ejecutar solo en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -i V096__causas_cambio_frecuencia.sql
-- QUE HACE (idempotente): los motivos del formulario eliminado (sistema.Catalogos MOTIVO_OPERARIO: VISCOSIDAD, GRAMAJE, OTRO)
--   pasan a la lista de causas de la Bandeja.
--   1) bandeja.CausasParo.ambito VARCHAR(20) NULL (NULL = sale en todos los casos; 'FRECUENCIA' = solo en casos de cambio de frecuencia) + CHECK.
--   2) causas nuevas, grupo OPERACION, no planificadas, no falla, ambito FRECUENCIA:
--      VISCOSIDAD «Viscosidad», GRAMAJE «Gramaje», OTRO_FRECUENCIA «Otro (cambio de frecuencia)».
--   3) registra V096 en sistema.MigracionesAplicadas.
-- No toca procedimientos sp_vx_* ni R__. La Bandeja filtra por ambito en el backend/frontend (ver informe: cambio minimo).
-- REVERSA: DELETE bandeja.CausasParo WHERE ambito = 'FRECUENCIA' AND causa_id no usado; ALTER TABLE bandeja.CausasParo DROP CONSTRAINT CK_CausasParo_ambito, DROP COLUMN ambito;
--   DELETE sistema.MigracionesAplicadas WHERE version = N'V096'.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY
BEGIN TRANSACTION;

IF OBJECT_ID(N'bandeja.CausasParo', N'U') IS NULL OR OBJECT_ID(N'sistema.MigracionesAplicadas', N'U') IS NULL
    THROW 50896, N'V096: faltan bandeja.CausasParo o sistema.MigracionesAplicadas (aplicar antes V095).', 1;

IF COL_LENGTH(N'bandeja.CausasParo', N'ambito') IS NULL
    EXEC (N'ALTER TABLE bandeja.CausasParo ADD ambito VARCHAR(20) NULL;');

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = N'CK_CausasParo_ambito' AND parent_object_id = OBJECT_ID(N'bandeja.CausasParo'))
    EXEC (N'ALTER TABLE bandeja.CausasParo ADD CONSTRAINT CK_CausasParo_ambito CHECK (ambito IS NULL OR ambito IN (''FRECUENCIA''));');

EXEC (N'
INSERT INTO bandeja.CausasParo (codigo, nombre, grupo, planificado, es_falla, firma, activo, ambito)
SELECT v.codigo, v.nombre, N''OPERACION'', 0, 0, v.firma, 1, ''FRECUENCIA''
FROM (VALUES
    (''VISCOSIDAD'',       N''Viscosidad'',                      N''Motivo del operario en un cambio de frecuencia: viscosidad del esmalte''),
    (''GRAMAJE'',          N''Gramaje'',                         N''Motivo del operario en un cambio de frecuencia: ajuste de gramaje''),
    (''OTRO_FRECUENCIA'',  N''Otro (cambio de frecuencia)'',     N''Motivo del operario en un cambio de frecuencia: otro motivo'')
) AS v (codigo, nombre, firma)
WHERE NOT EXISTS (SELECT 1 FROM bandeja.CausasParo c WHERE c.codigo = v.codigo);');

IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V096')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V096', N'causas_cambio_frecuencia (ambito en CausasParo; Viscosidad, Gramaje, Otro)', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V096__causas_cambio_frecuencia'), 2)), 0);

COMMIT TRANSACTION;

EXEC (N'SELECT causa_id, codigo, nombre, grupo, ambito FROM bandeja.CausasParo WHERE ambito IS NOT NULL;');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
