/*
 * Login aparte para la restauración de prueba del cierre de mes (17/12/2026).
 * Solo él puede crear y borrar la base temporal VERTEX_RESTAURA_*; el usuario de la aplicación no.
 * Permisos: CREATE ANY DATABASE (servidor; solo puede borrar las bases que él mismo crea),
 * lectura de la base y EXECUTE del procedimiento de comparación.
 * La contraseña la pone el usuario al correrlo (no se guarda en el repo)
 * en las variables de entorno BASE y CLAVE, que sqlcmd lee solo (así la clave no queda en el historial ni en los procesos):
 *   sqlcmd -S localhost -E -i crear_login_retencion.sql
 * Después: RETENCION_DB_USER=vertex_retencion y RETENCION_DB_PASSWORD=<contraseña> en el .env del backend.
 * Idempotente: si el login existe, solo cambia la contraseña y revisa permisos.
 */
SET NOCOUNT ON;
USE master;
IF SUSER_ID(N'vertex_retencion') IS NULL
    CREATE LOGIN vertex_retencion WITH PASSWORD = N'$(CLAVE)', CHECK_POLICY = ON, DEFAULT_DATABASE = [$(BASE)];
ELSE
    ALTER LOGIN vertex_retencion WITH PASSWORD = N'$(CLAVE)';
-- dbcreator (versión anterior del guion) podía borrar cualquier base, también VERTEX_REAL
IF IS_SRVROLEMEMBER(N'dbcreator', N'vertex_retencion') = 1 ALTER SERVER ROLE dbcreator DROP MEMBER vertex_retencion;
GRANT CREATE ANY DATABASE TO vertex_retencion;
GO
USE [$(BASE)];
IF USER_ID(N'vertex_retencion') IS NULL CREATE USER vertex_retencion FOR LOGIN vertex_retencion;
ELSE ALTER USER vertex_retencion WITH LOGIN = vertex_retencion; -- base restaurada: el usuario viene sin login
ALTER ROLE db_datareader ADD MEMBER vertex_retencion;
GRANT EXECUTE ON retencion.comparar_restauracion TO vertex_retencion;
SELECT N'vertex_retencion listo en ' + DB_NAME() AS resultado;
GO
