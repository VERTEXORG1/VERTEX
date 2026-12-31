SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- ============================================================
-- R__seguridad.listar_secciones_permitidas.sql  (F07, esquema nuevo v2; requiere V073 seguridad.Permisos)
-- Dice que secciones (areas) puede ver un usuario. Solo lectura.
--   @usuario_id obligatorio; @seccion_codigo NULL = devuelve todas las secciones activas, o una sola.
--   V105: el area la da el ROL (seguridad.nivel_area >= VER); las filas de seccion del usuario solo cuentan en INSUMOS_GAS (ver nivel_area).
--   motivo: USUARIO_NO_VALIDO, ADMIN, ROL o SIN_PERMISO.
-- Devuelve por seccion: seccion_id, codigo, nombre, puede_ver (bit), motivo.
-- Re-ejecutable (CREATE OR ALTER). Solo se crea en VERTEX_V2.
-- ============================================================
CREATE OR ALTER PROCEDURE seguridad.listar_secciones_permitidas
    @usuario_id     UNIQUEIDENTIFIER,
    @seccion_codigo VARCHAR(30) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @seccion_codigo = NULLIF(UPPER(LTRIM(RTRIM(@seccion_codigo))), '');

    DECLARE @activo BIT = (SELECT activo FROM seguridad.Usuarios WHERE usuario_id = @usuario_id);
    DECLARE @es_admin BIT = CASE WHEN EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
                                              WHERE ur.usuario_id = @usuario_id AND r.codigo = 'ADMINISTRADOR') THEN 1 ELSE 0 END;

    SELECT x.seccion_id, x.codigo, x.nombre,
           CAST(CASE WHEN x.motivo IN ('ADMIN', 'ROL') THEN 1 ELSE 0 END AS BIT) AS puede_ver,
           x.motivo
    FROM (
        SELECT s.seccion_id, s.codigo, s.nombre, s.orden,
               CAST(CASE WHEN ISNULL(@activo, 0) = 0 THEN 'USUARIO_NO_VALIDO'
                         WHEN @es_admin = 1 THEN 'ADMIN'
                         WHEN seguridad.nivel_area(@usuario_id, s.codigo) <> 'NO' THEN 'ROL'
                         ELSE 'SIN_PERMISO' END AS VARCHAR(20)) AS motivo
        FROM planta.Secciones s
        WHERE s.activa = 1 AND (@seccion_codigo IS NULL OR s.codigo = @seccion_codigo)
    ) x
    ORDER BY x.orden, x.seccion_id;
END
GO
