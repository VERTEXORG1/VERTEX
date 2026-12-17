/*
 * Login aparte para la restauración de prueba del cierre de mes (17/12/2026).
 * Solo él puede crear y borrar la base temporal VERTEX_RESTAURA_*; el usuario de la aplicación no.
 * Permisos: dbcreator (servidor) + lectura de la base y EXECUTE del procedimiento de comparación.
 * La contraseña la pone el usuario al correrlo (no se guarda en el repo):
 *   sqlcmd -S localhost -E -v BASE="VERTEX_V2" CLAVE="<contraseña>" -i crear_login_retencion.sql
 * Después: RETENCION_DB_USER=vertex_retencion y RETENCION_DB_PASSWORD=<contraseña> en el .env del backend.
 * Idempotente: si el login existe, solo cambia la contraseña y revisa permisos.
 */
SET NOCOUNT ON;
USE master;
IF SUSER_ID(N'vertex_retencion') IS NULL
    CREATE LOGIN vertex_retencion WITH PASSWORD = N'$(CLAVE)', CHECK_POLICY = ON, DEFAULT_DATABASE = [$(BASE)];
ELSE
    ALTER LOGIN vertex_retencion WITH PASSWORD = N'$(CLAVE)';
ALTER SERVER ROLE dbcreator ADD MEMBER vertex_retencion;
GO
USE [$(BASE)];
IF USER_ID(N'vertex_retencion') IS NULL CREATE USER vertex_retencion FOR LOGIN vertex_retencion;
ALTER ROLE db_datareader ADD MEMBER vertex_retencion;
GRANT EXECUTE ON dbo.sp_vx_restauracion_comparar_v2 TO vertex_retencion;
SELECT N'vertex_retencion listo en ' + DB_NAME() AS resultado;
GO
