import { ReglaError } from '../identity/identity.repository';
import type { FilaPermisos, GuardarPermisos, NivelPestana, RespuestaRoles } from './admin-roles.types';
import * as repo from './admin-roles.repository';

const NIVELES: readonly string[] = ['NO', 'VER', 'EDITAR'];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** GET /api/admin/roles → pestañas del catálogo + una fila por usuario activo (NULL → 'NO'; admin todo 'EDITAR') */
export async function listarRoles(): Promise<RespuestaRoles> {
  const [matriz, pestanas, roles] = await Promise.all([repo.leerMatriz(), repo.leerPestanas(), repo.leerRolesUsuarios()]);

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
        niveles: {},
      };
      filas.set(usuarioId, f);
    }
    const nivel = String(m.nivel ?? 'NO').toUpperCase();
    f.niveles[String(m.pestana)] = f.esAdmin ? 'EDITAR' : ((NIVELES.includes(nivel) ? nivel : 'NO') as NivelPestana);
  }

  return {
    pestanas: pestanas.map((p) => ({ codigo: String(p.codigo), nombre: String(p.nombre), orden: Number(p.orden) })),
    filas: [...filas.values()],
  };
}

/** Valida el cuerpo del PUT; lanza ReglaError 400 */
export function validarGuardar(usuarioId: string, cuerpo: unknown): GuardarPermisos {
  if (!UUID.test(usuarioId)) throw new ReglaError(400, 'El identificador del usuario no es válido.');
  const c = (cuerpo ?? {}) as { matriz?: unknown; motivo?: unknown };
  if (!Array.isArray(c.matriz) || c.matriz.length === 0) throw new ReglaError(400, 'Indica la matriz de permisos.');
  const matriz = c.matriz.map((x) => {
    const pestana = typeof x?.pestana === 'string' ? x.pestana.trim().toUpperCase() : '';
    const nivel = typeof x?.nivel === 'string' ? x.nivel.trim().toUpperCase() : '';
    if (!pestana) throw new ReglaError(400, 'Cada permiso necesita su pestaña.');
    if (!NIVELES.includes(nivel)) throw new ReglaError(400, 'El nivel debe ser NO, VER o EDITAR.');
    return { pestana, nivel: nivel as NivelPestana };
  });
  const motivo = typeof c.motivo === 'string' ? c.motivo.trim() : '';
  if (motivo.length < 10) throw new ReglaError(400, 'Escribe el motivo del cambio (al menos 10 caracteres).');
  return { matriz, motivo };
}

/** PUT /api/admin/roles/:usuarioId → guarda la matriz (todo o nada) y devuelve el GET completo */
export async function guardarRoles(actorId: string, usuarioId: string, cuerpo: unknown, ip: string | null): Promise<RespuestaRoles> {
  const { matriz, motivo } = validarGuardar(usuarioId, cuerpo);
  await repo.guardarMatriz(actorId, usuarioId, motivo, JSON.stringify(matriz), ip);
  return listarRoles();
}
