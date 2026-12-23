import type { Request, Response } from 'express';
import { PlantaError } from '../admin-planta/admin-planta.db';
import { responderError } from '../identity/responder';
import { generarCsv } from './csv';
import * as svc from './admin-espacio.service';
import { listarCierresPantalla } from '../retencion/cierre.service';

function responder(res: Response, err: unknown, contexto: string) {
  if (err instanceof PlantaError) {
    res.status(err.status).json({ error: err.message, mensaje: err.message, ...(err.codigo ? { codigo: err.codigo } : {}) });
    return;
  }
  responderError(res, err, contexto);
}

function rechazar(res: Response, mensaje: string) {
  res.status(400).json({ error: mensaje, mensaje });
}

const param = (req: Request, n: string) => (typeof req.params[n] === 'string' ? (req.params[n] as string) : '');

/** Mes YYYY-MM válido o null */
const leerMes = (req: Request) => (svc.MES.test(param(req, 'mes')) ? param(req, 'mes') : null);

/** Línea 1–6 o null */
function leerLinea(req: Request): number | null {
  const t = param(req, 'linea');
  const n = /^\d+$/.test(t) ? Number(t) : NaN;
  return (svc.LINEAS as readonly number[]).includes(n) ? n : null;
}

export async function getEspacio(_req: Request, res: Response) {
  try {
    res.json(await svc.obtenerEspacio());
  } catch (err) {
    responder(res, err, 'espacio en disco');
  }
}

/** GET /api/admin/cierres → { cierres: CierrePantalla[] } (un mes con datos por fila: estado, pasos ejecutados, archivos y copias) */
export async function getCierres(_req: Request, res: Response) {
  try {
    res.json({ cierres: await listarCierresPantalla() });
  } catch (err) {
    responder(res, err, 'cierres mensuales');
  }
}

export async function putUmbral(req: Request, res: Response) {
  try {
    const u: unknown = req.body?.umbralPct;
    const m: unknown = req.body?.motivo;
    if (u !== null && !(typeof u === 'number' && Number.isInteger(u) && u >= 50 && u <= 95)) {
      return rechazar(res, 'El umbral debe ser «nunca» (null) o un entero entre 50 y 95.');
    }
    const motivo = typeof m === 'string' ? m.trim() : '';
    if (motivo.length < 10) return rechazar(res, 'Escribe el motivo del cambio de umbral (mínimo 10 caracteres).');
    if (motivo.length > 400) return rechazar(res, 'El motivo admite hasta 400 caracteres.');
    res.json(await svc.guardarUmbral(req.usuario!.userId, u as number | null, motivo));
  } catch (err) {
    responder(res, err, 'umbral de retención');
  }
}

export async function getCompilaciones(_req: Request, res: Response) {
  try {
    res.json({ compilaciones: await svc.listarCompilaciones() });
  } catch (err) {
    responder(res, err, 'compilaciones');
  }
}

export async function postCompilar(req: Request, res: Response) {
  try {
    const mes = leerMes(req);
    if (!mes) return rechazar(res, 'El mes debe tener formato AAAA-MM.');
    res.json(await svc.compilarMes(mes));
  } catch (err) {
    responder(res, err, 'compilación mensual');
  }
}

export async function getGrafica(req: Request, res: Response) {
  try {
    const mes = leerMes(req);
    const linea = leerLinea(req);
    if (!mes) return rechazar(res, 'El mes debe tener formato AAAA-MM.');
    if (!linea) return rechazar(res, 'La línea debe ser un número del 1 al 6.');
    const svg = await svc.graficaSvg(mes, linea);
    res
      .status(200)
      .type('image/svg+xml; charset=utf-8')
      .set('Content-Disposition', `attachment; filename="linea-${linea}-${mes}.svg"`)
      .send(svg);
  } catch (err) {
    responder(res, err, 'gráfica mensual');
  }
}

export async function getCsv(req: Request, res: Response) {
  try {
    const mes = leerMes(req);
    const linea = leerLinea(req);
    if (!mes) return rechazar(res, 'El mes debe tener formato AAAA-MM.');
    if (!linea) return rechazar(res, 'La línea debe ser un número del 1 al 6.');
    const d = await svc.datosLinea(mes, linea);
    res
      .status(200)
      .type('text/csv; charset=utf-8')
      .set('Content-Disposition', `attachment; filename="linea-${linea}-${mes}.csv"`)
      .send(generarCsv(d.filas, d.lotes));
  } catch (err) {
    responder(res, err, 'datos mensuales');
  }
}
