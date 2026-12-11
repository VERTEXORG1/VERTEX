-- errores_ini.inc.sql : cola de errores de las guardas del minado L2. Las guardas YA NO detienen la corrida: cada comprobacion fallida inserta una fila aqui
-- (tabla = tabla de la fila mala, clave = su PK en texto, como dbo.MinadoFila; mes = 'AAAA-MM' del dato; fecha = fecha propia del dato) y errores_fin.inc.sql la registra en dbo.MinadoError
-- (el mismo registro que llena sp_vx_minado_revisar; se corrige desde la pestaña Errores del minado). Solo detienen: base distinta de VERTEX_PRUEBA, datos previos imprescindibles que faltan y errores SQL reales.
CREATE TABLE #err_minado (tabla SYSNAME COLLATE DATABASE_DEFAULT NOT NULL, clave NVARCHAR(100) COLLATE DATABASE_DEFAULT NOT NULL, mes CHAR(7) COLLATE DATABASE_DEFAULT NOT NULL,
                          fecha DATETIME2(3) NULL, codigo VARCHAR(40) COLLATE DATABASE_DEFAULT NOT NULL, detalle NVARCHAR(400) COLLATE DATABASE_DEFAULT NOT NULL);
