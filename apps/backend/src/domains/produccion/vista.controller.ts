import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import * as svc from './vista.service';

export async function getVistaProduccion(req: Request, res: Response) {
  try {
    res.json(await svc.leerProduccion({ desde: req.query.desde, hasta: req.query.hasta, lote: req.query.lote }));
  } catch (err) {
    responderError(res, err, 'vista de producción');
  }
}

export async function getDetalleLote(req: Request, res: Response) {
  try {
    res.json(await svc.leerDetalleLote(req.params.loteId, { desde: req.query.desde, hasta: req.query.hasta }));
  } catch (err) {
    responderError(res, err, 'detalle de lote');
  }
}
