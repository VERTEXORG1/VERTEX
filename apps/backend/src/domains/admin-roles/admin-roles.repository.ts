import sql from 'mssql';
import { ejecutarConsulta, ejecutarSp, escritura } from '../admin-planta/admin-planta.db';

/*
 * Matriz de permisos por pestaña (V028). Lectura: seguridad.listar_permisos_pestana + sistema.Catalogos PESTANA +
 * seguridad.UsuarioRoles/seguridad.Roles + seguridad.Permisos (accion VER_COSTOS por rol). Escritura: seguridad.guardar_permisos_pestana (todo o nada).
 */

type Fila = Record<string, unknown>;

/** usuario_id, username, es_admin, pestana, nivel (NULL = sin fila), orden — todos los usuarios activos */
export const leerMatriz = async (): Promise<Fila[]> =>
  (await ejecutarSp('seguridad.listar_permisos_pestana', [['usuario_objetivo_id', sql.UniqueIdentifier, null]])).recordset;

export const leerPestanas = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT codigo, nombre, orden
    FROM sistema.Catalogos
    WHERE catalogo = 'PESTANA' AND activo = 1
    ORDER BY orden`);

/** Un registro por usuario y rol: código del rol y si ese rol otorga VER_COSTOS */
export const leerRolesUsuarios = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT ur.usuario_id, r.codigo AS rol,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM seguridad.Permisos p
                                  WHERE p.rol_id = r.rol_id AND p.accion = 'VER_COSTOS' AND p.nivel = 'EDITAR') THEN 1 ELSE 0 END AS BIT) AS ver_costos
    FROM seguridad.UsuarioRoles ur
    JOIN seguridad.Roles r ON r.rol_id = ur.rol_id`);

export const guardarMatriz = async (
  actorId: string,
  usuarioId: string,
  motivo: string,
  matrizJson: string,
  ip: string | null,
): Promise<void> => {
  await ejecutarSp('seguridad.guardar_permisos_pestana', [
    ...escritura(actorId, ip),
    ['usuario_objetivo_id', sql.UniqueIdentifier, usuarioId],
    ['motivo', sql.NVarChar(300), motivo],
    ['matriz_json', sql.NVarChar(sql.MAX), matrizJson],
  ]);
};

/** Por usuario activo y pestaña: nivel EFECTIVO (seguridad.nivel_pestana) y si tiene fila propia */
export const leerEfectivos = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT u.usuario_id, c.codigo AS pestana, seguridad.nivel_pestana(u.usuario_id, c.codigo) AS nivel,
           CAST(seguridad.tiene_accion(u.usuario_id, 'CARGAR_ORDENES_MANT') AS BIT) AS cargar_ordenes,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM seguridad.Permisos p WHERE p.usuario_id = u.usuario_id AND p.pestana = c.codigo) THEN 1 ELSE 0 END AS BIT) AS propio
    FROM seguridad.Usuarios u
    CROSS JOIN sistema.Catalogos c
    WHERE u.activo = 1 AND c.catalogo = 'PESTANA' AND c.activo = 1`);

/** Roles activos y su nivel guardado por pestaña (pestana NULL = el rol no tiene filas) */
export const leerRoles = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT r.codigo, r.nombre, p.pestana, p.nivel,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM seguridad.Permisos v WHERE v.rol_id = r.rol_id AND v.accion = 'VER_COSTOS' AND v.nivel = 'EDITAR') THEN 1 ELSE 0 END AS BIT) AS ver_costos,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM seguridad.Permisos c WHERE c.rol_id = r.rol_id AND c.accion = 'CARGAR_ORDENES_MANT' AND c.nivel = 'EDITAR') THEN 1 ELSE 0 END AS BIT) AS cargar_ordenes
    FROM seguridad.Roles r
    LEFT JOIN seguridad.Permisos p ON p.rol_id = r.rol_id AND p.pestana IS NOT NULL
    WHERE r.activo = 1
    ORDER BY r.nombre`);

export const guardarMatrizRol = async (
  actorId: string,
  rolCodigo: string,
  motivo: string,
  matrizJson: string,
  ip: string | null,
): Promise<void> => {
  await ejecutarSp('seguridad.guardar_permisos_rol', [
    ...escritura(actorId, ip),
    ['rol_codigo', sql.VarChar(50), rolCodigo],
    ['motivo', sql.NVarChar(300), motivo],
    ['matriz_json', sql.NVarChar(sql.MAX), matrizJson],
  ]);
};

/** seguridad.guardar_permiso_accion: solo ADMINISTRADOR, audita; rol o usuario (uno solo) */
export const guardarPermisoAccion = async (
  actorId: string,
  rolCodigo: string | null,
  usuarioId: string | null,
  accion: string,
  permitido: boolean,
  ip: string | null,
): Promise<void> => {
  await ejecutarSp('seguridad.guardar_permiso_accion', [
    ...escritura(actorId, ip),
    ['rol_codigo', sql.VarChar(50), rolCodigo],
    ['usuario_id', sql.UniqueIdentifier, usuarioId],
    ['accion', sql.VarChar(50), accion],
    ['permitido', sql.Bit, permitido],
  ]);
};
