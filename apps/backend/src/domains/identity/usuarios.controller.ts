import type { Request, Response } from 'express';
import { ipDe, responderError } from './responder';
import {
  activarUsuario, crearUsuario, editarUsuario, leerCambios, leerNuevoUsuario, listarRoles, listarUsuarios, restablecerPassword, retirarUsuario,
} from './usuarios.service';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** GET /api/identity/usuarios → { usuarios } (no hashes) */
export async function listar(_req: Request, res: Response) {
  try {
    res.json({ usuarios: await listarUsuarios() });
  } catch (err) {
    responderError(res, err, 'listado de usuarios');
  }
}

/** GET /api/identity/roles → { roles: [{ codigo, nombre }] } */
export async function roles(_req: Request, res: Response) {
  try {
    res.json({ roles: await listarRoles() });
  } catch (err) {
    responderError(res, err, 'listado de roles');
  }
}

/**
 * POST /api/identity/usuarios  body: { username, nombre, email?, rol, password_actual }
 * → 201 { usuario_id, username, password_temporal } (shown once)
 */
export async function crear(req: Request, res: Response) {
  try {
    const datos = leerNuevoUsuario(req.body);
    res.status(201).json(await crearUsuario(req.usuario!.userId, datos, ipDe(req)));
  } catch (err) {
    responderError(res, err, 'creación de usuario');
  }
}

/**
 * POST /api/identity/usuarios/:id/restablecer  body: { password_actual }
 * → { usuario_id, password_temporal } (shown once)
 */
export async function restablecer(req: Request, res: Response) {
  const id = String(req.params.id ?? '');
  if (!UUID.test(id)) {
    res.status(404).json({ error: 'Usuario no encontrado.' });
    return;
  }
  try {
    res.json(await restablecerPassword(req.usuario!.userId, id, ipDe(req)));
  } catch (err) {
    responderError(res, err, 'restablecimiento de contraseña');
  }
}

/** Acción sobre /usuarios/:id: id mal formado → 404; el resultado de `fn` es el cuerpo de la respuesta */
function sobreUsuario(contexto: string, fn: (req: Request, id: string) => Promise<object>) {
  return async (req: Request, res: Response) => {
    const id = String(req.params.id ?? '');
    if (!UUID.test(id)) {
      res.status(404).json({ error: 'Usuario no encontrado.' });
      return;
    }
    try {
      res.json(await fn(req, id));
    } catch (err) {
      responderError(res, err, contexto);
    }
  };
}

/** PUT /api/identity/usuarios/:id  body: { nombre, email, rol, password_actual } → { ok } */
export const editar = sobreUsuario('edición de usuario', async (req, id) => {
  await editarUsuario(req.usuario!.userId, id, leerCambios(req.body), ipDe(req));
  return { ok: true };
});

/** POST /api/identity/usuarios/:id/suspender | reactivar  body: { password_actual } → { ok } */
const activar = (activo: boolean) =>
  sobreUsuario(activo ? 'reactivación' : 'suspensión', async (req, id) => {
    await activarUsuario(req.usuario!.userId, id, activo, ipDe(req));
    return { ok: true };
  });
export const suspender = activar(false);
export const reactivar = activar(true);

/** DELETE /api/identity/usuarios/:id  body: { password_actual } → { borrado } */
export const eliminar = sobreUsuario('eliminación de usuario', async (req, id) => ({
  borrado: await retirarUsuario(req.usuario!.userId, id, ipDe(req)),
}));
