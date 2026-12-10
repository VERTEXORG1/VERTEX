import type { Request, Response } from 'express';
import { ipDe, responderError } from '../identity/responder';
import * as svc from './admin-tablas.service';

export async function getCatalogo(_req: Request, res: Response) {
  try {
    res.json(await svc.listarCatalogo());
  } catch (err) {
    responderError(res, err, 'catálogo de tablas');
  }
}

export async function getTabla(req: Request, res: Response) {
  try {
    res.json(await svc.leerTabla(String(req.params.tabla), req.query.limite));
  } catch (err) {
    responderError(res, err, 'leer tabla');
  }
}

export async function getParametros(req: Request, res: Response) {
  try {
    res.json(await svc.listarParametros(req.query.ambito, req.query.ambitoId, req.query.todos));
  } catch (err) {
    responderError(res, err, 'parámetros');
  }
}

export async function postParametros(req: Request, res: Response) {
  try {
    res.json(await svc.guardarVigencia(req.usuario!.userId, req.body, ipDe(req)));
  } catch (err) {
    responderError(res, err, 'guardar parámetro');
  }
}
