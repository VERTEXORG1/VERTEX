import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import * as svc from './arbol.service';

export async function getArbol(_req: Request, res: Response) {
  try {
    res.json(await svc.leerArbol());
  } catch (err) {
    responderError(res, err, 'árbol de planta');
  }
}
