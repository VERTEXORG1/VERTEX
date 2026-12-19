import sql from 'mssql';
import { DbUnavailableError, errorDeBase } from '../domains/equipos/equipos.service';

/*
 * Permisos por pestaña de un usuario (contrato 16/12/2026). Lee la base en cada consulta (los roles NO vienen del token):
 * nivel efectivo = seguridad.nivel_pestana (admin EDITAR en todo; fila propia manda; si no, mayor nivel de sus roles activos).
 * verCostos = admin o algún rol activo con la acción VER_COSTOS en nivel EDITAR. Usuario inactivo o inexistente: todo NO.
 */

export const PESTANAS = [
  'DASHBOARD', 'PLANTA', 'EQUIPOS', 'BANDEJA', 'MANTENIMIENTO', 'PRODUCCION', 'ENERGIA', 'RED', 'GRAFICAS', 'ADMINISTRACION',
] as const;
export type Pestana = (typeof PESTANAS)[number];
export type NivelPestana = 'NO' | 'VER' | 'EDITAR';
export const RANGO: Record<NivelPestana, number> = { NO: 0, VER: 1, EDITAR: 2 };

export interface PermisosUsuario {
  esAdmin: boolean;
  verCostos: boolean;
  /** Acción CARGAR_ORDENES_MANT (seguridad.tiene_accion): sube órdenes de mantenimiento aunque no edite la pestaña */
  cargarOrdenes: boolean;
  niveles: Record<Pestana, NivelPestana>;
}

const TTL_MS = 30_000;
const cache = new Map<string, { hasta: number; promesa: Promise<PermisosUsuario> }>();

const todos = (n: NivelPestana): Record<Pestana, NivelPestana> => Object.fromEntries(PESTANAS.map((p) => [p, n])) as Record<Pestana, NivelPestana>;

/** Todo en NO (usuario inactivo o inexistente) */
export const sinPermisos = (): PermisosUsuario => ({ esAdmin: false, verCostos: false, cargarOrdenes: false, niveles: todos('NO') });

const SQL_PESTANAS = PESTANAS.map((p) => `('${p}')`).join(',');
const SQL = `
SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM seguridad.Usuarios u WHERE u.usuario_id = @u AND u.activo = 1) THEN 1 ELSE 0 END AS BIT) AS activo,
       CAST(CASE WHEN EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id
                              WHERE ur.usuario_id = @u AND r.activo = 1 AND r.codigo = 'ADMINISTRADOR') THEN 1 ELSE 0 END AS BIT) AS es_admin,
       CAST(CASE WHEN EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id
                              JOIN seguridad.Permisos p ON p.rol_id = r.rol_id
                              WHERE ur.usuario_id = @u AND r.activo = 1 AND p.accion = 'VER_COSTOS' AND p.nivel = 'EDITAR') THEN 1 ELSE 0 END AS BIT) AS ver_costos,
       CAST(seguridad.tiene_accion(@u, 'CARGAR_ORDENES_MANT') AS BIT) AS cargar_ordenes;
SELECT p.codigo AS pestana, seguridad.nivel_pestana(@u, p.codigo) AS nivel FROM (VALUES ${SQL_PESTANAS}) p(codigo);`;

async function leer(userId: string): Promise<PermisosUsuario> {
  let r;
  try {
    r = await new sql.Request().input('u', sql.UniqueIdentifier, userId).query(SQL);
  } catch (err) {
    throw errorDeBase(err) ?? new DbUnavailableError(err, 'No se pudieron comprobar los permisos');
  }
  const cab = (r.recordsets as unknown as Record<string, unknown>[][])[0]?.[0];
  if (!cab || !cab.activo) return sinPermisos();
  const esAdmin = Boolean(cab.es_admin);
  if (esAdmin) return { esAdmin: true, verCostos: true, cargarOrdenes: true, niveles: todos('EDITAR') };
  const niveles = todos('NO');
  for (const f of (r.recordsets as unknown as Record<string, unknown>[][])[1] ?? []) {
    const p = String(f.pestana) as Pestana;
    const n = String(f.nivel ?? 'NO').toUpperCase() as NivelPestana;
    if (p in niveles && n in RANGO) niveles[p] = n;
  }
  niveles.ADMINISTRACION = 'NO'; // solo el ADMINISTRADOR, nunca por matriz
  return { esAdmin: false, verCostos: Boolean(cab.ver_costos), cargarOrdenes: Boolean(cab.cargar_ordenes), niveles };
}

/** Permisos del usuario; caché de 30 s que comparte la promesa y no guarda errores */
export function permisosDe(userId: string): Promise<PermisosUsuario> {
  const clave = userId.toLowerCase();
  const ahora = Date.now();
  const hit = cache.get(clave);
  if (hit && hit.hasta > ahora) return hit.promesa;
  const promesa = leer(userId);
  const entrada = { hasta: ahora + TTL_MS, promesa };
  cache.set(clave, entrada);
  promesa.catch(() => {
    if (cache.get(clave) === entrada) cache.delete(clave);
  });
  return promesa;
}

/** Vacía toda la caché (al guardar permisos de un usuario o de un rol) */
export function vaciarCachePermisos(): void {
  cache.clear();
}
