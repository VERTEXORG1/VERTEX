SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.corregir_lectura_tanque.sql  (V109)
-- Corrige una lectura vigente: en una transaccion anula la anterior e inserta otra con los valores nuevos COMPLETOS (reemplaza_a). El equipo se conserva.
-- Nunca borra ni sobrescribe mediciones. Area INSUMOS_GAS con nivel EDITAR (50403). Horas en UTC.
-- 50400 dato no valido; 50404 la lectura no existe; 50409 ya anulada o reemplazada, o clave usada con otros datos. Repetir la clave con los mismos datos
-- devuelve la fila guardada (repetida = 1) sin auditar. Audita GAS_LECTURA_CORREGIR (antes / despues). REVERSA: DROP PROCEDURE gas.corregir_lectura_tanque;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.corregir_lectura_tanque
    @actor_id      UNIQUEIDENTIFIER,
    @lectura_id    BIGINT,
    @instante      DATETIME2(0),
    @origen        VARCHAR(20),
    @clave         UNIQUEIDENTIFIER,
    @nivel_izq     DECIMAL(9, 3)    = NULL,
    @nivel_der     DECIMAL(9, 3)    = NULL,
    @magnatel      DECIMAL(9, 3)    = NULL,
    @presion_psi   DECIMAL(9, 3)    = NULL,
    @temperatura_c DECIMAL(9, 3)    = NULL,
    @estimado      BIT              = 0,
    @ip_origen     VARCHAR(45)      = NULL,
    @solo_compara  BIT              = NULL,
    @del_operario  BIT              = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @origen = UPPER(LTRIM(RTRIM(@origen)));
    SET @estimado = ISNULL(@estimado, 0);
    DECLARE @id_texto NVARCHAR(400) = CONVERT(NVARCHAR(20), @lectura_id);
    -- @solo_compara o @del_operario NULL (quien no los envia) conservan los de la lectura que se corrige
    IF @solo_compara IS NULL SET @solo_compara = ISNULL((SELECT solo_compara FROM gas.LecturasTanque WHERE lectura_id = @lectura_id), 0);
    IF @del_operario IS NULL SET @del_operario = ISNULL((SELECT del_operario FROM gas.LecturasTanque WHERE lectura_id = @lectura_id), 0);
    -- Permiso del area (V105). verificar_actor solo mira roles o pestanas: aqui se deja el mismo rastro DENEGADO.
    DECLARE @contexto VARCHAR(20) = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @username NVARCHAR(200) = (SELECT username FROM seguridad.Usuarios WHERE usuario_id = @actor_id AND activo = 1);
    IF seguridad.nivel_area(@actor_id, 'INSUMOS_GAS') <> 'EDITAR'
    BEGIN
        INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @actor_id END, @username, 'GAS_LECTURA_CORREGIR', 'LecturasTanque', @id_texto, 'DENEGADO', @contexto,
                N'Tu rol no puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END
    IF @lectura_id IS NULL THROW 50400, N'Indique la lectura que se corrige.', 1;
    IF @instante IS NULL THROW 50400, N'Indique la fecha y hora de la lectura.', 1;
    IF @clave IS NULL THROW 50400, N'Falta la clave del envio.', 1;
    IF @instante > DATEADD(MINUTE, 5, SYSUTCDATETIME()) THROW 50400, N'La fecha de la lectura no puede ser futura.', 1;
    IF @origen IS NULL OR @origen NOT IN ('PAGINA', 'CHAT') THROW 50400, N'El origen debe ser PAGINA o CHAT.', 1;
    IF @nivel_izq IS NULL AND @nivel_der IS NULL AND @magnatel IS NULL AND @presion_psi IS NULL AND @temperatura_c IS NULL
        THROW 50400, N'Anote al menos una medicion.', 1;
    IF @nivel_izq NOT BETWEEN 1 AND 99 THROW 50400, N'El nivel izquierdo debe estar entre 1 y 99.', 1;
    IF @nivel_der NOT BETWEEN 1 AND 99 THROW 50400, N'El nivel derecho debe estar entre 1 y 99.', 1;
    IF @magnatel NOT BETWEEN 1 AND 99 THROW 50400, N'El magnatel debe estar entre 1 y 99.', 1;
    IF @presion_psi NOT BETWEEN 1 AND 250 THROW 50400, N'La presion debe estar entre 1 y 250 psi.', 1;
    IF @temperatura_c NOT BETWEEN -10 AND 60 THROW 50400, N'La temperatura debe estar entre -10 y 60 grados.', 1;
    IF @nivel_izq <> ROUND(@nivel_izq, 1) OR @nivel_der <> ROUND(@nivel_der, 1) OR @magnatel <> ROUND(@magnatel, 1)
       OR @presion_psi <> ROUND(@presion_psi, 1) OR @temperatura_c <> ROUND(@temperatura_c, 1)
        THROW 50400, N'Las mediciones admiten un solo decimal.', 1;

    BEGIN TRANSACTION;
    -- La clave se mira primero: en un reintento la anterior ya esta reemplazada
    DECLARE @previa BIGINT, @previa_reemplaza BIGINT, @equipo_num SMALLINT;
    SELECT @previa = lectura_id, @previa_reemplaza = reemplaza_a, @equipo_num = equipo_num
    FROM gas.LecturasTanque WITH (UPDLOCK, HOLDLOCK) WHERE clave = @clave;
    IF @previa IS NOT NULL
    BEGIN
        IF ISNULL(@previa_reemplaza, 0) <> @lectura_id
           OR NOT EXISTS (SELECT l.equipo_num, l.instante, l.nivel_izq, l.nivel_der, l.magnatel, l.presion_psi, l.temperatura_c, l.estimado, l.solo_compara, l.del_operario, l.origen, l.registrado_por
                          FROM gas.LecturasTanque l WHERE l.lectura_id = @previa
                          INTERSECT
                          SELECT @equipo_num, @instante, CAST(@nivel_izq AS DECIMAL(4, 1)), CAST(@nivel_der AS DECIMAL(4, 1)), CAST(@magnatel AS DECIMAL(4, 1)),
                                 CAST(@presion_psi AS DECIMAL(5, 1)), CAST(@temperatura_c AS DECIMAL(4, 1)), @estimado, @solo_compara, @del_operario, CAST(@origen AS VARCHAR(10)), @actor_id)
            THROW 50409, N'Ese envio ya se guardo con otros datos.', 1;
        COMMIT TRANSACTION;
        SELECT l.lectura_id, e.codigo AS equipo_codigo, l.instante, l.nivel_izq, l.nivel_der, l.magnatel, l.presion_psi, l.temperatura_c,
               l.estimado, l.solo_compara, l.del_operario, l.origen, l.registrado_por, l.registrado_en, l.reemplaza_a, l.anulada_en, l.anulada_por, CAST(1 AS BIT) AS repetida
        FROM gas.LecturasTanque l JOIN planta.Equipos e ON e.equipo_num = l.equipo_num
        WHERE l.lectura_id = @previa;
        RETURN;
    END

    DECLARE @existe BIT = 0, @anulada DATETIME2(0);
    SELECT @existe = 1, @equipo_num = equipo_num, @anulada = anulada_en
    FROM gas.LecturasTanque WITH (UPDLOCK, HOLDLOCK) WHERE lectura_id = @lectura_id;
    IF @existe = 0 THROW 50404, N'La lectura no existe.', 1;
    IF @anulada IS NOT NULL THROW 50409, N'La lectura ya esta anulada o reemplazada.', 1;

    DECLARE @antes NVARCHAR(MAX) = (SELECT l.lectura_id, e.codigo AS equipo, l.instante, l.nivel_izq, l.nivel_der, l.magnatel, l.presion_psi, l.temperatura_c,
            l.estimado, l.solo_compara, l.del_operario, l.origen, l.registrado_por, l.registrado_en, l.reemplaza_a, l.anulada_en, l.anulada_por
        FROM gas.LecturasTanque l JOIN planta.Equipos e ON e.equipo_num = l.equipo_num
        WHERE l.lectura_id = @lectura_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    UPDATE gas.LecturasTanque SET anulada_en = SYSUTCDATETIME(), anulada_por = @actor_id WHERE lectura_id = @lectura_id;
    INSERT INTO gas.LecturasTanque (equipo_num, instante, nivel_izq, nivel_der, magnatel, presion_psi, temperatura_c, estimado, solo_compara, del_operario, origen, registrado_por, clave, reemplaza_a)
    VALUES (@equipo_num, @instante, @nivel_izq, @nivel_der, @magnatel, @presion_psi, @temperatura_c, @estimado, @solo_compara, @del_operario, @origen, @actor_id, @clave, @lectura_id);
    DECLARE @id BIGINT = SCOPE_IDENTITY();
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT l.lectura_id, e.codigo AS equipo, l.instante, l.nivel_izq, l.nivel_der, l.magnatel, l.presion_psi, l.temperatura_c,
            l.estimado, l.solo_compara, l.del_operario, l.origen, l.registrado_por, l.registrado_en, l.reemplaza_a, l.anulada_en, l.anulada_por
        FROM gas.LecturasTanque l JOIN planta.Equipos e ON e.equipo_num = l.equipo_num
        WHERE l.lectura_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    SET @id_texto = CONCAT((SELECT codigo FROM planta.Equipos WHERE equipo_num = @equipo_num), N' ', @lectura_id);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'GAS_LECTURA_CORREGIR', 'LecturasTanque', @id_texto, @antes, @nuevo, NULL, @ip_origen;
    COMMIT TRANSACTION;
    SELECT l.lectura_id, e.codigo AS equipo_codigo, l.instante, l.nivel_izq, l.nivel_der, l.magnatel, l.presion_psi, l.temperatura_c,
           l.estimado, l.solo_compara, l.del_operario, l.origen, l.registrado_por, l.registrado_en, l.reemplaza_a, l.anulada_en, l.anulada_por, CAST(0 AS BIT) AS repetida
    FROM gas.LecturasTanque l JOIN planta.Equipos e ON e.equipo_num = l.equipo_num
    WHERE l.lectura_id = @id;
END
GO
