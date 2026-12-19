import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import * as svc from './red.service';

export async function getVistaRed(req: Request, res: Response) {
  try {
    const { desde, hasta } = req.query;
    res.json(await svc.leerRed({ desde, hasta }));
  } catch (err) {
    responderError(res, err, 'vista de red');
  }
}
