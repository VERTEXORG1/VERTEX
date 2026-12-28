import { apiFetch } from '../auth/auth.service';
import type { NivelPestana } from '../../contracts/roles';

/** Row of GET /api/identity/usuarios (no hashes) */
export interface UsuarioListado {
  usuario_id: string;
  username: string;
  nombre: string;
  email: string | null;
  activo: boolean;
  roles: string[];
  debe_cambiar_password: boolean;
  bloqueado: boolean;
  /** UTC ISO date, null if never signed in */
  ultimo_acceso: string | null;
}

export interface Rol {
  codigo: string;
  nombre: string;
}

/** Lo que se puede editar de un usuario; el nombre de usuario no cambia */
export interface DatosUsuario {
  nombre: string;
  email: string;
  rol: string;
}

export interface NuevoUsuario extends DatosUsuario {
  username: string;
  /** Las que nace viendo; sin fila, no la ve */
  pestanas: { pestana: string; nivel: NivelPestana }[];
}

/** Temporary password returned by the backend: shown once, never stored */
export interface PasswordTemporal {
  usuario_id: string;
  password_temporal: string;
}

export const listarUsuarios = () =>
  apiFetch<{ usuarios: UsuarioListado[] }>('/api/identity/usuarios').then((r) => r.usuarios);

export const listarRoles = () => apiFetch<{ roles: Rol[] }>('/api/identity/roles').then((r) => r.roles);

/** Needs the admin's own password (re-authentication) */
export const crearUsuario = (datos: NuevoUsuario, passwordActual: string) =>
  apiFetch<PasswordTemporal>('/api/identity/usuarios', {
    method: 'POST',
    body: { ...datos, email: datos.email.trim() || null, password_actual: passwordActual },
  });

/** Needs the admin's own password (re-authentication) */
export const restablecerPassword = (usuarioId: string, passwordActual: string) =>
  apiFetch<PasswordTemporal>(`/api/identity/usuarios/${encodeURIComponent(usuarioId)}/restablecer`, {
    method: 'POST',
    body: { password_actual: passwordActual },
  });

const rutaUsuario = (usuarioId: string) => `/api/identity/usuarios/${encodeURIComponent(usuarioId)}`;

/** email '' lo quita. Needs the admin's own password */
export const editarUsuario = (usuarioId: string, datos: DatosUsuario, passwordActual: string) =>
  apiFetch<{ ok: true }>(rutaUsuario(usuarioId), { method: 'PUT', body: { ...datos, password_actual: passwordActual } });

export const suspenderUsuario = (usuarioId: string, passwordActual: string) =>
  apiFetch<{ ok: true }>(`${rutaUsuario(usuarioId)}/suspender`, { method: 'POST', body: { password_actual: passwordActual } });

export const reactivarUsuario = (usuarioId: string, passwordActual: string) =>
  apiFetch<{ ok: true }>(`${rutaUsuario(usuarioId)}/reactivar`, { method: 'POST', body: { password_actual: passwordActual } });

/** borrado: true = no tenía historial y se borró del todo; false = quedó retirado con su registro */
export const retirarUsuario = (usuarioId: string, passwordActual: string) =>
  apiFetch<{ borrado: boolean }>(rutaUsuario(usuarioId), { method: 'DELETE', body: { password_actual: passwordActual } });
