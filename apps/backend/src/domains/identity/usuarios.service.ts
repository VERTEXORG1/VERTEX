import { hashPassword } from './identity.service';
import * as repo from './identity.repository';
import { ReglaError } from './identity.repository';
import type { CambiosUsuario, NuevoUsuario } from './identity.repository';
import { generarPasswordTemporal } from './password-policy';
import { PESTANAS, vaciarCachePermisos } from '../../shared/permisos';

/*
 * User administration (ADR 0007): no self sign-up; ADMINISTRADOR and
 * ING_MANTENIMIENTO create users and reset passwords. The server generates
 * the temporary password, returns it once and stores only its hash; the
 * user must change it on the first sign-in. The procedures check the roles
 * again and audit every action.
 */

const USERNAME = /^[a-z0-9._-]{3,50}$/;
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export const listarUsuarios = repo.listarUsuarios;
export const listarRoles = repo.listarRoles;

/** Request body → NuevoUsuario, or ReglaError(400) with the first problem */
export function leerNuevoUsuario(body: unknown): NuevoUsuario {
  const b = (body ?? {}) as Record<string, unknown>;
  const texto = (v: unknown) => (typeof v === 'string' ? v.trim() : '');
  const username = texto(b.username).toLowerCase();
  const nombre = texto(b.nombre);
  const email = texto(b.email).toLowerCase() || null;
  const rol = texto(b.rol);

  if (!USERNAME.test(username)) {
    throw new ReglaError(400, 'El usuario debe tener de 3 a 50 caracteres: letras minúsculas, números, punto, guion o guion bajo.');
  }
  if (!nombre || nombre.length > 100) throw new ReglaError(400, 'El nombre es obligatorio (máximo 100 caracteres).');
  if (email && (email.length > 150 || !EMAIL.test(email))) throw new ReglaError(400, 'El correo no es válido.');
  if (!rol) throw new ReglaError(400, 'Elige un rol.');
  const pestanas = leerPestanas(b.pestanas);
  return { username, nombre, email, rol, ...(pestanas ? { pestanas } : {}) };
}

/** pestanas?: {pestana, nivel}[] del alta; NO, VER o EDITAR */
function leerPestanas(v: unknown): NuevoUsuario['pestanas'] {
  if (v === undefined || v === null) return undefined;
  if (!Array.isArray(v)) throw new ReglaError(400, 'Las pestañas no son válidas.');
  return v.map((x) => {
    const pestana = typeof x?.pestana === 'string' ? x.pestana.trim().toUpperCase() : '';
    const nivel = typeof x?.nivel === 'string' ? x.nivel.trim().toUpperCase() : '';
    if (!(PESTANAS as readonly string[]).includes(pestana)) throw new ReglaError(400, 'Hay una pestaña que no existe.');
    if (!['NO', 'VER', 'EDITAR'].includes(nivel)) throw new ReglaError(400, 'El nivel debe ser NO, VER o EDITAR.');
    return { pestana, nivel };
  });
}

/** Cuerpo del PUT: nombre, email ('' = quitar) y rol */
export function leerCambios(body: unknown): CambiosUsuario {
  const b = (body ?? {}) as Record<string, unknown>;
  if (typeof b.nombre !== 'string' || typeof b.email !== 'string' || typeof b.rol !== 'string') {
    throw new ReglaError(400, 'Indica nombre, correo y rol.');
  }
  const nombre = b.nombre.trim();
  const email = b.email.trim().toLowerCase();
  const rol = b.rol.trim();
  if (!nombre || nombre.length > 100) throw new ReglaError(400, 'El nombre es obligatorio (máximo 100 caracteres).');
  if (email && (email.length > 150 || !EMAIL.test(email))) throw new ReglaError(400, 'El correo no es válido.');
  if (!rol) throw new ReglaError(400, 'Elige un rol.');
  return { nombre, email, rol };
}

// Todo cambio de usuario vacía la caché: la sesión abierta lo nota en la siguiente petición
async function cambiando<T>(fn: () => Promise<T>): Promise<T> {
  try {
    return await fn();
  } finally {
    vaciarCachePermisos();
  }
}

export const editarUsuario = (actorId: string, id: string, cambios: CambiosUsuario, ip: string | null) =>
  cambiando(() => repo.editarUsuario(actorId, id, cambios, 'Edición desde Usuarios', ip));

export const activarUsuario = (actorId: string, id: string, activo: boolean, ip: string | null) =>
  cambiando(() => repo.editarUsuario(actorId, id, { activo }, activo ? 'Reactivación desde Usuarios' : 'Suspensión desde Usuarios', ip));

export const retirarUsuario = (actorId: string, id: string, ip: string | null) =>
  cambiando(() => repo.retirarUsuario(actorId, id, 'Eliminado desde Usuarios', ip));

/** Creates the user with a temporary password, returned only here */
export async function crearUsuario(actorId: string, datos: NuevoUsuario, ip: string | null) {
  const passwordTemporal = generarPasswordTemporal();
  const hash = await hashPassword(passwordTemporal);
  const usuarioId = await cambiando(() => repo.crearUsuario(actorId, datos, hash, ip));
  return { usuario_id: usuarioId, username: datos.username, password_temporal: passwordTemporal };
}

/** Gives another user a new temporary password, returned only here */
export async function restablecerPassword(actorId: string, usuarioId: string, ip: string | null) {
  const passwordTemporal = generarPasswordTemporal();
  await repo.restablecerPassword(actorId, usuarioId, await hashPassword(passwordTemporal), ip);
  return { usuario_id: usuarioId, password_temporal: passwordTemporal };
}
