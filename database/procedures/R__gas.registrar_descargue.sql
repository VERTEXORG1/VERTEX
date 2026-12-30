SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.registrar_descargue.sql  (V111)
-- Anota una cisterna: una fila en gas.Descargues y, en planta.EstadosEquipo, la cisterna Activa de @inicio a @fin (NULL = sigue) y un evento
-- RECIBE_LIQUIDO (contraparte la cisterna) por cada tanque de @destinos: [{"equipo":"GLP-T5","inicio":"...","fin":"...","caudal_gal_h":0}]
-- (inicio y fin opcionales: los del descargue). Horas en UTC. Area INSUMOS_GAS EDITAR (50403). Un tanque en Mantenimiento en ese rango: 50409.
-- @reemplaza_a: correccion (usar gas.corregir_descargue). Al corregir, @destinos NULL conserva los tanques vigentes del anterior con su caudal: los que
-- empezaban igual que el descargue siguen el nuevo @inicio; los que terminaban igual (o seguian abiertos) toman el nuevo @fin; los demas conservan sus
-- horas; si alguno queda fuera del nuevo rango, 50400. '[]' quita todos. @galones y @propano_pct NO se conservan: NULL borra el dato.
-- 50400 dato no valido; 50404 no existe; 50409 se cruza con otro, ya anulado o clave repetida
-- con otros datos (se comparan galones, propano, inicio, fin y quien anota). Resultados: 1) el descargue; 2) sus filas vigentes. REVERSA: DROP PROCEDURE gas.registrar_descargue;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.registrar_descargue
    @actor_id    UNIQUEIDENTIFIER,
    @inicio      DATETIME2(3),
    @clave       UNIQUEIDENTIFIER,
    @fin         DATETIME2(3)  = NULL,
    @galones     DECIMAL(9, 3) = NULL,
    @propano_pct DECIMAL(9, 3) = NULL,
    @destinos    NVARCHAR(MAX) = NULL,
    @ip_origen   VARCHAR(45)   = NULL,
    @reemplaza_a INT           = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @accion VARCHAR(40) = CASE WHEN @reemplaza_a IS NULL THEN 'GAS_DESCARGUE_REGISTRAR' ELSE 'GAS_DESCARGUE_CORREGIR' END;
    DECLARE @contexto VARCHAR(20) = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @username NVARCHAR(200) = (SELECT username FROM seguridad.Usuarios WHERE usuario_id = @actor_id AND activo = 1);
    DECLARE @id_texto NVARCHAR(400) = CONVERT(NVARCHAR(20), @reemplaza_a);
    IF seguridad.nivel_area(@actor_id, 'INSUMOS_GAS') <> 'EDITAR'
    BEGIN
        INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @actor_id END, @username, @accion, 'Descargues', @id_texto, 'DENEGADO', @contexto,
                N'Tu rol no puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END
    IF @inicio IS NULL THROW 50400, N'Indique la fecha y hora de inicio.', 1;
    IF @fin <= @inicio THROW 50400, N'El fin debe ser posterior al inicio.', 1;
    IF @clave IS NULL THROW 50400, N'Falta la clave del envio.', 1;
    IF @galones <= 0 OR @galones > 20000 OR @galones <> ROUND(@galones, 1) THROW 50400, N'Los galones deben estar entre 0 y 20000, con un decimal.', 1;
    IF @propano_pct NOT BETWEEN 0 AND 100 OR @propano_pct <> ROUND(@propano_pct, 1) THROW 50400, N'El propano debe estar entre 0 y 100, con un decimal.', 1;
    IF @destinos IS NOT NULL AND ISJSON(@destinos) <> 1 THROW 50400, N'La lista de tanques no es valida.', 1;

    DECLARE @cisterna SMALLINT = (SELECT e.equipo_num FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
                                  WHERE t.codigo = 'CISTERNA_GLP' AND e.activo = 1);
    DECLARE @recibe SMALLINT = (SELECT catalogo_id FROM sistema.Catalogos WHERE catalogo = 'TIPO_EVENTO' AND codigo = 'RECIBE_LIQUIDO');
    DECLARE @t TABLE (equipo_num SMALLINT NULL, inicio DATETIME2(3) NOT NULL, fin DATETIME2(3) NULL, caudal DECIMAL(12, 3) NULL);
    INSERT INTO @t (equipo_num, inicio, fin, caudal)
    SELECT e.equipo_num, ISNULL(j.inicio, @inicio), ISNULL(j.fin, @fin), j.caudal_gal_h
    FROM OPENJSON(@destinos) WITH (equipo VARCHAR(30), inicio DATETIME2(3), fin DATETIME2(3), caudal_gal_h DECIMAL(12, 3)) j
    LEFT JOIN (SELECT q.equipo_num, q.codigo FROM planta.Equipos q JOIN planta.TiposEquipo t ON t.tipo_equipo_num = q.tipo_equipo_num
               WHERE t.codigo = 'TANQUE_GLP') e ON e.codigo = j.equipo;
    IF EXISTS (SELECT 1 FROM @t WHERE equipo_num IS NULL) THROW 50404, N'Uno de los tanques no existe.', 1;
    IF EXISTS (SELECT equipo_num FROM @t GROUP BY equipo_num HAVING COUNT(*) > 1) THROW 50400, N'Un tanque esta repetido.', 1;
    IF EXISTS (SELECT 1 FROM @t WHERE inicio < @inicio OR fin <= inicio OR fin > @fin OR (@fin IS NOT NULL AND inicio >= @fin))
        THROW 50400, N'Las horas de cada tanque deben estar dentro del descargue.', 1;
    IF EXISTS (SELECT 1 FROM @t WHERE caudal <= 0 OR caudal > 999999 OR caudal <> ROUND(caudal, 1)) THROW 50400, N'El caudal debe ser positivo, con un decimal.', 1;

    BEGIN TRANSACTION;
    DECLARE @bloqueo INT;
    EXEC @bloqueo = sys.sp_getapplock @Resource = N'gas.operacion', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
    IF @bloqueo < 0 THROW 50409, N'Otra persona esta guardando; intente de nuevo.', 1;

    DECLARE @id INT, @repetida BIT = 0, @previa_reemplaza INT;
    SELECT @id = descargue_id, @previa_reemplaza = reemplaza_a FROM gas.Descargues WHERE clave = @clave;
    IF @id IS NOT NULL
    BEGIN
        IF ISNULL(@previa_reemplaza, 0) <> ISNULL(@reemplaza_a, 0)
           OR NOT EXISTS (SELECT d.galones, d.propano_pct, s.inicio, s.fin, d.registrado_por
                          FROM gas.Descargues d JOIN planta.EstadosEquipo s ON s.descargue_id = d.descargue_id AND s.equipo_num = @cisterna
                          WHERE d.descargue_id = @id
                          INTERSECT
                          SELECT CAST(@galones AS DECIMAL(7, 1)), CAST(@propano_pct AS DECIMAL(4, 1)), @inicio, @fin, @actor_id)
            THROW 50409, N'Ese envio ya se guardo con otros datos.', 1;
        SET @repetida = 1;
    END
    ELSE
    BEGIN
        DECLARE @antes NVARCHAR(MAX), @ancla INT;
        IF @reemplaza_a IS NOT NULL
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM gas.Descargues WHERE descargue_id = @reemplaza_a) THROW 50404, N'El descargue no existe.', 1;
            IF EXISTS (SELECT 1 FROM gas.Descargues WHERE descargue_id = @reemplaza_a AND anulada_en IS NOT NULL)
                THROW 50409, N'El descargue ya esta anulado o reemplazado.', 1;
            SET @antes = (SELECT d.*, (SELECT * FROM gas.EstadosDetalle s WHERE s.descargue_id = d.descargue_id AND s.anulada_en IS NULL FOR JSON PATH) AS filas
                          FROM gas.Descargues d WHERE d.descargue_id = @reemplaza_a FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
            DECLARE @ant_inicio DATETIME2(3), @ant_fin DATETIME2(3);
            SELECT @ancla = estado_id, @ant_inicio = inicio, @ant_fin = fin FROM planta.EstadosEquipo
            WHERE descargue_id = @reemplaza_a AND equipo_num = @cisterna AND anulada_en IS NULL;
            -- @destinos NULL conserva los tanques del anterior: el inicio y el fin que coincidian con los suyos (o el fin abierto) siguen a los nuevos
            IF @destinos IS NULL
            BEGIN
                INSERT INTO @t (equipo_num, inicio, fin, caudal)
                SELECT equipo_num, IIF(inicio = @ant_inicio, @inicio, inicio), IIF(fin IS NULL OR fin = @ant_fin, @fin, fin), caudal_gal_h
                FROM planta.EstadosEquipo
                WHERE descargue_id = @reemplaza_a AND estado = 3 AND anulada_en IS NULL;
                IF EXISTS (SELECT 1 FROM @t WHERE inicio < @inicio OR fin <= inicio OR fin > @fin OR (@fin IS NOT NULL AND inicio >= @fin))
                    THROW 50400, N'Las horas de cada tanque deben estar dentro del descargue.', 1;
            END
            UPDATE planta.EstadosEquipo SET anulada_en = SYSUTCDATETIME(), anulada_por = @actor_id WHERE descargue_id = @reemplaza_a AND anulada_en IS NULL;
            UPDATE gas.Descargues SET anulada_en = SYSUTCDATETIME(), anulada_por = @actor_id WHERE descargue_id = @reemplaza_a;
        END

        IF EXISTS (SELECT 1 FROM planta.EstadosEquipo s WHERE s.equipo_num = @cisterna AND s.estado <> 3 AND s.anulada_en IS NULL
                   AND s.inicio < ISNULL(@fin, '9999-12-31') AND ISNULL(s.fin, '9999-12-31') > @inicio)
            THROW 50409, N'Se cruza con otro descargue.', 1;
        IF EXISTS (SELECT 1 FROM planta.EstadosEquipo s JOIN @t x ON x.equipo_num = s.equipo_num
                   WHERE s.estado = 3 AND s.tipo_evento = @recibe AND s.contraparte_num = @cisterna AND s.anulada_en IS NULL
                     AND s.inicio < ISNULL(x.fin, '9999-12-31') AND ISNULL(s.fin, '9999-12-31') > x.inicio)
            THROW 50409, N'Un tanque ya recibe de la cisterna en ese rango.', 1;
        IF EXISTS (SELECT 1 FROM planta.EstadosEquipo s JOIN @t x ON x.equipo_num = s.equipo_num
                   WHERE s.estado = 4 AND s.anulada_en IS NULL
                     AND s.inicio < ISNULL(x.fin, '9999-12-31') AND ISNULL(s.fin, '9999-12-31') > x.inicio)
            THROW 50409, N'Un tanque esta en mantenimiento en ese rango.', 1;

        INSERT INTO gas.Descargues (galones, propano_pct, registrado_por, clave, reemplaza_a) VALUES (@galones, @propano_pct, @actor_id, @clave, @reemplaza_a);
        SET @id = SCOPE_IDENTITY();
        INSERT INTO planta.EstadosEquipo (equipo_num, estado, inicio, fin, registrado_por, clave, descargue_id, reemplaza_a)
        VALUES (@cisterna, 1, @inicio, @fin, @actor_id, NEWID(), @id, @ancla);
        INSERT INTO planta.EstadosEquipo (equipo_num, estado, tipo_evento, contraparte_num, inicio, fin, caudal_gal_h, registrado_por, clave, descargue_id)
        SELECT equipo_num, 3, @recibe, @cisterna, inicio, fin, caudal, @actor_id, NEWID(), @id FROM @t;

        DECLARE @nuevo NVARCHAR(MAX) = (SELECT d.*, (SELECT * FROM gas.EstadosDetalle s WHERE s.descargue_id = d.descargue_id FOR JSON PATH) AS filas
                                        FROM gas.Descargues d WHERE d.descargue_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        SET @id_texto = CONVERT(NVARCHAR(20), @id);
        EXEC seguridad.auditar @actor_id, @username, @contexto, @accion, 'Descargues', @id_texto, @antes, @nuevo, NULL, @ip_origen;
    END
    COMMIT TRANSACTION;

    SELECT d.descargue_id, @inicio AS inicio, @fin AS fin, d.galones, d.propano_pct, d.registrado_por, d.registrado_en, d.reemplaza_a,
           d.anulada_en, d.anulada_por, @repetida AS repetida
    FROM gas.Descargues d WHERE d.descargue_id = @id;
    SELECT * FROM gas.EstadosDetalle WHERE descargue_id = @id AND anulada_en IS NULL ORDER BY inicio, estado_id;
END
GO
