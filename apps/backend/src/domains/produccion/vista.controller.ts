import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import * as svc from './vista.service';
import { leerHistorialLote } from './historial.service';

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

export async function getHistorialLote(req: Request, res: Response) {
  const v = typeof req.params.id === 'string' ? req.params.id : '';
  const id = /^\d{1,9}$/.test(v) ? Number(v) : 0;
  if (id <= 0) {
    res.status(400).json({ error: 'El lote no es válido.', mensaje: 'El lote no es válido.' });
    return;
  }
  try {
    const r = await leerHistorialLote(id);
    if (!r) {
      res.status(404).json({ error: 'El lote no existe.', mensaje: 'El lote no existe.' });
      return;
    }
    res.json(r);
  } catch (err) {
    responderError(res, err, 'historial de lote');
  }
}
