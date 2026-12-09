import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import * as svc from './admin-modelos.service';

export async function getModelos(_req: Request, res: Response) {
  try {
    res.json({ modelos: await svc.listarModelos() });
  } catch (err) {
    responderError(res, err, 'modelos de inversor');
  }
}
