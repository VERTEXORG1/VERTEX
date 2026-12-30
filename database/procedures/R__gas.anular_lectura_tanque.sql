SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- ============================================================
-- R__gas.anular_lectura_tanque.sql  (V109)
-- Anula una lectura vigente: solo marca anulada_en / anulada_por, no borra. Area INSUMOS_GAS con nivel EDITAR (50403).
-- 50400 dato no valido; 50404 la lectura no existe; 50409 ya anulada o reemplazada. Audita GAS_LECTURA_ANULAR (antes / despues).
-- REVERSA: DROP PROCEDURE gas.anular_lectura_tanque;
-- ============================================================
CREATE OR ALTER PROCEDURE gas.anular_lectura_tanque
    @actor_id   UNIQUEIDENTIFIER,
    @lectura_id BIGINT,
    @ip_origen  VARCHAR(45) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @id_texto NVARCHAR(400) = CONVERT(NVARCHAR(20), @lectura_id);
    -- Permiso del area (V105). verificar_actor solo mira roles o pestanas: aqui se deja el mismo rastro DENEGADO.
    DECLARE @contexto VARCHAR(20) = CASE WHEN DB_NAME() LIKE N'%DEMO' THEN 'DEMO' ELSE 'REAL' END;
    DECLARE @username NVARCHAR(200) = (SELECT username FROM seguridad.Usuarios WHERE usuario_id = @actor_id AND activo = 1);
    IF seguridad.nivel_area(@actor_id, 'INSUMOS_GAS') <> 'EDITAR'
    BEGIN
        INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @actor_id END, @username, 'GAS_LECTURA_ANULAR', 'LecturasTanque', @id_texto, 'DENEGADO', @contexto,
                N'Tu rol no puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END
    IF @lectura_id IS NULL THROW 50400, N'Indique la lectura que se anula.', 1;

    BEGIN TRANSACTION;
    DECLARE @equipo_num SMALLINT, @anulada DATETIME2(0);
    SELECT @equipo_num = equipo_num, @anulada = anulada_en FROM gas.LecturasTanque WITH (UPDLOCK, HOLDLOCK) WHERE lectura_id = @lectura_id;
    IF @equipo_num IS NULL THROW 50404, N'La lectura no existe.', 1;
    IF @anulada IS NOT NULL THROW 50409, N'La lectura ya esta anulada o reemplazada.', 1;

    DECLARE @antes NVARCHAR(MAX) = (SELECT l.lectura_id, e.codigo AS equipo, l.instante, l.nivel_izq, l.nivel_der, l.magnatel, l.presion_psi, l.temperatura_c,
            l.estimado, l.solo_compara, l.del_operario, l.origen, l.registrado_por, l.registrado_en, l.reemplaza_a, l.anulada_en, l.anulada_por
        FROM gas.LecturasTanque l JOIN planta.Equipos e ON e.equipo_num = l.equipo_num
        WHERE l.lectura_id = @lectura_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    UPDATE gas.LecturasTanque SET anulada_en = SYSUTCDATETIME(), anulada_por = @actor_id WHERE lectura_id = @lectura_id;
    DECLARE @nuevo NVARCHAR(MAX) = (SELECT l.lectura_id, e.codigo AS equipo, l.instante, l.nivel_izq, l.nivel_der, l.magnatel, l.presion_psi, l.temperatura_c,
            l.estimado, l.solo_compara, l.del_operario, l.origen, l.registrado_por, l.registrado_en, l.reemplaza_a, l.anulada_en, l.anulada_por
        FROM gas.LecturasTanque l JOIN planta.Equipos e ON e.equipo_num = l.equipo_num
        WHERE l.lectura_id = @lectura_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    SET @id_texto = CONCAT((SELECT codigo FROM planta.Equipos WHERE equipo_num = @equipo_num), N' ', @lectura_id);
    EXEC seguridad.auditar @actor_id, @username, @contexto, 'GAS_LECTURA_ANULAR', 'LecturasTanque', @id_texto, @antes, @nuevo, NULL, @ip_origen;
    COMMIT TRANSACTION;
    SELECT l.lectura_id, e.codigo AS equipo_codigo, l.instante, l.nivel_izq, l.nivel_der, l.magnatel, l.presion_psi, l.temperatura_c,
           l.estimado, l.solo_compara, l.del_operario, l.origen, l.registrado_por, l.registrado_en, l.reemplaza_a, l.anulada_en, l.anulada_por, CAST(0 AS BIT) AS repetida
    FROM gas.LecturasTanque l JOIN planta.Equipos e ON e.equipo_num = l.equipo_num
    WHERE l.lectura_id = @lectura_id;
END
GO
