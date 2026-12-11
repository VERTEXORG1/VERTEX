import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import * as svc from './graficas.service';

export async function getObjetos(_req: Request, res: Response) {
  try {
    res.json(await svc.leerObjetos());
  } catch (err) {
    responderError(res, err, 'objetos de gráficas');
  }
}

export async function getSeries(req: Request, res: Response) {
  try {
    res.json(await svc.leerSeries(req.query));
  } catch (err) {
    responderError(res, err, 'series de gráficas');
  }
}

export async function getVistas(req: Request, res: Response) {
  try {
    res.json(await svc.listarVistas(req.usuario!.userId));
  } catch (err) {
    responderError(res, err, 'vistas de gráficas');
  }
}

export async function postVista(req: Request, res: Response) {
  try {
    res.json(await svc.guardarVista(req.usuario!.userId, req.body));
  } catch (err) {
    responderError(res, err, 'guardar vista de gráficas');
  }
}

export async function deleteVista(req: Request, res: Response) {
  try {
    await svc.borrarVista(req.usuario!.userId, String(req.params.id));
    res.status(204).end();
  } catch (err) {
    responderError(res, err, 'borrar vista de gráficas');
  }
}
