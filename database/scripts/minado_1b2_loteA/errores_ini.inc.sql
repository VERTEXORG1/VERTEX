-- errores_ini.inc.sql : cola de errores de siembra del minado 1b2 (lote A). Un error de siembra NO detiene: se inserta aqui y errores_fin.inc.sql lo vuelca en dbo.MinadoError.
CREATE TABLE #err_minado (tabla SYSNAME COLLATE DATABASE_DEFAULT NOT NULL, clave NVARCHAR(100) COLLATE DATABASE_DEFAULT NOT NULL, mes CHAR(7) COLLATE DATABASE_DEFAULT NOT NULL,
                          fecha DATETIME2(3) NULL, codigo VARCHAR(40) COLLATE DATABASE_DEFAULT NOT NULL, detalle NVARCHAR(400) COLLATE DATABASE_DEFAULT NOT NULL);
