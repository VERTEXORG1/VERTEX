import sql from 'mssql';
import { ejecutarConsulta, ejecutarSp, escritura } from '../admin-planta/admin-planta.db';

/*
 * Matriz de permisos por pestaña (V028). Lectura: sp_vx_permisos_pestana_listar_v2 + v2.Catalogos PESTANA +
 * v2.UsuarioRoles/v2.Roles + v2.Permisos (accion VER_COSTOS por rol). Escritura: sp_vx_permisos_pestana_guardar_v2 (todo o nada).
 */

type Fila = Record<string, unknown>;

/** usuario_id, username, es_admin, pestana, nivel (NULL = sin fila), orden — todos los usuarios activos */
export const leerMatriz = async (): Promise<Fila[]> =>
  (await ejecutarSp('dbo.sp_vx_permisos_pestana_listar_v2', [['usuario_objetivo_id', sql.UniqueIdentifier, null]])).recordset;

export const leerPestanas = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT codigo, nombre, orden
    FROM v2.Catalogos
    WHERE catalogo = 'PESTANA' AND activo = 1
    ORDER BY orden`);

/** Un registro por usuario y rol: código del rol y si ese rol otorga VER_COSTOS */
export const leerRolesUsuarios = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT ur.usuario_id, r.codigo AS rol,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM v2.Permisos p
                                  WHERE p.rol_id = r.rol_id AND p.accion = 'VER_COSTOS' AND p.nivel = 'EDITAR') THEN 1 ELSE 0 END AS BIT) AS ver_costos
    FROM v2.UsuarioRoles ur
    JOIN v2.Roles r ON r.rol_id = ur.rol_id`);

export const guardarMatriz = async (
  actorId: string,
  usuarioId: string,
  motivo: string,
  matrizJson: string,
  ip: string | null,
): Promise<void> => {
  await ejecutarSp('dbo.sp_vx_permisos_pestana_guardar_v2', [
    ...escritura(actorId, ip),
    ['usuario_objetivo_id', sql.UniqueIdentifier, usuarioId],
    ['motivo', sql.NVarChar(300), motivo],
    ['matriz_json', sql.NVarChar(sql.MAX), matrizJson],
  ]);
};

/** Por usuario activo y pestaña: nivel EFECTIVO (dbo.fn_vx_nivel_pestana_v2) y si tiene fila propia */
export const leerEfectivos = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT u.usuario_id, c.codigo AS pestana, dbo.fn_vx_nivel_pestana_v2(u.usuario_id, c.codigo) AS nivel,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM v2.Permisos p WHERE p.usuario_id = u.usuario_id AND p.pestana = c.codigo) THEN 1 ELSE 0 END AS BIT) AS propio
    FROM v2.Usuarios u
    CROSS JOIN v2.Catalogos c
    WHERE u.activo = 1 AND c.catalogo = 'PESTANA' AND c.activo = 1`);

/** Roles activos y su nivel guardado por pestaña (pestana NULL = el rol no tiene filas) */
export const leerRoles = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT r.codigo, r.nombre, p.pestana, p.nivel,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM v2.Permisos v WHERE v.rol_id = r.rol_id AND v.accion = 'VER_COSTOS' AND v.nivel = 'EDITAR') THEN 1 ELSE 0 END AS BIT) AS ver_costos
    FROM v2.Roles r
    LEFT JOIN v2.Permisos p ON p.rol_id = r.rol_id AND p.pestana IS NOT NULL
    WHERE r.activo = 1
    ORDER BY r.nombre`);

export const guardarMatrizRol = async (
  actorId: string,
  rolCodigo: string,
  motivo: string,
  matrizJson: string,
  ip: string | null,
): Promise<void> => {
  await ejecutarSp('dbo.sp_vx_permisos_rol_guardar_v2', [
    ...escritura(actorId, ip),
    ['rol_codigo', sql.VarChar(50), rolCodigo],
    ['motivo', sql.NVarChar(300), motivo],
    ['matriz_json', sql.NVarChar(sql.MAX), matrizJson],
  ]);
};
