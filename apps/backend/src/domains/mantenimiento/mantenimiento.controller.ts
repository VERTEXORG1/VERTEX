import type { Request, Response } from 'express';
import { ipDe, responderError } from '../identity/responder';
import * as svc from './mantenimiento.service';
import { plantillaSap } from './cargaSap';

/*
 * Dos peticiones iguales a la vez comparten una sola consulta (React en desarrollo pide todo dos veces y la base seguia trabajando
 * en la cancelada). No guarda nada: al responder se olvida, asi que nunca sirve datos viejos.
 */
const enCurso = new Map<string, Promise<unknown>>();
export function compartir<T>(clave: string, f: () => Promise<T>): Promise<T> {
  const ya = enCurso.get(clave) as Promise<T> | undefined;
  if (ya) return ya;
  const p = f().finally(() => enCurso.delete(clave));
  enCurso.set(clave, p);
  return p;
}

export async function getMantenimiento(req: Request, res: Response) {
  try {
    const { desde, hasta } = req.query;
    res.json(await compartir(JSON.stringify(['mant', desde, hasta]), () => svc.leerMantenimiento({ desde, hasta })));
  } catch (err) {
    responderError(res, err, 'mantenimiento');
  }
}

export async function getKpi(req: Request, res: Response) {
  try {
    const { mes, desde, hasta, causa } = req.query;
    res.json(await compartir(JSON.stringify(['kpi', mes, desde, hasta, causa]), () => svc.leerKpi({ mes, desde, hasta, causa })));
  } catch (err) {
    responderError(res, err, 'KPI de mantenimiento');
  }
}

export async function getKpiTendencia(req: Request, res: Response) {
  try {
    const { hasta, causa } = req.query;
    res.json(await compartir(JSON.stringify(['tend', hasta, causa]), () => svc.leerTendencia({ hasta, causa })));
  } catch (err) {
    responderError(res, err, 'tendencia de KPI');
  }
}

/** El cuerpo es el .xlsx tal cual (express.raw en la ruta); sin Buffer, 400. */
export async function postOrdenesSap(req: Request, res: Response) {
  try {
    const confirmar = req.query.confirmar === '1' || req.query.confirmar === 'true';
    res.json(await svc.cargarSap(req.body, confirmar, req.usuario!.userId, ipDe(req)));
  } catch (err) {
    responderError(res, err, 'carga de órdenes SAP');
  }
}

export async function getPlantillaSap(_req: Request, res: Response) {
  try {
    const buf = await plantillaSap();
    res.setHeader('Content-Type', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    res.setHeader('Content-Disposition', 'attachment; filename="plantilla_ordenes_SAP.xlsx"');
    res.send(buf);
  } catch (err) {
    responderError(res, err, 'plantilla SAP');
  }
}

export async function postValidarHojaRepuestos(req: Request, res: Response) {
  try {
    res.json(await svc.validarHojaRepuestos(req.body));
  } catch (err) {
    responderError(res, err, 'validación de la hoja de repuestos');
  }
}

export async function postHojaRepuestos(req: Request, res: Response) {
  try {
    res.json(await svc.guardarHojaRepuestos(req.body, req.usuario!.userId, ipDe(req)));
  } catch (err) {
    responderError(res, err, 'carga de la hoja de repuestos');
  }
}
