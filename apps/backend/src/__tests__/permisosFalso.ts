import type { NivelPestana, Pestana, PermisosUsuario } from '../shared/permisos';

/*
 * Permisos falsos para las pruebas de rutas (sin base): igual que la base, el nivel sale de los ROLES del usuario
 * (tabla del contrato 16/12/2026), no del token. El registro userId → roles se llena solo cuando una prueba firma
 * un token (setup-permisos.ts). `estado.falla` simula la base caída; `estado.propios` simula filas propias.
 */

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
  roles: new Map<string, string[]>(),
  /** Nivel de usuario que gana al rol (fila propia) */
  propios: new Map<string, Partial<Record<Pestana, NivelPestana>>>(),
  falla: false,
  llamadas: 0,
};

export function reiniciar() {
  estado.propios.clear();
  estado.falla = false;
  estado.llamadas = 0;
}

export function permisosDeRoles(roles: string[], propios: Partial<Record<Pestana, NivelPestana>> = {}): PermisosUsuario {
  const niveles = Object.fromEntries(P.map((p) => [p, 'NO'])) as Record<Pestana, NivelPestana>;
  if (roles.includes('ADMINISTRADOR')) {
    for (const p of P) niveles[p] = 'EDITAR';
    return { esAdmin: true, verCostos: true, cargarOrdenes: true, niveles };
  }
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
  for (const [p, n] of Object.entries(propios)) niveles[p as Pestana] = n as NivelPestana;
  niveles.ADMINISTRACION = 'NO';
  return { esAdmin: false, verCostos, cargarOrdenes, niveles };
}

export async function permisosDeFalso(userId: string): Promise<PermisosUsuario> {
  estado.llamadas++;
  if (estado.falla) {
    const { DbUnavailableError } = await import('../domains/equipos/equipos.service');
    throw new DbUnavailableError(new Error('caída simulada'));
  }
  const id = userId.toLowerCase();
  return permisosDeRoles(estado.roles.get(id) ?? [], estado.propios.get(id));
}
