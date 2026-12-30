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
-- V109__lecturas_de_tanques_glp.sql
-- Ejecutar en la base v2 (VERTEX_V2 / VERTEX_DEMO) con login administrador, despues de V108 y ANTES de los procedimientos R__gas.*:
--   sqlcmd -S localhost -C -d <BASE> -I -f 65001 -b -i V109__lecturas_de_tanques_glp.sql
-- QUE HACE (una sola transaccion):
--   1. Esquema gas (si no existe) y tabla gas.LecturasTanque (vacia): lecturas que anota una persona. No guarda datos calculados.
--      Una lectura no se borra ni se sobrescribe: se anula (anulada_en / anulada_por) y la correccion es otra fila (reemplaza_a).
--   2. Permisos del esquema gas para la aplicacion (EXECUTE y SELECT) y para el usuario de siembra (SELECT), si existen.
--   3. Tres acciones en el catalogo AUDITORIA_ACCION, para que la auditoria las clasifique.
-- DESPUES: aplicar los cuatro R__gas.*.sql.
-- REVERSA (borra las lecturas: respaldar antes): DROP PROCEDURE de los R__gas.*; DROP TABLE gas.LecturasTanque; DROP SCHEMA gas;
--   DELETE sistema.Catalogos WHERE catalogo = 'AUDITORIA_ACCION' AND codigo IN ('GAS_LECTURA_REGISTRAR', 'GAS_LECTURA_CORREGIR', 'GAS_LECTURA_ANULAR');
--   DELETE sistema.MigracionesAplicadas WHERE version = N'V109';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRY

IF DB_NAME() NOT IN (N'VERTEX_V2', N'VERTEX_DEMO')
    THROW 50899, N'V109: solo se ejecuta en VERTEX_V2 o VERTEX_DEMO.', 1;
IF OBJECT_ID(N'sistema.MigracionesAplicadas', N'U') IS NULL
   OR NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V108')
    THROW 50899, N'V109: falta V108 en sistema.MigracionesAplicadas (aplicar antes V108).', 1;
IF NOT EXISTS (SELECT 1 FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
               WHERE t.codigo IN ('TANQUE_GLP', 'CISTERNA_GLP'))
    THROW 50899, N'V109: no estan cargados los equipos de la estacion de GLP.', 1;
IF OBJECT_ID(N'gas.LecturasTanque') IS NOT NULL
    THROW 50409, N'V109: la tabla gas.LecturasTanque ya existe; no se cambio nada.', 1;

BEGIN TRANSACTION;

-- ---------- 1. Esquema y tabla ----------
IF SCHEMA_ID(N'gas') IS NULL EXEC (N'CREATE SCHEMA gas AUTHORIZATION dbo;');

CREATE TABLE gas.LecturasTanque (
    lectura_id     BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_LecturasTanque PRIMARY KEY,
    equipo_num     SMALLINT         NOT NULL CONSTRAINT FK_LecturasTanque_equipo REFERENCES planta.Equipos (equipo_num),
    instante       DATETIME2(0)     NOT NULL,   -- UTC: cuando se leyo el tanque
    nivel_izq      DECIMAL(4, 1)    NULL CONSTRAINT CK_LecturasTanque_nivel_izq CHECK (nivel_izq BETWEEN 1 AND 99),
    nivel_der      DECIMAL(4, 1)    NULL CONSTRAINT CK_LecturasTanque_nivel_der CHECK (nivel_der BETWEEN 1 AND 99),
    magnatel       DECIMAL(4, 1)    NULL CONSTRAINT CK_LecturasTanque_magnatel CHECK (magnatel BETWEEN 1 AND 99),
    presion_psi    DECIMAL(5, 1)    NULL CONSTRAINT CK_LecturasTanque_presion CHECK (presion_psi BETWEEN 1 AND 250),
    temperatura_c  DECIMAL(4, 1)    NULL CONSTRAINT CK_LecturasTanque_temperatura CHECK (temperatura_c BETWEEN -10 AND 60),
    estimado       BIT              NOT NULL CONSTRAINT DF_LecturasTanque_estimado DEFAULT 0,
    origen         VARCHAR(10)      NOT NULL CONSTRAINT CK_LecturasTanque_origen CHECK (origen IN ('PAGINA', 'CHAT')),
    registrado_por UNIQUEIDENTIFIER NOT NULL CONSTRAINT FK_LecturasTanque_usuario REFERENCES seguridad.Usuarios (usuario_id),
    registrado_en  DATETIME2(0)     NOT NULL CONSTRAINT DF_LecturasTanque_registrado_en DEFAULT SYSUTCDATETIME(),
    clave          UNIQUEIDENTIFIER NOT NULL CONSTRAINT UQ_LecturasTanque_clave UNIQUE,   -- evita el doble envio
    reemplaza_a    BIGINT           NULL CONSTRAINT FK_LecturasTanque_reemplaza REFERENCES gas.LecturasTanque (lectura_id),
    anulada_en     DATETIME2(0)     NULL,
    anulada_por    UNIQUEIDENTIFIER NULL CONSTRAINT FK_LecturasTanque_anulador REFERENCES seguridad.Usuarios (usuario_id),
    CONSTRAINT CK_LecturasTanque_medicion CHECK (nivel_izq IS NOT NULL OR nivel_der IS NOT NULL OR magnatel IS NOT NULL
                                                 OR presion_psi IS NOT NULL OR temperatura_c IS NOT NULL),
    CONSTRAINT CK_LecturasTanque_anulada CHECK ((anulada_en IS NULL AND anulada_por IS NULL)
                                                OR (anulada_en IS NOT NULL AND anulada_por IS NOT NULL)));

-- Una lectura solo se reemplaza una vez
CREATE UNIQUE INDEX UX_LecturasTanque_reemplaza ON gas.LecturasTanque (reemplaza_a) WHERE reemplaza_a IS NOT NULL;
CREATE INDEX IX_LecturasTanque_equipo ON gas.LecturasTanque (equipo_num, instante);

-- ---------- 2. Permisos del esquema nuevo ----------
IF DATABASE_PRINCIPAL_ID(N'app_demo_user') IS NOT NULL EXEC (N'GRANT EXECUTE, SELECT ON SCHEMA::gas TO app_demo_user;');
IF DATABASE_PRINCIPAL_ID(N'vertex_seed_user') IS NOT NULL EXEC (N'GRANT SELECT ON SCHEMA::gas TO vertex_seed_user;');

-- ---------- 3. Acciones de auditoria ----------
DECLARE @orden SMALLINT = ISNULL((SELECT MAX(orden) FROM sistema.Catalogos WHERE catalogo = 'AUDITORIA_ACCION'), 0);
INSERT INTO sistema.Catalogos (catalogo, codigo, nombre, orden, categoria, area, origen)
SELECT 'AUDITORIA_ACCION', v.codigo, v.codigo, @orden + v.n, 'PLANTA', 'PLA', 'MANUAL'
FROM (VALUES ('GAS_LECTURA_REGISTRAR', 1), ('GAS_LECTURA_CORREGIR', 2), ('GAS_LECTURA_ANULAR', 3)) v (codigo, n)
WHERE NOT EXISTS (SELECT 1 FROM sistema.Catalogos c WHERE c.catalogo = 'AUDITORIA_ACCION' AND c.codigo = v.codigo);

IF NOT EXISTS (SELECT 1 FROM sistema.MigracionesAplicadas WHERE version = N'V109')
    INSERT INTO sistema.MigracionesAplicadas (version, description, checksum, execution_ms)
    VALUES (N'V109', N'lecturas_de_tanques_glp', LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'V109__lecturas_de_tanques_glp'), 2)), 0);

COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
