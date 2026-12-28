import type { Request, Response } from 'express';
import { permisosDe } from '../../shared/permisos';
import { responderError } from './responder';

/** GET /api/identity/permisos: niveles efectivos por pestaña, áreas y si ve pesos (cualquier sesión) */
export async function getPermisos(req: Request, res: Response) {
  try {
    const { activo: _activo, roles: _roles, ...permisos } = await permisosDe(req.usuario!.userId);
    res.json(permisos);
  } catch (err) {
    responderError(res, err, 'permisos');
  }
}
