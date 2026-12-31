import { ReglaError } from '../identity/identity.repository';
import { vaciarCachePermisos } from '../../shared/permisos';
import { ACCIONES_PERMITIDAS, AREAS_POR_USUARIO } from './admin-roles.types';
import type { FilaPermisos, FilaRol, GuardarAccion, GuardarAreaUsuario, GuardarAreasRol, GuardarPermisos, NivelPestana, RespuestaRoles } from './admin-roles.types';
import * as repo from './admin-roles.repository';

const NIVELES: readonly string[] = ['NO', 'VER', 'EDITAR'];
const aNivel = (v: unknown): NivelPestana => {
  const n = String(v ?? 'NO').toUpperCase();
  return (NIVELES.includes(n) ? n : 'NO') as NivelPestana;
};
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** GET /api/admin/roles → áreas, pestañas, roles (áreas) y una fila por usuario activo (niveles GUARDADOS; sin fila → 'NO'; admin todo 'EDITAR') */
export async function listarRoles(): Promise<RespuestaRoles> {
  const [matriz, pestanas, roles, carga, rolesCat, areas, gas] = await Promise.all([
    repo.leerMatriz(), repo.leerPestanas(), repo.leerRolesUsuarios(), repo.leerCargaOrdenes(), repo.leerRoles(), repo.leerAreas(), repo.leerNivelesGas(),
  ]);
  const cargaDe = new Set(carga.map((c) => String(c.usuario_id).toLowerCase()));

  const rolesDe = new Map<string, { rol: string; verCostos: boolean }[]>();
  for (const r of roles) {
    const id = String(r.usuario_id).toLowerCase();
    const l = rolesDe.get(id) ?? [];
    l.push({ rol: String(r.rol), verCostos: Boolean(r.ver_costos) });
    rolesDe.set(id, l);
  }

  const gasPropio = new Map<string, NivelPestana>();
  const gasRol = new Map<string, NivelPestana>();
  for (const g of gas) {
    const id = String(g.usuario_id).toLowerCase();
    const nivel = aNivel(g.nivel);
    if (g.propio) gasPropio.set(id, nivel);
    else if (NIVELES.indexOf(nivel) > NIVELES.indexOf(gasRol.get(id) ?? 'NO')) gasRol.set(id, nivel);
  }

  const filas = new Map<string, FilaPermisos>();
  for (const m of matriz) {
    const usuarioId = String(m.usuario_id);
    let f = filas.get(usuarioId);
    if (!f) {
      const rs = (rolesDe.get(usuarioId.toLowerCase()) ?? []).slice().sort((a, b) => a.rol.localeCompare(b.rol));
      const esAdmin = Boolean(m.es_admin);
      const base = rs.find((x) => x.rol === 'ADMINISTRADOR') ?? rs[0];
      f = {
        usuarioId,
        username: String(m.username),
        rolBase: base ? base.rol : null,
        esAdmin,
        verCostos: esAdmin || rs.some((x) => x.verCostos),
        cargarOrdenes: esAdmin || cargaDe.has(usuarioId.toLowerCase()),
        niveles: {},
        gas: esAdmin
          ? { propio: null, rol: 'EDITAR' }
          : { propio: gasPropio.get(usuarioId.toLowerCase()) ?? null, rol: gasRol.get(usuarioId.toLowerCase()) ?? 'NO' },
      };
      filas.set(usuarioId, f);
    }
    const pestana = String(m.pestana);
    f.niveles[pestana] = f.esAdmin ? 'EDITAR' : pestana === 'ADMINISTRACION' ? 'NO' : aNivel(m.nivel);
  }

  const catRoles = new Map<string, FilaRol>();
  for (const r of rolesCat) {
    const codigo = String(r.codigo);
    let fr = catRoles.get(codigo);
    if (!fr) {
      fr = { codigo, nombre: String(r.nombre), esAdmin: codigo === 'ADMINISTRADOR', verCostos: codigo === 'ADMINISTRADOR' || Boolean(r.ver_costos), cargarOrdenes: codigo === 'ADMINISTRADOR' || Boolean(r.cargar_ordenes), areas: {} };
      for (const a of areas) fr.areas[String(a.codigo)] = fr.esAdmin ? 'EDITAR' : 'NO';
      catRoles.set(codigo, fr);
    }
    if (r.area && !fr.esAdmin) fr.areas[String(r.area)] = aNivel(r.nivel);
  }

  const catalogo = (x: Record<string, unknown>) => ({ codigo: String(x.codigo), nombre: String(x.nombre), orden: Number(x.orden) });
  return {
    areas: areas.map(catalogo),
    pestanas: pestanas.map(catalogo),
    filas: [...filas.values()],
    roles: [...catRoles.values()],
  };
}

/** Valida el cuerpo del PUT; lanza ReglaError 400 */
export function validarGuardar(usuarioId: string, cuerpo: unknown): GuardarPermisos {
  if (!UUID.test(usuarioId)) throw new ReglaError(400, 'El identificador del usuario no es válido.');
  return validarCuerpo(cuerpo, 'pestana');
}

/** matriz [{<clave>, nivel}] (NO, VER, EDITAR) y motivo de 10 caracteres o más */
function validarCuerpo<K extends 'pestana' | 'area'>(cuerpo: unknown, clave: K): { matriz: (Record<K, string> & { nivel: NivelPestana })[]; motivo: string } {
  const c = (cuerpo ?? {}) as { matriz?: unknown; motivo?: unknown };
  if (!Array.isArray(c.matriz) || c.matriz.length === 0) throw new ReglaError(400, 'Indica la matriz de permisos.');
  const matriz = c.matriz.map((x) => {
    const codigo = typeof x?.[clave] === 'string' ? x[clave].trim().toUpperCase() : '';
    const nivel = typeof x?.nivel === 'string' ? x.nivel.trim().toUpperCase() : '';
    if (!codigo) throw new ReglaError(400, clave === 'area' ? 'Cada permiso necesita su área.' : 'Cada permiso necesita su pestaña.');
    if (!NIVELES.includes(nivel)) throw new ReglaError(400, 'El nivel debe ser NO, VER o EDITAR.');
    return { [clave]: codigo, nivel: nivel as NivelPestana } as Record<K, string> & { nivel: NivelPestana };
  });
  const motivo = typeof c.motivo === 'string' ? c.motivo.trim() : '';
  if (motivo.length < 10) throw new ReglaError(400, 'Escribe el motivo del cambio (al menos 10 caracteres).');
  return { matriz, motivo };
}

/** PUT /api/admin/roles/:usuarioId → guarda la matriz (todo o nada) y devuelve el GET completo */
export async function guardarRoles(actorId: string, usuarioId: string, cuerpo: unknown, ip: string | null): Promise<RespuestaRoles> {
  const { matriz, motivo } = validarGuardar(usuarioId, cuerpo);
  try {
    await repo.guardarMatriz(actorId, usuarioId, motivo, JSON.stringify(matriz), ip);
  } finally {
    vaciarCachePermisos();
  }
  return listarRoles();
}

/** Valida el cuerpo del PUT de un rol (matriz de áreas); lanza ReglaError 400 */
export function validarGuardarRol(codigo: string, cuerpo: unknown): GuardarAreasRol {
  if (!/^[A-Z0-9_]{1,50}$/i.test(codigo)) throw new ReglaError(400, 'El código del rol no es válido.');
  return validarCuerpo(cuerpo, 'area');
}

/** PUT /api/admin/roles/rol/:codigo → guarda los niveles del rol (todo o nada) y devuelve el GET completo */
export async function guardarRol(actorId: string, codigo: string, cuerpo: unknown, ip: string | null): Promise<RespuestaRoles> {
  const { matriz, motivo } = validarGuardarRol(codigo, cuerpo);
  try {
    await repo.guardarMatrizRol(actorId, codigo.toUpperCase(), motivo, JSON.stringify(matriz), ip);
  } finally {
    vaciarCachePermisos();
  }
  return listarRoles();
}

/** Valida el cuerpo del PUT de una acción: rol O usuario, acción de la lista blanca, permitido booleano; lanza ReglaError 400 */
export function validarAccion(cuerpo: unknown): GuardarAccion {
  const c = (cuerpo ?? {}) as { rolCodigo?: unknown; usuarioId?: unknown; accion?: unknown; permitido?: unknown };
  const rol = typeof c.rolCodigo === 'string' && c.rolCodigo.trim() ? c.rolCodigo.trim().toUpperCase() : undefined;
  const usuario = typeof c.usuarioId === 'string' && c.usuarioId.trim() ? c.usuarioId.trim() : undefined;
  if ((rol ? 1 : 0) + (usuario ? 1 : 0) !== 1) throw new ReglaError(400, 'Indica el rol o el usuario (solo uno).');
  if (rol && !/^[A-Z0-9_]{1,50}$/.test(rol)) throw new ReglaError(400, 'El código del rol no es válido.');
  if (usuario && !UUID.test(usuario)) throw new ReglaError(400, 'El identificador del usuario no es válido.');
  const accion = typeof c.accion === 'string' ? c.accion.trim().toUpperCase() : '';
  if (!(ACCIONES_PERMITIDAS as readonly string[]).includes(accion)) throw new ReglaError(400, 'La acción no es válida.');
  if (typeof c.permitido !== 'boolean') throw new ReglaError(400, 'Indica si la acción queda permitida.');
  return { rolCodigo: rol, usuarioId: usuario, accion: accion as GuardarAccion['accion'], permitido: c.permitido };
}

/** PUT /api/admin/roles/accion → marca o desmarca una acción por rol o usuario y devuelve el GET completo */
export async function guardarAccion(actorId: string, cuerpo: unknown, ip: string | null): Promise<RespuestaRoles> {
  const a = validarAccion(cuerpo);
  try {
    await repo.guardarPermisoAccion(actorId, a.rolCodigo ?? null, a.usuarioId ?? null, a.accion, a.permitido, ip);
  } finally {
    vaciarCachePermisos();
  }
  return listarRoles();
}

/** Valida el cuerpo del PUT del área por usuario: usuario, área de la lista blanca y nivel (null = seguir al rol); lanza ReglaError 400 */
export function validarAreaUsuario(cuerpo: unknown): GuardarAreaUsuario {
  const c = (cuerpo ?? {}) as { usuarioId?: unknown; area?: unknown; nivel?: unknown };
  const usuarioId = typeof c.usuarioId === 'string' ? c.usuarioId.trim() : '';
  if (!UUID.test(usuarioId)) throw new ReglaError(400, 'El identificador del usuario no es válido.');
  const area = typeof c.area === 'string' ? c.area.trim().toUpperCase() : '';
  if (!(AREAS_POR_USUARIO as readonly string[]).includes(area)) throw new ReglaError(400, 'El área no es válida.');
  const nivel = typeof c.nivel === 'string' ? c.nivel.trim().toUpperCase() : c.nivel;
  if (nivel !== null && !(typeof nivel === 'string' && NIVELES.includes(nivel))) throw new ReglaError(400, 'El nivel debe ser NO, VER, EDITAR o seguir al rol.');
  return { usuarioId, area: area as GuardarAreaUsuario['area'], nivel: nivel as NivelPestana | null };
}

/** PUT /api/admin/roles/area-usuario → guarda el nivel del área para un usuario y devuelve el GET completo */
export async function guardarAreaUsuario(actorId: string, cuerpo: unknown, ip: string | null): Promise<RespuestaRoles> {
  const a = validarAreaUsuario(cuerpo);
  try {
    await repo.guardarPermisoAreaUsuario(actorId, a.usuarioId, a.area, a.nivel, ip);
  } finally {
    vaciarCachePermisos();
  }
  return listarRoles();
}
