import type { Request, Response } from 'express';
import { esSoloGas } from '../../shared/middleware/soloGas';
import { permisosDe, sinPermisos } from '../../shared/permisos';
import { responderError } from './responder';

/** GET /api/identity/permisos: nivel efectivo por pestaña y si ve pesos (cualquier sesión); soloGas: rol de la estación de GLP, sin pestañas */
export async function getPermisos(req: Request, res: Response) {
  try {
    const soloGas = esSoloGas(req.usuario!);
    res.json({ ...(soloGas ? sinPermisos() : await permisosDe(req.usuario!.userId)), soloGas });
  } catch (err) {
    responderError(res, err, 'permisos');
  }
}
