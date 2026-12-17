import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import { permisosDe } from '../../shared/permisos';
import * as svc from './energia.service';

export async function getEnergiaC3(req: Request, res: Response) {
  try {
    const { desde, hasta, lote } = req.query;
    res.json(await svc.leerEnergiaC3({ desde, hasta, lote }, (await permisosDe(req.usuario!.userId)).verCostos));
  } catch (err) {
    responderError(res, err, 'energia C3');
  }
}
