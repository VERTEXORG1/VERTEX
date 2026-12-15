import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import * as svc from './c3.service';

export async function getC3(req: Request, res: Response) {
  try {
    res.json(await svc.leerProduccionC3({ desde: req.query.desde, hasta: req.query.hasta, lote: req.query.lote }));
  } catch (err) {
    responderError(res, err, 'producción C3');
  }
}

export async function getC3Lote(req: Request, res: Response) {
  try {
    res.json(await svc.leerDetalleLoteC3(req.params.loteId, { desde: req.query.desde, hasta: req.query.hasta }));
  } catch (err) {
    responderError(res, err, 'detalle de lote C3');
  }
}
