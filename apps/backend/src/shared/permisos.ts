import sql from 'mssql';
import { DbUnavailableError, errorDeBase } from '../domains/equipos/equipos.service';

/*
 * Estado de la sesión y permisos (contrato V105). Todo sale de la base, no del token: si está activo, sus roles, las áreas que
 * le dan (seguridad.nivel_area) y el nivel efectivo de cada pestaña (seguridad.nivel_efectivo: el menor entre lo guardado del
 * usuario y su área). verCostos = admin o algún rol con VER_COSTOS en EDITAR. Inactivo, retirado o inexistente: todo NO.
 */

export const PESTANAS = [
  'DASHBOARD', 'PLANTA', 'EQUIPOS', 'BANDEJA', 'MANTENIMIENTO', 'PRODUCCION', 'ENERGIA', 'RED', 'GRAFICAS', 'ADMINISTRACION',
] as const;
export type Pestana = (typeof PESTANAS)[number];
export const AREAS = [
  'ESMALTE', 'HORNOS', 'LINEAS', 'PASTA', 'PRENSAS', 'SELECCION_EMPAQUE', 'MANTENIMIENTO', 'SEMIELABORADOS', 'INSUMOS_GAS',
] as const;
export type Area = (typeof AREAS)[number];
export type NivelPestana = 'NO' | 'VER' | 'EDITAR';
export const RANGO: Record<NivelPestana, number> = { NO: 0, VER: 1, EDITAR: 2 };

export interface PermisosUsuario {
  /** false: suspendido, retirado o borrado (authenticate responde 401) */
  activo: boolean;
  /** Códigos de los roles activos de hoy */
  roles: string[];
  areas: Record<Area, NivelPestana>;
  esAdmin: boolean;
  verCostos: boolean;
  /** Acción CARGAR_ORDENES_MANT (seguridad.tiene_accion): sube órdenes de mantenimiento aunque no edite la pestaña */
  cargarOrdenes: boolean;
  niveles: Record<Pestana, NivelPestana>;
}

const TTL_MS = 30_000;
const cache = new Map<string, { hasta: number; promesa: Promise<PermisosUsuario> }>();

const todos = (n: NivelPestana): Record<Pestana, NivelPestana> => Object.fromEntries(PESTANAS.map((p) => [p, n])) as Record<Pestana, NivelPestana>;

const todasAreas = (n: NivelPestana): Record<Area, NivelPestana> => Object.fromEntries(AREAS.map((a) => [a, n])) as Record<Area, NivelPestana>;

/** Todo en NO (usuario inactivo o inexistente) */
export const sinPermisos = (): PermisosUsuario => ({
  activo: false, roles: [], areas: todasAreas('NO'), esAdmin: false, verCostos: false, cargarOrdenes: false, niveles: todos('NO'),
});

const SQL_PESTANAS = PESTANAS.map((p) => `('${p}')`).join(',');
const SQL_AREAS = AREAS.map((a) => `('${a}')`).join(',');
const SQL = `
SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM seguridad.Usuarios u WHERE u.usuario_id = @u AND u.activo = 1 AND u.retirado_en IS NULL) THEN 1 ELSE 0 END AS BIT) AS activo,
       (SELECT STRING_AGG(CAST(r.codigo AS VARCHAR(MAX)), ',') FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id AND r.activo = 1
        WHERE ur.usuario_id = @u) AS roles,
       CAST(CASE WHEN EXISTS (SELECT 1 FROM seguridad.UsuarioRoles ur JOIN seguridad.Roles r ON r.rol_id = ur.rol_id
                              JOIN seguridad.Permisos p ON p.rol_id = r.rol_id
                              WHERE ur.usuario_id = @u AND r.activo = 1 AND p.accion = 'VER_COSTOS' AND p.nivel = 'EDITAR') THEN 1 ELSE 0 END AS BIT) AS ver_costos,
       CAST(seguridad.tiene_accion(@u, 'CARGAR_ORDENES_MANT') AS BIT) AS cargar_ordenes;
SELECT p.codigo AS pestana, seguridad.nivel_efectivo(@u, p.codigo) AS nivel FROM (VALUES ${SQL_PESTANAS}) p(codigo);
SELECT a.codigo AS area, seguridad.nivel_area(@u, a.codigo) AS nivel FROM (VALUES ${SQL_AREAS}) a(codigo);`;

async function leer(userId: string): Promise<PermisosUsuario> {
  let r;
  try {
    r = await new sql.Request().input('u', sql.UniqueIdentifier, userId).query(SQL);
  } catch (err) {
    throw errorDeBase(err) ?? new DbUnavailableError(err, 'No se pudieron comprobar los permisos');
  }
  const [cabs, pestanas, areasFilas] = r.recordsets as unknown as Record<string, unknown>[][];
  const cab = cabs?.[0];
  if (!cab || !cab.activo) return sinPermisos();
  const roles = cab.roles ? String(cab.roles).split(',') : [];
  if (roles.includes('ADMINISTRADOR')) {
    return { activo: true, roles, areas: todasAreas('EDITAR'), esAdmin: true, verCostos: true, cargarOrdenes: true, niveles: todos('EDITAR') };
  }
  const aplicar = <K extends string>(destino: Record<K, NivelPestana>, filas: Record<string, unknown>[] | undefined, clave: string) => {
    for (const f of filas ?? []) {
      const k = String(f[clave]) as K;
      const n = String(f.nivel ?? 'NO').toUpperCase() as NivelPestana;
      if (k in destino && n in RANGO) destino[k] = n;
    }
    return destino;
  };
  const niveles = aplicar(todos('NO'), pestanas, 'pestana');
  niveles.ADMINISTRACION = 'NO'; // solo el ADMINISTRADOR, nunca por matriz
  const areas = aplicar(todasAreas('NO'), areasFilas, 'area');
  // La acción de cargar órdenes no vale sin el área de mantenimiento
  const cargarOrdenes = Boolean(cab.cargar_ordenes) && areas.MANTENIMIENTO !== 'NO';
  return { activo: true, roles, areas, esAdmin: false, verCostos: Boolean(cab.ver_costos), cargarOrdenes, niveles };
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
