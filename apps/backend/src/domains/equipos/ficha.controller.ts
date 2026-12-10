import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import { leerFicha } from './ficha.service';

export async function getFicha(req: Request, res: Response) {
  try {
    const { desde, hasta } = req.query;
    res.json(await leerFicha(String(req.params.cero ?? ''), { desde, hasta }));
  } catch (err) {
    responderError(res, err, 'ficha del CERO');
  }
}
