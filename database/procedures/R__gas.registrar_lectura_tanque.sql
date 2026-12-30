SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.registrar_lectura_tanque.sql  (V109)
-- Anota una lectura de un tanque o de la cisterna de GLP (gas.LecturasTanque). Area INSUMOS_GAS con nivel EDITAR (50403). Horas en UTC.
-- 50400 dato no valido; 50404 el equipo no existe; 50409 la clave ya se uso con otros datos. Repetir la clave con los mismos datos devuelve la fila
-- guardada (repetida = 1) sin duplicar ni auditar. @del_operario = 1: la leyo el operario (distinto de @solo_compara). Audita GAS_LECTURA_REGISTRAR. REVERSA: DROP PROCEDURE gas.registrar_lectura_tanque;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.registrar_lectura_tanque
    @actor_id      UNIQUEIDENTIFIER,
    @equipo_codigo VARCHAR(30),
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
    @solo_compara  BIT              = 0,
    @del_operario  BIT              = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @equipo_codigo = UPPER(NULLIF(LTRIM(RTRIM(@equipo_codigo)), ''));
    SET @origen = UPPER(LTRIM(RTRIM(@origen)));
    SET @estimado = ISNULL(@estimado, 0);
    SET @solo_compara = ISNULL(@solo_compara, 0);
    SET @del_operario = ISNULL(@del_operario, 0);
    -- Permiso del area (V105). verificar_actor solo mira roles o pestanas: aqui se deja el mismo rastro DENEGADO.
    DECLARE @contexto VARCHAR(20) = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @username NVARCHAR(200) = (SELECT username FROM seguridad.Usuarios WHERE usuario_id = @actor_id AND activo = 1);
    IF seguridad.nivel_area(@actor_id, 'INSUMOS_GAS') <> 'EDITAR'
    BEGIN
        INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @actor_id END, @username, 'GAS_LECTURA_REGISTRAR', 'LecturasTanque', @equipo_codigo, 'DENEGADO', @contexto,
                N'Tu rol no puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END
    DECLARE @equipo_num SMALLINT, @tipo VARCHAR(50);
    SELECT @equipo_num = e.equipo_num, @tipo = t.codigo
    FROM planta.Equipos e JOIN planta.TiposEquipo t ON t.tipo_equipo_num = e.tipo_equipo_num
    WHERE e.codigo = @equipo_codigo;
    IF @equipo_num IS NULL THROW 50404, N'El equipo no existe.', 1;
    IF @tipo NOT IN ('TANQUE_GLP', 'CISTERNA_GLP') THROW 50400, N'Solo los tanques y la cisterna de GLP llevan lecturas.', 1;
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
    DECLARE @previa BIGINT, @previa_reemplaza BIGINT;
    SELECT @previa = lectura_id, @previa_reemplaza = reemplaza_a FROM gas.LecturasTanque WITH (UPDLOCK, HOLDLOCK) WHERE clave = @clave;
    IF @previa IS NOT NULL
    BEGIN
        IF @previa_reemplaza IS NOT NULL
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

    INSERT INTO gas.LecturasTanque (equipo_num, instante, nivel_izq, nivel_der, magnatel, presion_psi, temperatura_c, estimado, solo_compara, del_operario, origen, registrado_por, clave, reemplaza_a)
    VALUES (@equipo_num, @instante, @nivel_izq, @nivel_der, @magnatel, @presion_psi, @temperatura_c, @estimado, @solo_compara, @del_operario, @origen, @actor_id, @clave, NULL);
    DECLARE @id BIGINT = SCOPE_IDENTITY();
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT l.lectura_id, e.codigo AS equipo, l.instante, l.nivel_izq, l.nivel_der, l.magnatel, l.presion_psi, l.temperatura_c,
            l.estimado, l.solo_compara, l.del_operario, l.origen, l.registrado_por, l.registrado_en, l.reemplaza_a, l.anulada_en, l.anulada_por
        FROM gas.LecturasTanque l JOIN planta.Equipos e ON e.equipo_num = l.equipo_num
        WHERE l.lectura_id = @id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @entidad_id NVARCHAR(400) = CONCAT(@equipo_codigo, N' ', @id);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'GAS_LECTURA_REGISTRAR', 'LecturasTanque', @entidad_id, NULL, @nuevo, NULL, @ip_origen;
    COMMIT TRANSACTION;
    SELECT l.lectura_id, e.codigo AS equipo_codigo, l.instante, l.nivel_izq, l.nivel_der, l.magnatel, l.presion_psi, l.temperatura_c,
           l.estimado, l.solo_compara, l.del_operario, l.origen, l.registrado_por, l.registrado_en, l.reemplaza_a, l.anulada_en, l.anulada_por, CAST(0 AS BIT) AS repetida
    FROM gas.LecturasTanque l JOIN planta.Equipos e ON e.equipo_num = l.equipo_num
    WHERE l.lectura_id = @id;
END
GO
