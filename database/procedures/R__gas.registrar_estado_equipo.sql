SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.registrar_estado_equipo.sql  (V110/V111)
-- Anota un estado (1 Activo, 2 Inactivo, 3 Evento, 4 Mantenimiento) de un equipo de la estacion de GLP o que gasta GLP. Area INSUMOS_GAS EDITAR (50403). Horas en UTC.
-- ESTADOS (1, 2, 4): tramos sin solape por equipo. El nuevo corta en @inicio al tramo que lo cubre y hereda su fin; si nada lo cubre, llega hasta el
--   siguiente tramo. Asi un dato con hora anterior queda entre los dos y un cambio programado (@inicio futuro) cierra el actual a esa hora.
--   @fin solo se admite si ningun tramo cubre @inicio (o si es igual al fin del que lo cubre): no se parte un tramo en tres.
-- EVENTOS (3): pista aparte, no cierran estados; dos del mismo tipo y contraparte no se pueden solapar. Se terminan corrigiendolos con @fin.
-- MANTENIMIENTO (4) y EVENTOS (3) del mismo equipo no se pueden cruzar (50409), tampoco al alargar el tramo previo en una correccion.
-- La cisterna solo admite eventos aqui: sus tramos son los descargues (gas.registrar_descargue).
-- @reemplaza_a: correccion (usar gas.corregir_estado_equipo). Anula la fila y guarda otra; si la anterior estaba pegada a un tramo previo, ese tramo sigue pegado.
-- 50400 dato no valido; 50404 no existe; 50409 solape, fila ya anulada o clave usada con otros datos. Repetir la clave devuelve la fila (repetida = 1).
-- Audita GAS_ESTADO_REGISTRAR o GAS_ESTADO_CORREGIR. REVERSA: DROP PROCEDURE gas.registrar_estado_equipo;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.registrar_estado_equipo
    @actor_id           UNIQUEIDENTIFIER,
    @equipo_codigo      VARCHAR(30),
    @estado             TINYINT,
    @inicio             DATETIME2(3),
    @clave              UNIQUEIDENTIFIER,
    @fin                DATETIME2(3)   = NULL,
    @tipo_evento        VARCHAR(80)    = NULL,
    @contraparte_codigo VARCHAR(30)    = NULL,
    @consumo_m3h        DECIMAL(9, 3)  = NULL,
    @porcentaje         DECIMAL(9, 3)  = NULL,
    @caudal_gal_h       DECIMAL(12, 3) = NULL,
    @ip_origen          VARCHAR(45)    = NULL,
    @reemplaza_a        INT            = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @equipo_codigo = UPPER(NULLIF(LTRIM(RTRIM(@equipo_codigo)), ''));
    SET @contraparte_codigo = UPPER(NULLIF(LTRIM(RTRIM(@contraparte_codigo)), ''));
    SET @tipo_evento = UPPER(NULLIF(LTRIM(RTRIM(@tipo_evento)), ''));
    IF @porcentaje = 100 SET @porcentaje = NULL;
    DECLARE @accion VARCHAR(40) = CASE WHEN @reemplaza_a IS NULL THEN 'GAS_ESTADO_REGISTRAR' ELSE 'GAS_ESTADO_CORREGIR' END;
    DECLARE @contexto VARCHAR(20) = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @username NVARCHAR(200) = (SELECT username FROM seguridad.Usuarios WHERE usuario_id = @actor_id AND activo = 1);
    IF seguridad.nivel_area(@actor_id, 'INSUMOS_GAS') <> 'EDITAR'
    BEGIN
        INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @actor_id END, @username, @accion, 'EstadosEquipo', @equipo_codigo, 'DENEGADO', @contexto,
                N'Tu rol no puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END

    DECLARE @equipo_num SMALLINT, @contraparte_num SMALLINT, @tipo_id SMALLINT;
    SELECT @equipo_num = e.equipo_num
    FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
    WHERE e.codigo = @equipo_codigo AND t.codigo IN ('TANQUE_GLP', 'BOMBA_GLP', 'CISTERNA_GLP', 'ATOMIZADOR', 'HORNO', 'SECADERO');
    IF @equipo_num IS NULL THROW 50404, N'El equipo no existe o no es de la estacion de GLP.', 1;
    IF @contraparte_codigo IS NOT NULL
    BEGIN
        SELECT @contraparte_num = e.equipo_num
        FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
        WHERE e.codigo = @contraparte_codigo AND t.codigo IN ('TANQUE_GLP', 'BOMBA_GLP', 'CISTERNA_GLP', 'ATOMIZADOR', 'HORNO', 'SECADERO');
        IF @contraparte_num IS NULL THROW 50404, N'La contraparte no existe.', 1;
        IF @contraparte_num = @equipo_num THROW 50400, N'La contraparte no puede ser el mismo equipo.', 1;
    END
    IF @estado IS NULL OR @estado NOT IN (1, 2, 3, 4) THROW 50400, N'El estado no es valido.', 1;
    IF @estado = 3
    BEGIN
        SELECT @tipo_id = catalogo_id FROM sistema.Catalogos WHERE catalogo = 'TIPO_EVENTO' AND codigo = @tipo_evento;
        IF @tipo_id IS NULL THROW 50400, N'Indique un tipo de evento valido.', 1;
    END
    ELSE IF @tipo_evento IS NOT NULL OR @contraparte_codigo IS NOT NULL
        THROW 50400, N'Solo los eventos llevan tipo y contraparte.', 1;
    IF @estado <> 3 AND EXISTS (SELECT 1 FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
                                WHERE e.equipo_num = @equipo_num AND t.codigo = 'CISTERNA_GLP')
        THROW 50400, N'La cisterna se anota con un descargue.', 1;
    IF @inicio IS NULL THROW 50400, N'Indique la fecha y hora de inicio.', 1;
    IF @fin <= @inicio THROW 50400, N'El fin debe ser posterior al inicio.', 1;
    IF @clave IS NULL THROW 50400, N'Falta la clave del envio.', 1;
    IF @porcentaje IS NOT NULL AND (@estado <> 1 OR @porcentaje NOT BETWEEN 1 AND 99.9 OR @porcentaje <> ROUND(@porcentaje, 1))
        THROW 50400, N'El porcentaje va solo en un equipo activo, entre 1 y 100, con un decimal.', 1;
    IF @consumo_m3h NOT BETWEEN 1 AND 2000 OR @consumo_m3h <> ROUND(@consumo_m3h, 1) THROW 50400, N'El consumo debe estar entre 1 y 2000, con un decimal.', 1;
    IF @caudal_gal_h <= 0 OR @caudal_gal_h > 999999 OR @caudal_gal_h <> ROUND(@caudal_gal_h, 1) THROW 50400, N'El caudal debe ser positivo, con un decimal.', 1;

    BEGIN TRANSACTION;
    DECLARE @bloqueo INT;
    EXEC @bloqueo = sys.sp_getapplock @Resource = N'gas.operacion', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
    IF @bloqueo < 0 THROW 50409, N'Otra persona esta guardando; intente de nuevo.', 1;

    DECLARE @id INT, @previa_reemplaza INT;
    SELECT @id = estado_id, @previa_reemplaza = reemplaza_a FROM planta.EstadosEquipo WHERE clave = @clave;
    IF @id IS NOT NULL
    BEGIN
        -- el fin no se compara: un cambio posterior pudo cerrar el tramo
        IF ISNULL(@previa_reemplaza, 0) <> ISNULL(@reemplaza_a, 0)
           OR NOT EXISTS (SELECT s.equipo_num, s.estado, s.tipo_evento, s.contraparte_num, s.inicio, s.consumo_m3h, s.porcentaje, s.caudal_gal_h, s.registrado_por
                          FROM planta.EstadosEquipo s WHERE s.estado_id = @id
                          INTERSECT
                          SELECT @equipo_num, @estado, @tipo_id, @contraparte_num, @inicio, CAST(@consumo_m3h AS DECIMAL(6, 1)),
                                 CAST(@porcentaje AS DECIMAL(4, 1)), CAST(@caudal_gal_h AS DECIMAL(7, 1)), @actor_id)
            THROW 50409, N'Ese envio ya se guardo con otros datos.', 1;
        COMMIT TRANSACTION;
        SELECT d.*, CAST(1 AS BIT) AS repetida FROM gas.EstadosDetalle d WHERE d.estado_id = @id;
        RETURN;
    END

    DECLARE @antes NVARCHAR(MAX), @fin_nuevo DATETIME2(3) = @fin, @descargue INT, @previo INT, @previo_inicio DATETIME2(3);
    IF @reemplaza_a IS NOT NULL
    BEGIN
        DECLARE @v_equipo SMALLINT, @v_estado TINYINT, @v_inicio DATETIME2(3), @v_anulada DATETIME2(3);
        SELECT @v_equipo = equipo_num, @v_estado = estado, @v_inicio = inicio, @v_anulada = anulada_en, @descargue = descargue_id
        FROM planta.EstadosEquipo WHERE estado_id = @reemplaza_a;
        IF @v_equipo IS NULL THROW 50404, N'El registro no existe.', 1;
        IF @v_anulada IS NOT NULL THROW 50409, N'El registro ya esta anulado o reemplazado.', 1;
        IF @v_equipo <> @equipo_num THROW 50400, N'La correccion no cambia de equipo.', 1;
        IF IIF(@v_estado = 3, 1, 0) <> IIF(@estado = 3, 1, 0) THROW 50400, N'Para pasar de estado a evento, anule y registre de nuevo.', 1;
        IF @descargue IS NOT NULL AND EXISTS (SELECT 1 FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
                                               WHERE e.equipo_num = @equipo_num AND t.codigo = 'CISTERNA_GLP')
            THROW 50409, N'Ese registro es de un descargue: corrija el descargue.', 1;
        SET @antes = (SELECT * FROM gas.EstadosDetalle WHERE estado_id = @reemplaza_a FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        UPDATE planta.EstadosEquipo SET anulada_en = SYSUTCDATETIME(), anulada_por = @actor_id WHERE estado_id = @reemplaza_a;
        IF @estado <> 3
        BEGIN
            SELECT @previo = estado_id, @previo_inicio = inicio FROM planta.EstadosEquipo
            WHERE equipo_num = @equipo_num AND estado <> 3 AND anulada_en IS NULL AND fin = @v_inicio;
            IF @fin IS NULL AND EXISTS (SELECT 1 FROM planta.EstadosEquipo WHERE equipo_num = @equipo_num AND estado <> 3 AND anulada_en IS NULL AND inicio > @inicio)
                THROW 50409, N'Hay un cambio posterior: indique el fin.', 1;
            IF @previo IS NOT NULL
            BEGIN
                IF @inicio <= @previo_inicio THROW 50409, N'Ese inicio se cruza con el tramo anterior.', 1;
                -- Si el previo es Mantenimiento y se alarga, lo que gana no puede cruzar un evento
                IF @inicio > @v_inicio
                   AND EXISTS (SELECT 1 FROM planta.EstadosEquipo WHERE estado_id = @previo AND estado = 4)
                   AND EXISTS (SELECT 1 FROM planta.EstadosEquipo s WHERE s.equipo_num = @equipo_num AND s.estado = 3 AND s.anulada_en IS NULL
                               AND s.inicio < @inicio AND ISNULL(s.fin, '9999-12-31') > @v_inicio)
                    THROW 50409, N'El mantenimiento anterior se cruzaria con un evento.', 1;
                UPDATE planta.EstadosEquipo SET fin = @inicio WHERE estado_id = @previo;
            END
        END
    END
    ELSE IF @estado <> 3
    BEGIN
        IF EXISTS (SELECT 1 FROM planta.EstadosEquipo WHERE equipo_num = @equipo_num AND estado <> 3 AND anulada_en IS NULL AND inicio = @inicio)
            THROW 50409, N'Ya hay un cambio a esa hora: corrijalo.', 1;
        DECLARE @cubre_fin DATETIME2(3), @siguiente DATETIME2(3);
        SELECT @previo = estado_id, @cubre_fin = fin FROM planta.EstadosEquipo
        WHERE equipo_num = @equipo_num AND estado <> 3 AND anulada_en IS NULL AND inicio < @inicio AND (fin IS NULL OR fin > @inicio);
        IF @previo IS NOT NULL
        BEGIN
            IF @fin IS NOT NULL AND (@cubre_fin IS NULL OR @fin <> @cubre_fin) THROW 50409, N'Ese rango se cruza con otro registro.', 1;
            SET @fin_nuevo = @cubre_fin;
            SET @antes = (SELECT * FROM gas.EstadosDetalle WHERE estado_id = @previo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
            UPDATE planta.EstadosEquipo SET fin = @inicio WHERE estado_id = @previo;
        END
        ELSE
        BEGIN
            SELECT @siguiente = MIN(inicio) FROM planta.EstadosEquipo WHERE equipo_num = @equipo_num AND estado <> 3 AND anulada_en IS NULL AND inicio > @inicio;
            SET @fin_nuevo = ISNULL(@fin, @siguiente);
        END
    END

    -- Solape en la misma pista (el equipo y contraparte de un evento pueden ser NULL)
    IF EXISTS (SELECT 1 FROM planta.EstadosEquipo s
               WHERE s.equipo_num = @equipo_num AND s.anulada_en IS NULL
                 AND ((@estado <> 3 AND s.estado <> 3)
                      OR (@estado = 3 AND s.estado = 3 AND s.tipo_evento = @tipo_id AND ISNULL(s.contraparte_num, -1) = ISNULL(@contraparte_num, -1)))
                 AND s.inicio < ISNULL(@fin_nuevo, '9999-12-31') AND ISNULL(s.fin, '9999-12-31') > @inicio)
        THROW 50409, N'Ese rango se cruza con otro registro.', 1;
    -- Mantenimiento y eventos se excluyen en el mismo equipo (con el fin definitivo)
    IF EXISTS (SELECT 1 FROM planta.EstadosEquipo s
               WHERE s.equipo_num = @equipo_num AND s.anulada_en IS NULL
                 AND ((@estado = 3 AND s.estado = 4) OR (@estado = 4 AND s.estado = 3))
                 AND s.inicio < ISNULL(@fin_nuevo, '9999-12-31') AND ISNULL(s.fin, '9999-12-31') > @inicio)
        THROW 50409, N'Un mantenimiento y un evento no pueden cruzarse en el mismo equipo.', 1;

    INSERT INTO planta.EstadosEquipo (equipo_num, estado, tipo_evento, contraparte_num, inicio, fin, registrado_por, clave,
                                      consumo_m3h, porcentaje, caudal_gal_h, descargue_id, reemplaza_a)
    VALUES (@equipo_num, @estado, @tipo_id, @contraparte_num, @inicio, @fin_nuevo, @actor_id, @clave,
            @consumo_m3h, @porcentaje, @caudal_gal_h, @descargue, @reemplaza_a);
    SET @id = SCOPE_IDENTITY();
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT * FROM gas.EstadosDetalle WHERE estado_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @entidad_id NVARCHAR(400) = CONCAT(@equipo_codigo, N' ', @id);
    EXEC seguridad.auditar @actor_id, @username, @contexto, @accion, 'EstadosEquipo', @entidad_id, @antes, @nuevo, NULL, @ip_origen;
    COMMIT TRANSACTION;
    SELECT d.*, CAST(0 AS BIT) AS repetida FROM gas.EstadosDetalle d WHERE d.estado_id = @id;
END
GO
