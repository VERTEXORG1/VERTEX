import sql from 'mssql';
import { ejecutarConsulta, ejecutarSp, escritura } from '../admin-planta/admin-planta.db';

/*
 * Matriz de permisos por pestaña (V028). Lectura: sp_vx_permisos_pestana_listar + catálogo PESTANA +
 * UsuarioRoles/Roles + RolPermisos/Permisos. Escritura: sp_vx_permisos_pestana_guardar (todo o nada).
 */

type Fila = Record<string, unknown>;

/** usuario_id, username, es_admin, pestana, nivel (NULL = sin fila), orden — todos los usuarios activos */
export const leerMatriz = async (): Promise<Fila[]> =>
  (await ejecutarSp('dbo.sp_vx_permisos_pestana_listar', [['usuario_objetivo_id', sql.UniqueIdentifier, null]])).recordset;

export const leerPestanas = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT codigo, nombre, orden
    FROM dbo.CatalogosValores
    WHERE catalogo = 'PESTANA' AND activo = 1
    ORDER BY orden`);

/** Un registro por usuario y rol: código del rol y si ese rol otorga VER_COSTOS */
export const leerRolesUsuarios = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT ur.usuario_id, r.codigo AS rol,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM dbo.RolPermisos rp JOIN dbo.Permisos p ON p.permiso_id = rp.permiso_id
                                  WHERE rp.rol_id = r.rol_id AND p.codigo = 'VER_COSTOS' AND p.activo = 1) THEN 1 ELSE 0 END AS BIT) AS ver_costos
    FROM dbo.UsuarioRoles ur
    JOIN dbo.Roles r ON r.rol_id = ur.rol_id`);

export const guardarMatriz = async (
  actorId: string,
  usuarioId: string,
  motivo: string,
  matrizJson: string,
  ip: string | null,
): Promise<void> => {
  await ejecutarSp('dbo.sp_vx_permisos_pestana_guardar', [
    ...escritura(actorId, ip),
    ['usuario_objetivo_id', sql.UniqueIdentifier, usuarioId],
    ['motivo', sql.NVarChar(300), motivo],
    ['matriz_json', sql.NVarChar(sql.MAX), matrizJson],
  ]);
};
