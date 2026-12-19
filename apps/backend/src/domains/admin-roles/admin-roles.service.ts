import { ReglaError } from '../identity/identity.repository';
import { vaciarCachePermisos } from '../../shared/permisos';
import { ACCIONES_PERMITIDAS } from './admin-roles.types';
import type { FilaPermisos, FilaRol, GuardarAccion, GuardarPermisos, NivelGuardar, NivelPestana, RespuestaRoles } from './admin-roles.types';
import * as repo from './admin-roles.repository';

const NIVELES: readonly string[] = ['NO', 'VER', 'EDITAR'];
const aNivel = (v: unknown): NivelPestana => {
  const n = String(v ?? 'NO').toUpperCase();
  return (NIVELES.includes(n) ? n : 'NO') as NivelPestana;
};
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** GET /api/admin/roles → pestañas del catálogo + una fila por usuario activo (NULL → 'NO'; admin todo 'EDITAR') */
export async function listarRoles(): Promise<RespuestaRoles> {
  const [matriz, pestanas, roles, efectivos, rolesCat] = await Promise.all([
    repo.leerMatriz(), repo.leerPestanas(), repo.leerRolesUsuarios(), repo.leerEfectivos(), repo.leerRoles(),
  ]);
  const efectivoDe = new Map<string, { nivel: NivelPestana; propio: boolean }>();
  const cargaDe = new Set<string>();
  for (const e of efectivos) if (e.cargar_ordenes) cargaDe.add(String(e.usuario_id).toLowerCase());
  for (const e of efectivos) efectivoDe.set(`${String(e.usuario_id).toLowerCase()}|${String(e.pestana)}`, { nivel: aNivel(e.nivel), propio: Boolean(e.propio) });

  const rolesDe = new Map<string, { rol: string; verCostos: boolean }[]>();
  for (const r of roles) {
    const id = String(r.usuario_id).toLowerCase();
    const l = rolesDe.get(id) ?? [];
    l.push({ rol: String(r.rol), verCostos: Boolean(r.ver_costos) });
    rolesDe.set(id, l);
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
        propios: [],
      };
      filas.set(usuarioId, f);
    }
    const pestana = String(m.pestana);
    const ef = efectivoDe.get(`${usuarioId.toLowerCase()}|${pestana}`);
    f.niveles[pestana] = f.esAdmin ? 'EDITAR' : (ef?.nivel ?? 'NO');
    if (!f.esAdmin && ef?.propio && !f.propios.includes(pestana)) f.propios.push(pestana);
  }

  const catRoles = new Map<string, FilaRol>();
  for (const r of rolesCat) {
    const codigo = String(r.codigo);
    let fr = catRoles.get(codigo);
    if (!fr) {
      fr = { codigo, nombre: String(r.nombre), esAdmin: codigo === 'ADMINISTRADOR', verCostos: codigo === 'ADMINISTRADOR' || Boolean(r.ver_costos), cargarOrdenes: codigo === 'ADMINISTRADOR' || Boolean(r.cargar_ordenes), niveles: {} };
      for (const p of pestanas) fr.niveles[String(p.codigo)] = fr.esAdmin ? 'EDITAR' : 'NO';
      catRoles.set(codigo, fr);
    }
    if (r.pestana && !fr.esAdmin) fr.niveles[String(r.pestana)] = aNivel(r.nivel);
  }

  return {
    pestanas: pestanas.map((p) => ({ codigo: String(p.codigo), nombre: String(p.nombre), orden: Number(p.orden) })),
    filas: [...filas.values()],
    roles: [...catRoles.values()],
  };
}

/** Valida el cuerpo del PUT; lanza ReglaError 400 */
export function validarGuardar(usuarioId: string, cuerpo: unknown): GuardarPermisos {
  if (!UUID.test(usuarioId)) throw new ReglaError(400, 'El identificador del usuario no es válido.');
  return validarCuerpo(cuerpo, true);
}

function validarCuerpo(cuerpo: unknown, permiteHereda: boolean): GuardarPermisos {
  const c = (cuerpo ?? {}) as { matriz?: unknown; motivo?: unknown };
  if (!Array.isArray(c.matriz) || c.matriz.length === 0) throw new ReglaError(400, 'Indica la matriz de permisos.');
  const matriz = c.matriz.map((x) => {
    const pestana = typeof x?.pestana === 'string' ? x.pestana.trim().toUpperCase() : '';
    const nivel = typeof x?.nivel === 'string' ? x.nivel.trim().toUpperCase() : '';
    if (!pestana) throw new ReglaError(400, 'Cada permiso necesita su pestaña.');
    if (!NIVELES.includes(nivel) && !(permiteHereda && nivel === 'HEREDA')) throw new ReglaError(400, permiteHereda ? 'El nivel debe ser NO, VER, EDITAR o HEREDA.' : 'El nivel debe ser NO, VER o EDITAR.');
    return { pestana, nivel: nivel as NivelGuardar };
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

/** Valida el cuerpo del PUT de un rol (sin HEREDA); lanza ReglaError 400 */
export function validarGuardarRol(codigo: string, cuerpo: unknown): GuardarPermisos {
  if (!/^[A-Z0-9_]{1,50}$/i.test(codigo)) throw new ReglaError(400, 'El código del rol no es válido.');
  return validarCuerpo(cuerpo, false);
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
