import type { Request, Response } from 'express';
import { responderError } from '../identity/responder';
import * as svc from './mantenimiento.service';

export async function getMantenimiento(req: Request, res: Response) {
  try {
    const { desde, hasta } = req.query;
    res.json(await svc.leerMantenimiento({ desde, hasta }));
  } catch (err) {
    responderError(res, err, 'mantenimiento');
  }
}

export async function getKpi(req: Request, res: Response) {
  try {
    res.json(await svc.leerKpi({ mes: req.query.mes }));
  } catch (err) {
    responderError(res, err, 'KPI de mantenimiento');
  }
}
