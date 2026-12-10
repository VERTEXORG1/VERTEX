-- 37_revertir_V037.sql : deshace V037 en VERTEX_PRUEBA (tabla de piezas por nodo y NULL en ProduccionTramoCajas).
-- ANTES: reinstalar (desde la copia anterior) las versiones de captura_lote_recibir, fn_vx_produccion_tramo_ceros/_cajas/_resumen y sp_vx_produccion_corte_mes de V036,
-- porque las nuevas leen la tabla. Borra los datos de piezas por nodo (no hay otra copia). Las filas «de nodo» de ProduccionTramoCajas (sin CERO) se borran para poder volver a NOT NULL.
SET NOCOUNT ON; SET XACT_ABORT ON;
IF DB_NAME() <> 'VERTEX_PRUEBA' THROW 50000, N'Solo VERTEX_PRUEBA.', 1;
BEGIN TRAN;
DELETE FROM dbo.ProduccionTramoCajas WHERE equipo_id IS NULL OR cero_codigo IS NULL;
ALTER TABLE dbo.ProduccionTramoCajas ALTER COLUMN equipo_id UNIQUEIDENTIFIER NOT NULL;
ALTER TABLE dbo.ProduccionTramoCajas ALTER COLUMN cero_codigo VARCHAR(30) NOT NULL;
IF OBJECT_ID(N'dbo.LecturasPiezasNodo', N'U') IS NOT NULL DROP TABLE dbo.LecturasPiezasNodo;
COMMIT;
PRINT 'V037 revertida.';
