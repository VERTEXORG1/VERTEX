SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- ============================================================
-- V072__v2_parametros.sql   (F07, grupo Seguridad y Configuracion 3/5: v2.Parametros)
-- ESCRITA, SIN APLICAR. Ejecutar solo en VERTEX_V2:
--   sqlcmd -S localhost -E -d VERTEX_V2 -I -i V072__v2_parametros.sql
-- Requiere V071 (v2.Usuarios). NO borra ni altera nada de dbo.
--
-- MODELO: UNA tabla de vigencias. Cada fila = un valor de (clave, ambito, ambito_id) valido desde vigente_desde hasta vigente_hasta
--   (NULL = vigente). Un cambio cierra la fila abierta y abre otra; el historial es la propia tabla: valor_anterior, valor nuevo,
--   cambiado_por (quien), vigente_desde (cuando) y motivo. UNIQUE filtrado: una sola fila abierta por (clave, ambito, ambito_id).
--
-- MAPEO VIEJA -> NUEVA
--   ParametrosHistorial (53) -> v2.Parametros, todas las filas (ambito VARIABLE: ambito_id guid -> variable_num como texto, via
--                               MapaLlaves 'Variable'; otros ambitos no GLOBAL no existen hoy y hacen THROW por seguridad).
--                               valor_anterior = valor de la fila previa de la misma clave/ambito (LAG).
--   ConfiguracionSistema (48) -> una fila GLOBAL abierta por cada clave SIN fila GLOBAL abierta en el historial (hoy 12);
--                               vigente_desde = actualizado_en, cambiado_por = actualizado_por. descripcion y solo_lectura se
--                               copian a TODAS las filas de esa clave. Si la clave ya tiene fila abierta en el historial,
--                               manda el historial (igual que dbo.fn_vx_parametro) y la fila vieja queda absorbida sin fila propia.
--   ConfiguracionCalculo (7, vigente=1) -> igual, solo las claves que no estan en ConfiguracionSistema ni en el historial (hoy 0:
--                               las 7 ya tienen fila en el historial); vigente_desde = 2000-01-01. Las filas vigente=0 no se migran.
--   Total esperado: 53 + 12 = 65 filas. MapaLlaves 'Parametro' (PK entidad+num_nuevo => una fila por fila nueva):
--   tabla_vieja = ParametrosHistorial / ConfiguracionSistema (guid_viejo = config_id) / ConfiguracionCalculo (guid_viejo = confcalc_id).
-- Equivalencia: para toda clave, el valor GLOBAL abierto de v2 = dbo.fn_vx_parametro(clave,'GLOBAL',NULL,NULL) (THROW si no).
-- Triggers (modo demo dbo.fn_vx_modo_demo() = 1 los deja pasar): TR_v2_Parametros_no_borrar (INSTEAD OF DELETE) y
--   TR_v2_Parametros_no_alterar (AFTER UPDATE: solo se permite poner vigente_hasta a una fila abierta; el resto es inalterable).
-- Aviso: dbo.fn_vx_modo_demo() lee dbo.ConfiguracionSistema; al cerrar el bloque v2 hay que apuntarla a v2.Parametros.
--
-- IDEMPOTENTE: si v2.Parametros ya existe solo verifica conteos y equivalencia. TRY/CATCH + transaccion.
-- REVERSA:  DROP TABLE v2.Parametros;  DELETE v2.MapaLlaves WHERE entidad = N'Parametro';
-- ============================================================
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

DECLARE @bd sysname = DB_NAME();
IF @bd <> N'VERTEX_V2'
BEGIN
    RAISERROR(N'V072: solo se ejecuta en VERTEX_V2 (base actual: %s).', 16, 1, @bd);
    SET NOEXEC ON;
END;
GO

CREATE TABLE #det (det nvarchar(400) NULL);
GO

-- Ayudante: si #det trae filas, THROW con cuenta y las primeras 8 (el llamador hace DELETE #det antes de llenarla).
CREATE PROCEDURE #vx072_chk @cod int, @etq nvarchar(200)
AS
BEGIN
    -- Solo variables: base Latin1_General_CI_AS y tempdb Modern_Spanish_CI_AS; mezclar literales y variables da "collation conflict".
    SET NOCOUNT ON;
    DECLARE @n int = (SELECT COUNT(*) FROM #det), @m nvarchar(max) = N'', @sep nvarchar(5) = N'; ', @pre nvarchar(10) = N'V072 ',
            @dos nvarchar(5) = N': ', @fil nvarchar(20) = N' fila(s): ', @d nvarchar(400);
    IF @n > 0
    BEGIN
        DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT TOP (8) det FROM #det ORDER BY det;
        OPEN c; FETCH NEXT FROM c INTO @d;
        WHILE @@FETCH_STATUS = 0 BEGIN SET @m = CONCAT(@m, @d, @sep); FETCH NEXT FROM c INTO @d; END;
        CLOSE c; DEALLOCATE c;
        SET @m = LEFT(CONCAT(@pre, @etq, @dos, @n, @fil, @m), 2040);
        THROW @cod, @m, 1;
    END;
END;
GO

DECLARE @ya bit, @msg nvarchar(2000);
DECLARE @f TABLE (origen varchar(4) NOT NULL, id_viejo nvarchar(60) NOT NULL, guid_viejo uniqueidentifier NULL, clave varchar(80) NOT NULL,
                  ambito varchar(16) NOT NULL, ambito_id varchar(40) NULL, valor nvarchar(1000) NOT NULL, valor_anterior nvarchar(1000) NULL,
                  vigente_desde datetime2(3) NOT NULL, vigente_hasta datetime2(3) NULL, cambiado_por uniqueidentifier NULL,
                  motivo nvarchar(600) NULL, descripcion nvarchar(600) NULL, solo_lectura bit NOT NULL);

BEGIN TRY
    IF OBJECT_ID(N'v2.MapaLlaves', N'U') IS NULL OR OBJECT_ID(N'v2.Usuarios', N'U') IS NULL OR OBJECT_ID(N'v2.Variables', N'U') IS NULL
        THROW 51720, N'V072: falta V049/V051/V071 (v2.MapaLlaves, v2.Variables o v2.Usuarios no existen).', 1;

    DELETE #det;
    INSERT #det SELECT n FROM (VALUES (N'ConfiguracionSistema'), (N'ConfiguracionCalculo'), (N'ParametrosHistorial')) t(n) WHERE OBJECT_ID(N'dbo.' + n, N'U') IS NULL;
    EXEC #vx072_chk 51721, N'faltan tablas viejas en dbo';

    SET @ya = CASE WHEN OBJECT_ID(N'v2.Parametros', N'U') IS NOT NULL THEN 1 ELSE 0 END;

    BEGIN TRAN;

    IF @ya = 0
    BEGIN
        -- ---------- Comprobaciones previas ----------
        DELETE #det;
        INSERT #det SELECT CONCAT(h.clave, N' ambito ', h.ambito, N' id ', h.ambito_id) FROM dbo.ParametrosHistorial h WHERE h.ambito NOT IN ('GLOBAL', 'VARIABLE');
        EXEC #vx072_chk 51722, N'ParametrosHistorial con ambito distinto de GLOBAL/VARIABLE: su ambito_id numerico depende de otras migraciones, revisar a mano';

        DELETE #det;
        INSERT #det SELECT CONCAT(h.clave, N' variable ', h.ambito_id) FROM dbo.ParametrosHistorial h
        WHERE h.ambito = 'VARIABLE' AND NOT EXISTS (SELECT 1 FROM v2.MapaLlaves m WHERE m.entidad = N'Variable' AND m.guid_viejo = TRY_CAST(h.ambito_id AS uniqueidentifier));
        EXEC #vx072_chk 51723, N'ParametrosHistorial VARIABLE con variable sin traducir en MapaLlaves';

        DELETE #det;
        INSERT #det SELECT CONCAT(h.clave, N' cambiado_por ', h.cambiado_por) FROM dbo.ParametrosHistorial h
        WHERE h.cambiado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = h.cambiado_por);
        EXEC #vx072_chk 51724, N'huerfanos ParametrosHistorial.cambiado_por';

        DELETE #det;
        INSERT #det SELECT CONCAT(s.clave, N' actualizado_por ', s.actualizado_por) FROM dbo.ConfiguracionSistema s
        WHERE s.actualizado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = s.actualizado_por);
        EXEC #vx072_chk 51725, N'huerfanos ConfiguracionSistema.actualizado_por';

        DELETE #det;
        INSERT #det SELECT CONCAT(h.clave, N' ambito ', h.ambito, N' id ', ISNULL(h.ambito_id, N'(null)')) FROM dbo.ParametrosHistorial h
        WHERE (h.ambito = 'GLOBAL' AND h.ambito_id IS NOT NULL) OR (h.ambito <> 'GLOBAL' AND h.ambito_id IS NULL);
        EXEC #vx072_chk 51726, N'ParametrosHistorial con ambito_id incoherente con el ambito';

        -- ---------- Tabla ----------
        CREATE TABLE v2.Parametros (
            parametro_num  int           IDENTITY(1,1) NOT NULL CONSTRAINT PK_v2_Parametros PRIMARY KEY,
            clave          varchar(80)   NOT NULL,
            ambito         varchar(16)   NOT NULL CONSTRAINT DF_v2_Parametros_ambito DEFAULT 'GLOBAL',
            ambito_id      varchar(40)   NULL,
            valor          nvarchar(1000) NOT NULL,
            valor_anterior nvarchar(1000) NULL,
            vigente_desde  datetime2(3)  NOT NULL,
            vigente_hasta  datetime2(3)  NULL,
            cambiado_por   uniqueidentifier NULL,
            motivo         nvarchar(600) NULL,
            descripcion    nvarchar(600) NULL,
            solo_lectura   bit           NOT NULL CONSTRAINT DF_v2_Parametros_ro DEFAULT 0
        );

        -- ---------- Datos: filas de origen en una variable de tabla (sin temporales: colacion) ----------
        INSERT @f (origen, id_viejo, guid_viejo, clave, ambito, ambito_id, valor, valor_anterior, vigente_desde, vigente_hasta, cambiado_por, motivo, descripcion, solo_lectura)
        SELECT 'HIST', CONCAT(N'param_hist_id=', h.param_hist_id), NULL, h.clave, h.ambito,
               CASE WHEN h.ambito = 'VARIABLE' THEN CONVERT(varchar(40), mv.num_nuevo) ELSE h.ambito_id END,
               h.valor, LAG(h.valor) OVER (PARTITION BY h.clave, h.ambito, h.ambito_id ORDER BY h.vigente_desde, h.param_hist_id),
               h.vigente_desde, h.vigente_hasta, h.cambiado_por, h.motivo, COALESCE(cs.descripcion, cc.descripcion), ISNULL(cs.solo_lectura, 0)
        FROM dbo.ParametrosHistorial h
        LEFT JOIN v2.MapaLlaves mv ON mv.entidad = N'Variable' AND h.ambito = 'VARIABLE' AND mv.guid_viejo = TRY_CAST(h.ambito_id AS uniqueidentifier)
        LEFT JOIN dbo.ConfiguracionSistema cs ON cs.clave = h.clave
        LEFT JOIN dbo.ConfiguracionCalculo cc ON cc.clave = h.clave AND cc.vigente = 1;

        -- ConfiguracionSistema sin fila GLOBAL abierta en el historial (arranca despues del ultimo cierre, si lo hubo)
        INSERT @f (origen, id_viejo, guid_viejo, clave, ambito, ambito_id, valor, valor_anterior, vigente_desde, vigente_hasta, cambiado_por, motivo, descripcion, solo_lectura)
        SELECT 'CS', CONCAT(N'config_id=', s.config_id), s.config_id, s.clave, 'GLOBAL', NULL, s.valor, NULL,
               CASE WHEN u.ultimo_cierre IS NOT NULL AND u.ultimo_cierre > s.actualizado_en THEN u.ultimo_cierre ELSE s.actualizado_en END,
               NULL, s.actualizado_por, N'Migrado de ConfiguracionSistema', s.descripcion, s.solo_lectura
        FROM dbo.ConfiguracionSistema s
        OUTER APPLY (SELECT MAX(h.vigente_hasta) AS ultimo_cierre FROM dbo.ParametrosHistorial h WHERE h.clave = s.clave AND h.ambito = 'GLOBAL') u
        WHERE NOT EXISTS (SELECT 1 FROM dbo.ParametrosHistorial h WHERE h.clave = s.clave AND h.ambito = 'GLOBAL' AND h.vigente_hasta IS NULL);

        -- ConfiguracionCalculo vigente sin ConfiguracionSistema ni fila GLOBAL abierta
        INSERT @f (origen, id_viejo, guid_viejo, clave, ambito, ambito_id, valor, valor_anterior, vigente_desde, vigente_hasta, cambiado_por, motivo, descripcion, solo_lectura)
        SELECT 'CC', CONCAT(N'confcalc_id=', c.confcalc_id), c.confcalc_id, c.clave, 'GLOBAL', NULL, c.valor, NULL,
               CONVERT(datetime2(3), '2000-01-01'), NULL, NULL, N'Migrado de ConfiguracionCalculo', c.descripcion, 0
        FROM dbo.ConfiguracionCalculo c
        WHERE c.vigente = 1 AND NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema s WHERE s.clave = c.clave)
          AND NOT EXISTS (SELECT 1 FROM dbo.ParametrosHistorial h WHERE h.clave = c.clave AND h.ambito = 'GLOBAL' AND h.vigente_hasta IS NULL);

        -- superposiciones de vigencia (no se corrigen)
        DELETE #det;
        INSERT #det SELECT CONCAT(a.clave, N' ', a.ambito, N' ', ISNULL(a.ambito_id, N''), N': ', a.id_viejo, N' y ', b.id_viejo)
        FROM @f a JOIN @f b ON a.clave = b.clave AND a.ambito = b.ambito AND ISNULL(a.ambito_id, '') = ISNULL(b.ambito_id, '') AND a.id_viejo < b.id_viejo
        WHERE a.vigente_desde < ISNULL(b.vigente_hasta, CONVERT(datetime2(3), '9999-12-31')) AND b.vigente_desde < ISNULL(a.vigente_hasta, CONVERT(datetime2(3), '9999-12-31'));
        EXEC #vx072_chk 51727, N'SUPERPOSICION de vigencias del mismo parametro';
        DELETE #det;
        INSERT #det SELECT CONCAT(clave, N' ', id_viejo, N' desde ', CONVERT(varchar(23), vigente_desde, 121)) FROM @f WHERE vigente_hasta IS NOT NULL AND vigente_hasta <= vigente_desde;
        EXEC #vx072_chk 51728, N'parametros con vigente_hasta <= vigente_desde';

        INSERT v2.Parametros (clave, ambito, ambito_id, valor, valor_anterior, vigente_desde, vigente_hasta, cambiado_por, motivo, descripcion, solo_lectura)
        SELECT clave, ambito, ambito_id, valor, valor_anterior, vigente_desde, vigente_hasta, cambiado_por, motivo, descripcion, solo_lectura
        FROM @f ORDER BY clave, ambito, ISNULL(ambito_id, ''), vigente_desde;

        INSERT v2.MapaLlaves (entidad, guid_viejo, num_nuevo, tabla_vieja, codigo)
        SELECT N'Parametro', f.guid_viejo, p.parametro_num,
               CASE f.origen WHEN 'HIST' THEN N'ParametrosHistorial' WHEN 'CS' THEN N'ConfiguracionSistema' ELSE N'ConfiguracionCalculo' END, f.id_viejo
        FROM @f f JOIN v2.Parametros p ON p.clave = f.clave AND p.ambito = f.ambito AND ISNULL(p.ambito_id, '') = ISNULL(f.ambito_id, '') AND p.vigente_desde = f.vigente_desde;

        -- ---------- Constraints, FK, indices ----------
        ALTER TABLE v2.Parametros WITH CHECK ADD CONSTRAINT CK_v2_Parametros_ambito CHECK
            (ambito IN ('GLOBAL', 'PLANTA', 'LINEA', 'TIPO_EQUIPO', 'EQUIPO', 'MODELO_INVERSOR', 'INVERSOR', 'VARIABLE', 'NODO'));
        ALTER TABLE v2.Parametros WITH CHECK ADD CONSTRAINT CK_v2_Parametros_ambito_id CHECK
            ((ambito = 'GLOBAL' AND ambito_id IS NULL) OR (ambito <> 'GLOBAL' AND ambito_id IS NOT NULL));
        ALTER TABLE v2.Parametros WITH CHECK ADD CONSTRAINT CK_v2_Parametros_vigencia CHECK (vigente_hasta IS NULL OR vigente_hasta > vigente_desde);

        DELETE #det;
        INSERT #det SELECT CONCAT(clave, N' ', vigente_desde, N' por ', cambiado_por) FROM v2.Parametros p
        WHERE p.cambiado_por IS NOT NULL AND NOT EXISTS (SELECT 1 FROM v2.Usuarios u WHERE u.usuario_id = p.cambiado_por);
        EXEC #vx072_chk 51729, N'huerfanos Parametros.cambiado_por';
        ALTER TABLE v2.Parametros WITH CHECK ADD CONSTRAINT FK_v2_Parametros_usuario FOREIGN KEY (cambiado_por) REFERENCES v2.Usuarios (usuario_id);

        DELETE #det;
        INSERT #det SELECT CONCAT(clave, N' ', ambito, N' ', ISNULL(ambito_id, N''), N' abiertas=', COUNT(*)) FROM v2.Parametros
        WHERE vigente_hasta IS NULL GROUP BY clave, ambito, ambito_id HAVING COUNT(*) > 1;
        EXEC #vx072_chk 51730, N'mas de una fila abierta por parametro';
        CREATE UNIQUE INDEX UX_v2_Parametros_vigente ON v2.Parametros (clave, ambito, ambito_id) WHERE vigente_hasta IS NULL;
        CREATE INDEX IX_v2_Parametros_historial ON v2.Parametros (clave, ambito, ambito_id, vigente_desde DESC);

        -- ---------- Triggers de inalterable (modo demo los deja pasar) ----------
        EXEC (N'CREATE TRIGGER v2.TR_v2_Parametros_no_borrar ON v2.Parametros INSTEAD OF DELETE AS
        BEGIN
            SET NOCOUNT ON;
            IF dbo.fn_vx_modo_demo() = 1
            BEGIN DELETE x FROM v2.Parametros x JOIN deleted d ON x.parametro_num = d.parametro_num; RETURN; END;
            THROW 50400, N''El historial de parametros no se borra: se cierra su vigencia.'', 1;
        END');
        EXEC (N'CREATE TRIGGER v2.TR_v2_Parametros_no_alterar ON v2.Parametros AFTER UPDATE AS
        BEGIN
            SET NOCOUNT ON;
            IF dbo.fn_vx_modo_demo() = 1 RETURN;
            IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.parametro_num = i.parametro_num
                       WHERE d.vigente_hasta IS NOT NULL OR d.clave <> i.clave OR d.ambito <> i.ambito OR ISNULL(d.ambito_id, '''') <> ISNULL(i.ambito_id, '''')
                          OR d.valor <> i.valor OR ISNULL(d.valor_anterior, '''') <> ISNULL(i.valor_anterior, '''') OR d.vigente_desde <> i.vigente_desde
                          OR ISNULL(d.cambiado_por, CAST(0x0 AS uniqueidentifier)) <> ISNULL(i.cambiado_por, CAST(0x0 AS uniqueidentifier))
                          OR ISNULL(d.motivo, N'''') <> ISNULL(i.motivo, N'''') OR ISNULL(d.descripcion, N'''') <> ISNULL(i.descripcion, N'''')
                          OR d.solo_lectura <> i.solo_lectura)
                THROW 50400, N''El historial de parametros es inalterable: solo se cierra la vigencia de la fila abierta.'', 1;
        END');
    END;  -- @ya = 0

    -- ---------- Verificacion: conteos y equivalencia (THROW si difieren) ----------
    DELETE #det;
    INSERT #det
    SELECT CONCAT(x.t, N': viejo=', x.v, N' nuevo=', x.n)
    FROM (VALUES
        (N'Parametros (historial + ConfiguracionSistema sin fila abierta + ConfiguracionCalculo sin ninguna)',
            (SELECT COUNT(*) FROM dbo.ParametrosHistorial)
            + (SELECT COUNT(*) FROM dbo.ConfiguracionSistema s WHERE NOT EXISTS (SELECT 1 FROM dbo.ParametrosHistorial h WHERE h.clave = s.clave AND h.ambito = 'GLOBAL' AND h.vigente_hasta IS NULL))
            + (SELECT COUNT(*) FROM dbo.ConfiguracionCalculo c WHERE c.vigente = 1 AND NOT EXISTS (SELECT 1 FROM dbo.ConfiguracionSistema s WHERE s.clave = c.clave)
                  AND NOT EXISTS (SELECT 1 FROM dbo.ParametrosHistorial h WHERE h.clave = c.clave AND h.ambito = 'GLOBAL' AND h.vigente_hasta IS NULL)),
            (SELECT COUNT(*) FROM v2.Parametros)),
        (N'Parametros abiertos distintos de lo que resuelve dbo.fn_vx_parametro (GLOBAL)', 0,
            (SELECT COUNT(*) FROM v2.Parametros p WHERE p.ambito = 'GLOBAL' AND p.vigente_hasta IS NULL AND ISNULL(dbo.fn_vx_parametro(p.clave, 'GLOBAL', NULL, NULL), N'#nulo#') <> p.valor)),
        (N'claves de ConfiguracionSistema/Calculo sin fila GLOBAL abierta en v2', 0,
            (SELECT COUNT(*) FROM (SELECT clave FROM dbo.ConfiguracionSistema UNION SELECT clave FROM dbo.ConfiguracionCalculo WHERE vigente = 1) k
             WHERE NOT EXISTS (SELECT 1 FROM v2.Parametros p WHERE p.clave = k.clave AND p.ambito = 'GLOBAL' AND p.vigente_hasta IS NULL))),
        (N'filas con ambito VARIABLE', (SELECT COUNT(*) FROM dbo.ParametrosHistorial WHERE ambito = 'VARIABLE'), (SELECT COUNT(*) FROM v2.Parametros WHERE ambito = 'VARIABLE')),
        (N'MapaLlaves Parametro', (SELECT COUNT(*) FROM v2.Parametros), (SELECT COUNT(*) FROM v2.MapaLlaves WHERE entidad = N'Parametro'))
    ) x(t, v, n)
    WHERE x.v <> x.n;
    EXEC #vx072_chk 51731, N'conteos o equivalencia distintos';

    COMMIT;

    SET @msg = CONCAT(N'V072 OK. v2.Parametros: ', (SELECT COUNT(*) FROM v2.Parametros), N' filas (',
        (SELECT COUNT(*) FROM v2.Parametros WHERE vigente_hasta IS NULL), N' vigentes).');
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

DROP PROCEDURE #vx072_chk;
DROP TABLE #det;
GO
SET NOEXEC OFF;
GO
