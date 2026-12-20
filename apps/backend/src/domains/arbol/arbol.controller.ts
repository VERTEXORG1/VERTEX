import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import { fechaIso } from '../periodo/periodo.service';
import * as svc from './arbol.service';

export async function getArbol(req: Request, res: Response) {
  try {
    res.json(await svc.leerArbol(fechaIso(req.query.hasta, 'hasta'), fechaIso(req.query.desde, 'desde'), svc.modoArbol(req.query.modo)));
  } catch (err) {
    responderError(res, err, 'árbol de planta');
  }
}
