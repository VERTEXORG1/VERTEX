import type { Request, Response } from 'express';
import { permisosDe } from '../../shared/permisos';
import { responderError } from './responder';

/** GET /api/identity/permisos: nivel efectivo por pestaña y si ve pesos (cualquier sesión) */
export async function getPermisos(req: Request, res: Response) {
  try {
    res.json(await permisosDe(req.usuario!.userId));
  } catch (err) {
    responderError(res, err, 'permisos');
  }
}
