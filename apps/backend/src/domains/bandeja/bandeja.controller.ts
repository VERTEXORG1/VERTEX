import type { Request, Response } from 'express';
import { ipDe, responderError } from '../identity/responder';
import { permisosDe } from '../../shared/permisos';
import * as svc from './bandeja.service';

export async function getBandeja(req: Request, res: Response) {
  try {
    const { linea, cero, desde, hasta } = req.query;
    const { verCostos } = await permisosDe(req.usuario!.userId);
    res.json(await svc.leerBandeja({ linea, cero, desde, hasta }, new Date(), verCostos));
  } catch (err) {
    responderError(res, err, 'bandeja');
  }
}

export async function getSerie(req: Request, res: Response) {
  try {
    res.json(await svc.leerSerie(String(req.params.id ?? '')));
  } catch (err) {
    responderError(res, err, 'serie del caso');
  }
}

export async function postGestionar(req: Request, res: Response) {
  try {
    const cuerpo = (req.body ?? {}) as Record<string, unknown>;
    res.json(await svc.gestionarCaso(String(req.params.id ?? ''), req.usuario!.userId, ipDe(req), cuerpo));
  } catch (err) {
    responderError(res, err, 'gestión del caso');
  }
}
