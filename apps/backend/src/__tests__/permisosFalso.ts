import type { Area, NivelPestana, Pestana, PermisosUsuario } from '../shared/permisos';

/*
 * Ayudante común: permisos falsos para las pruebas de rutas (sin base). Los roles «de la base» son los del último token
 * verificado de ese usuario (setup-permisos.ts), salvo que la prueba fije otros en `estado.rolesBase`. Las pestañas de
 * cada perfil simulan las filas propias del usuario (`estado.propios` las cambia); las áreas vienen en EDITAR salvo
 * `estado.areas` y CONSULTA_GLP. `estado.falla`: base caída; `estado.inactivos`: suspendidos o retirados.
 */

const AREAS: Area[] = ['ESMALTE', 'HORNOS', 'LINEAS', 'PASTA', 'PRENSAS', 'SELECCION_EMPAQUE', 'MANTENIMIENTO', 'SEMIELABORADOS', 'INSUMOS_GAS'];
const MENOR = (a: NivelPestana, b: NivelPestana): NivelPestana => (a === 'NO' || b === 'NO' ? 'NO' : a === 'VER' || b === 'VER' ? 'VER' : 'EDITAR');

const P: Pestana[] = ['DASHBOARD', 'PLANTA', 'EQUIPOS', 'BANDEJA', 'MANTENIMIENTO', 'PRODUCCION', 'ENERGIA', 'RED', 'GRAFICAS', 'ADMINISTRACION'];
const OPERATIVO: Pestana[] = ['DASHBOARD', 'PLANTA', 'EQUIPOS', 'PRODUCCION', 'ENERGIA', 'RED'];
const TODO_MENOS_ADMIN: Pestana[] = P.filter((p) => p !== 'ADMINISTRACION');

interface Perfil { ver: Pestana[]; editar: Pestana[]; verCostos: boolean; cargarOrdenes?: boolean }
export const PERFILES: Record<string, Perfil> = {
  TECNICO_OPERATIVO: { ver: OPERATIVO, editar: [], verCostos: false },
  TECNICO_OPERATIVO_PASTA: { ver: OPERATIVO, editar: [], verCostos: false },
  TECNICO: { ver: [...OPERATIVO, 'MANTENIMIENTO'], editar: ['BANDEJA'], verCostos: false },
  TECNICO_MECANICO: { ver: [...OPERATIVO, 'MANTENIMIENTO'], editar: ['BANDEJA'], verCostos: false },
  TECNICO_ELECTRICO: { ver: [...OPERATIVO, 'MANTENIMIENTO'], editar: ['BANDEJA'], verCostos: false },
  ING_MANTENIMIENTO: { ver: TODO_MENOS_ADMIN, editar: [], verCostos: true, cargarOrdenes: true },
  ING_MANT_MECANICO: { ver: TODO_MENOS_ADMIN, editar: [], verCostos: true, cargarOrdenes: true },
  ING_MANT_ELECTRICO: { ver: TODO_MENOS_ADMIN, editar: [], verCostos: true, cargarOrdenes: true },
  DIRECTOR_PRODUCCION: { ver: ['DASHBOARD', 'PLANTA', 'EQUIPOS', 'ENERGIA', 'RED', 'GRAFICAS', 'BANDEJA'], editar: ['PRODUCCION'], verCostos: true },
  GERENTE: { ver: TODO_MENOS_ADMIN, editar: [], verCostos: true },
};

export const estado = {
  /** Roles del último token verificado de cada usuario */
  roles: new Map<string, string[]>(),
  /** Roles que la base tiene hoy, distintos de los del token */
  rolesBase: new Map<string, string[]>(),
  /** Nivel guardado del usuario que reemplaza al de su perfil */
  propios: new Map<string, Partial<Record<Pestana, NivelPestana>>>(),
  /** Niveles de área que reemplazan al EDITAR por defecto */
  areas: new Map<string, Partial<Record<Area, NivelPestana>>>(),
  inactivos: new Set<string>(),
  falla: false,
  llamadas: 0,
};

export function reiniciar() {
  estado.rolesBase.clear();
  estado.propios.clear();
  estado.areas.clear();
  estado.inactivos.clear();
  estado.falla = false;
  estado.llamadas = 0;
}

export function permisosDeRoles(
  roles: string[],
  propios: Partial<Record<Pestana, NivelPestana>> = {},
  areasDadas: Partial<Record<Area, NivelPestana>> = {},
): PermisosUsuario {
  const niveles = Object.fromEntries(P.map((p) => [p, 'NO'])) as Record<Pestana, NivelPestana>;
  const conArea = (n: NivelPestana) => Object.fromEntries(AREAS.map((a) => [a, n])) as Record<Area, NivelPestana>;
  if (roles.includes('ADMINISTRADOR')) {
    for (const p of P) niveles[p] = 'EDITAR';
    return { activo: true, roles, areas: conArea('EDITAR'), esAdmin: true, verCostos: true, cargarOrdenes: true, niveles };
  }
  // Como V105: todo rol da todas las áreas en EDITAR, salvo CONSULTA_GLP (solo gas en VER); sin roles, nada
  const soloGas = roles.length > 0 && roles.every((r) => r === 'CONSULTA_GLP');
  const areas = conArea(roles.length === 0 || soloGas ? 'NO' : 'EDITAR');
  if (soloGas) areas.INSUMOS_GAS = 'VER';
  Object.assign(areas, areasDadas);
  let verCostos = false;
  let cargarOrdenes = false;
  for (const r of roles) {
    const f = PERFILES[r];
    if (!f) continue;
    verCostos ||= f.verCostos;
    cargarOrdenes ||= f.cargarOrdenes === true;
    for (const p of f.ver) if (niveles[p] === 'NO') niveles[p] = 'VER';
    for (const p of f.editar) niveles[p] = 'EDITAR';
  }
  Object.assign(niveles, propios);
  for (const p of P) niveles[p] = MENOR(niveles[p], areas[p === 'MANTENIMIENTO' ? 'MANTENIMIENTO' : 'LINEAS']);
  niveles.ADMINISTRACION = 'NO';
  return { activo: true, roles, areas, esAdmin: false, verCostos, cargarOrdenes: cargarOrdenes && areas.MANTENIMIENTO !== 'NO', niveles };
}

export async function permisosDeFalso(userId: string): Promise<PermisosUsuario> {
  estado.llamadas++;
  const id = userId.toLowerCase();
  const roles = estado.rolesBase.get(id) ?? estado.roles.get(id) ?? [];
  const propios = estado.propios.get(id);
  const areas = estado.areas.get(id);
  const inactivo = estado.inactivos.has(id);
  if (estado.falla) {
    const { DbUnavailableError } = await import('../domains/equipos/equipos.service');
    throw new DbUnavailableError(new Error('caída simulada'));
  }
  const p = permisosDeRoles(roles, propios, areas);
  return inactivo ? { ...permisosDeRoles([]), activo: false } : p;
}
