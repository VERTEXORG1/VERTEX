SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__retencion.guardar_umbral_purga.sql  (F07, esquema nuevo v2; requiere V072 sistema.Parametros)
-- Version _v2 de sp_vx_retencion_umbral_guardar. Cambia el umbral de purga (parametro GLOBAL 'retencion_umbral_pct' de sistema.Parametros).
--   @umbral_pct NULL = "nunca" (se guarda vacio ''); si no, entero 50..95 (50400). @motivo obligatorio, 10 a 400 (50400).
--   Solo ADMINISTRADOR (50403). Audita RETENCION_UMBRAL_CAMBIAR en seguridad.Auditoria (entidad nueva 'Parametros') con antes y despues.
-- CORRIGE el defecto del original: este ya no consulta OBJECT_ID('dbo.ParametrosHistorial') (tras fusionar tablas devolvia NULL y
--   omitia el historial sin error). Aqui el historial ES la tabla: si el valor cambia se cierra la fila abierta y se abre otra con
--   valor_anterior, quien y motivo; la fila abierta falta = THROW 50404 (nada se omite en silencio).
-- Devuelve 1 fila: umbral_pct (NULL = nunca), actualizado_en, actualizado_por.
-- Re-ejecutable (CREATE OR ALTER). Solo se crea en VERTEX_V2.
-- ============================================================
CREATE OR ALTER PROCEDURE retencion.guardar_umbral_purga
    @umbral_pct INT           = NULL,
    @usuario_id UNIQUEIDENTIFIER,
    @motivo     NVARCHAR(400),
    @ip_origen  VARCHAR(45)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_texto NVARCHAR(200) = N'retencion_umbral_pct|GLOBAL|';
    DECLARE @username NVARCHAR(100), @es_admin BIT = 0, @contexto VARCHAR(20) = CASE DB_NAME() WHEN N'VERTEX_DEMO' THEN 'DEMO' ELSE 'REAL' END;
    SELECT @username = u.username, @es_admin = MAX(CASE WHEN r.codigo = 'ADMINISTRADOR' THEN 1 ELSE 0 END)
    FROM seguridad.Usuarios u
    LEFT JOIN seguridad.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    LEFT JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
    WHERE u.usuario_id = @usuario_id AND u.activo = 1
    GROUP BY u.username;
    IF @es_admin = 0
    BEGIN
        INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, detalle, ip_origen)
        VALUES (CASE WHEN @username IS NULL THEN NULL ELSE @usuario_id END, @username, 'RETENCION_UMBRAL_CAMBIAR', 'Parametros', @id_texto,
                'DENEGADO', @contexto, N'Solo un administrador puede hacer este cambio.', @ip_origen);
        THROW 50403, N'No tienes permiso para esta accion.', 1;
    END

    SET @motivo = LTRIM(RTRIM(ISNULL(@motivo, N'')));
    IF @umbral_pct IS NOT NULL AND @umbral_pct NOT BETWEEN 50 AND 95
        THROW 50400, N'El umbral debe estar entre 50 y 95, o ser "nunca".', 1;
    IF LEN(@motivo) < 10
        THROW 50400, N'Escribe el motivo del cambio (al menos 10 caracteres).', 1;

    BEGIN TRANSACTION;
    DECLARE @num INT, @antes NVARCHAR(1000), @desde_ant DATETIME2(3);
    SELECT @num = parametro_num, @antes = valor, @desde_ant = vigente_desde
    FROM sistema.Parametros WITH (UPDLOCK, HOLDLOCK)
    WHERE clave = 'retencion_umbral_pct' AND ambito = 'GLOBAL' AND ambito_id IS NULL AND vigente_hasta IS NULL;
    IF @num IS NULL
        THROW 50404, N'El ajuste no existe (falta migrar sistema.Parametros: V072).', 1;

    DECLARE @ahora DATETIME2(3) = SYSUTCDATETIME();
    DECLARE @nuevo NVARCHAR(20) = CASE WHEN @umbral_pct IS NULL THEN N'' ELSE CAST(@umbral_pct AS NVARCHAR(20)) END;

    IF ISNULL(@antes, N'') <> @nuevo
    BEGIN
        DECLARE @desde_nuevo DATETIME2(3) = CASE WHEN @desde_ant < @ahora THEN @ahora ELSE DATEADD(MILLISECOND, 1, @desde_ant) END;
        UPDATE sistema.Parametros SET vigente_hasta = @desde_nuevo WHERE parametro_num = @num;
        INSERT INTO sistema.Parametros (clave, ambito, ambito_id, valor, valor_anterior, vigente_desde, cambiado_por, motivo, descripcion, solo_lectura)
        SELECT clave, ambito, ambito_id, @nuevo, @antes, @desde_nuevo, @usuario_id, LEFT(@motivo, 300), descripcion, solo_lectura
        FROM sistema.Parametros WHERE parametro_num = @num;
    END

    DECLARE @a NVARCHAR(MAX) = (SELECT CASE WHEN @antes = N'' THEN NULL ELSE TRY_CAST(@antes AS INT) END AS umbral_pct FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    DECLARE @d NVARCHAR(MAX) = (SELECT @umbral_pct AS umbral_pct FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
    INSERT INTO seguridad.Auditoria (usuario_id, username, accion, entidad, entidad_id, resultado, contexto_bd, valor_anterior, valor_nuevo, detalle, motivo, ip_origen)
    VALUES (@usuario_id, @username, 'RETENCION_UMBRAL_CAMBIAR', 'Parametros', @id_texto, 'EXITO', @contexto, @a, @d, @motivo, @motivo, @ip_origen);
    COMMIT TRANSACTION;

    SELECT @umbral_pct AS umbral_pct, @ahora AS actualizado_en, @username AS actualizado_por;
END
GO
