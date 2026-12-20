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
-- V095__conexion_unica_por_movimientos.sql   (ESCRITA, SIN EJECUTAR)   decision 122: la fuente unica de "donde estuvo conectado un CERO" son los movimientos.
-- Ejecutar solo en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador:
--   sqlcmd -S localhost -E -C -d <BASE> -I -f 65001 -i V095__conexion_unica_por_movimientos.sql
-- QUE HACE (idempotente): 1) indice IX_v2_Mov_equipo_desde en planta.MovimientosEquipo (equipo_num, desde) INCLUDE (hasta, inversor_num, motor_id, ubicacion_id);
--   2) registra V095 en sistema.MigracionesAplicadas.
-- LAS FUNCIONES Y PROCEDIMIENTOS van en R__ (como V094), a aplicar DESPUES con aplicar_funciones_vistas_y_procedimientos.ps1 (orden_aplicacion.txt ya los lista):
--   R__red.conexiones_en_rango.sql (nueva), R__red.energia_cero_por_instante.sql (nueva), R__graficas.obtener_serie_variable.sql y R__graficas.obtener_tendencia_variable.sql (cambiados).
-- NO anade la columna "llegada" a LecturasInversor5Min (fuera de esta etapa).
-- REVERSA: DROP INDEX IX_v2_Mov_equipo_desde ON planta.MovimientosEquipo; DROP FUNCTION red.conexiones_en_rango, red.energia_cero_por_instante;
--   volver a aplicar los dos R__graficas anteriores (git); DELETE sistema.MigracionesAplicadas WHERE version = N'V095'.
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY
BEGIN TRANSACTION;

IF OBJECT_ID(N'planta.MovimientosEquipo', N'U') IS NULL OR OBJECT_ID(N'sistema.MigracionesAplicadas', N'U') IS NULL
    THROW 50899, N'V095: faltan planta.MovimientosEquipo o sistema.MigracionesAplicadas (aplicar antes V089).', 1;

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'planta.MovimientosEquipo') AND name = N'IX_v2_Mov_equipo_desde')
    CREATE NONCLUSTERED INDEX IX_v2_Mov_equipo_desde
        ON planta.MovimientosEquipo (equipo_num, desde)
        INCLUDE (hasta, inversor_num, motor_id, ubicacion_id);
ELSE
    PRINT N'V095: IX_v2_Mov_equipo_desde ya existe.';

IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V095')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V095', N'conexion_unica_por_movimientos (indice IX_v2_Mov_equipo_desde; funciones y graficas en R__)', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V095__conexion_unica_por_movimientos'), 2)), 0);

COMMIT TRANSACTION;

SELECT i.name, i.type_desc FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'planta.MovimientosEquipo');
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
