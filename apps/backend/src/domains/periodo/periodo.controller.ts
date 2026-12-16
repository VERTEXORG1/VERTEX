import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import * as svc from './periodo.service';

export async function getMomento(req: Request, res: Response) {
  try {
    const { linea, desde, hasta } = req.query;
    res.json(await svc.leerMomento({ linea, desde, hasta }));
  } catch (err) {
    responderError(res, err, 'momento del periodo');
  }
}

export async function getCero(req: Request, res: Response) {
  try {
    const { cero, desde, hasta } = req.query;
    res.json(await svc.leerCero({ cero, desde, hasta }));
  } catch (err) {
    responderError(res, err, 'ficha del CERO');
  }
}
