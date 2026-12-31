import sql from 'mssql';
import { ejecutarConsulta, ejecutarSp, escritura } from '../admin-planta/admin-planta.db';

/*
 * Áreas por rol y pestañas por usuario (V105). Lectura: seguridad.listar_permisos_pestana + sistema.Catalogos PESTANA +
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

/** Usuarios activos que pueden cargar órdenes (seguridad.tiene_accion) */
export const leerCargaOrdenes = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT u.usuario_id
    FROM seguridad.Usuarios u
    WHERE u.activo = 1 AND seguridad.tiene_accion(u.usuario_id, 'CARGAR_ORDENES_MANT') = 1`);

/** Áreas: planta.Secciones activas */
export const leerAreas = (): Promise<Fila[]> =>
  ejecutarConsulta(`SELECT codigo, nombre, orden FROM planta.Secciones WHERE activa = 1 ORDER BY orden, seccion_id`);

/** Roles activos y su nivel guardado por área (area NULL = el rol no tiene filas) */
export const leerRoles = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT r.codigo, r.nombre, a.codigo AS area, a.nivel,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM seguridad.Permisos v WHERE v.rol_id = r.rol_id AND v.accion = 'VER_COSTOS' AND v.nivel = 'EDITAR') THEN 1 ELSE 0 END AS BIT) AS ver_costos,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM seguridad.Permisos c WHERE c.rol_id = r.rol_id AND c.accion = 'CARGAR_ORDENES_MANT' AND c.nivel = 'EDITAR') THEN 1 ELSE 0 END AS BIT) AS cargar_ordenes
    FROM seguridad.Roles r
    LEFT JOIN (SELECT p.rol_id, s.codigo, p.nivel
               FROM seguridad.Permisos p JOIN planta.Secciones s ON s.seccion_id = p.seccion_id AND s.activa = 1) a ON a.rol_id = r.rol_id
    WHERE r.activo = 1
    ORDER BY r.nombre`);

/** Nivel del área INSUMOS_GAS por usuario activo: filas propias (propio = 1) y las de sus roles activos (propio = 0) */
export const leerNivelesGas = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT u.usuario_id, CAST(1 AS BIT) AS propio, p.nivel
    FROM seguridad.Usuarios u
    JOIN seguridad.Permisos p ON p.usuario_id = u.usuario_id
    JOIN planta.Secciones s ON s.seccion_id = p.seccion_id AND s.codigo = 'INSUMOS_GAS' AND s.activa = 1
    WHERE u.activo = 1
    UNION ALL
    SELECT u.usuario_id, CAST(0 AS BIT) AS propio, p.nivel
    FROM seguridad.Usuarios u
    JOIN seguridad.UsuarioRoles ur ON ur.usuario_id = u.usuario_id
    JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
    JOIN seguridad.Permisos p ON p.rol_id = r.rol_id
    JOIN planta.Secciones s ON s.seccion_id = p.seccion_id AND s.codigo = 'INSUMOS_GAS' AND s.activa = 1
    WHERE u.activo = 1`);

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

/** seguridad.guardar_permiso_area_usuario: nivel del área para un usuario; NULL = seguir al rol */
export const guardarPermisoAreaUsuario = async (
  actorId: string,
  usuarioId: string,
  area: string,
  nivel: string | null,
  ip: string | null,
): Promise<void> => {
  await ejecutarSp('seguridad.guardar_permiso_area_usuario', [
    ...escritura(actorId, ip),
    ['usuario_id', sql.UniqueIdentifier, usuarioId],
    ['area', sql.VarChar(30), area],
    ['nivel', sql.VarChar(6), nivel],
  ]);
};
