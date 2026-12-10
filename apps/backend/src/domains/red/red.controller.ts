import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import * as svc from './red.service';

export async function getRedC3(req: Request, res: Response) {
  try {
    const { desde, hasta } = req.query;
    res.json(await svc.leerRedC3({ desde, hasta }));
  } catch (err) {
    responderError(res, err, 'red C3');
  }
}
