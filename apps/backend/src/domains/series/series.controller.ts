import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import * as svc from './series.service';

export async function getSeries(req: Request, res: Response) {
  try {
    res.json(await svc.leerSerie(req.query));
  } catch (err) {
    responderError(res, err, 'series');
  }
}

export async function getResumen(req: Request, res: Response) {
  try {
    res.json(await svc.leerResumen(req.query, !!req.usuario?.rol.includes('ADMINISTRADOR')));
  } catch (err) {
    responderError(res, err, 'resumen del dashboard');
  }
}
