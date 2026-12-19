import type { Request, Response } from 'express';
import { ipDe, responderError } from '../identity/responder';
import { permisosDe } from '../../shared/permisos';
import * as svc from './energia.service';

export async function getVistaEnergia(req: Request, res: Response) {
  try {
    const { desde, hasta, lote } = req.query;
    res.json(await svc.leerEnergia({ desde, hasta, lote }, (await permisosDe(req.usuario!.userId)).verCostos));
  } catch (err) {
    responderError(res, err, 'vista de energía');
  }
}

const FECHA = /^\d{4}-\d{2}-\d{2}$/;
const fechaValida = (v: unknown): v is string => typeof v === 'string' && FECHA.test(v) && !Number.isNaN(Date.parse(`${v}T00:00:00Z`)) && new Date(`${v}T00:00:00Z`).toISOString().slice(0, 10) === v;
const idOpc = (v: unknown) => (v === null || v === undefined ? null : typeof v === 'number' && Number.isInteger(v) && v > 0 ? v : false);

/** Valida lo común (valor > 0, vigencia, motivo); devuelve el error en español o los campos limpios */
function vigenciaMotivo(b: Record<string, unknown>, campoValor: string, etiqueta: string) {
  const valor = b[campoValor];
  if (typeof valor !== 'number' || !Number.isFinite(valor) || valor <= 0) return `${etiqueta} debe ser un número mayor que 0.`;
  if (!fechaValida(b.desde)) return 'La fecha «desde» debe tener formato AAAA-MM-DD.';
  const hasta = b.hasta ?? null;
  if (hasta !== null && !fechaValida(hasta)) return 'La fecha «hasta» debe tener formato AAAA-MM-DD o ir vacía.';
  if (hasta !== null && (hasta as string) < b.desde) return 'La fecha «hasta» no puede ser anterior a «desde».';
  const motivo = typeof b.motivo === 'string' ? b.motivo.trim() : '';
  if (motivo.length < 10 || motivo.length > 300) return 'El motivo debe tener entre 10 y 300 caracteres.';
  return { valor, desde: b.desde as string, hasta: hasta as string | null, motivo };
}

export async function putPrecioProducto(req: Request, res: Response) {
  try {
    const b = (req.body ?? {}) as Record<string, unknown>;
    const productoId = idOpc(b.productoId), formatoId = idOpc(b.formatoId);
    if (productoId === false || formatoId === false) return void res.status(400).json({ error: 'Producto y formato deben ser un identificador válido o ir vacíos.' });
    const calidad = typeof b.calidad === 'string' ? b.calidad.trim().toUpperCase() : '';
    if (!/^[A-Z_]{1,30}$/.test(calidad)) return void res.status(400).json({ error: 'Indica la calidad.' });
    const v = vigenciaMotivo(b, 'copM2', 'El precio por m²');
    if (typeof v === 'string') return void res.status(400).json({ error: v });
    res.json(await svc.guardarPrecioProducto(req.usuario!.userId, ipDe(req), { productoId, formatoId, calidad, copM2: v.valor, desde: v.desde, hasta: v.hasta, motivo: v.motivo }));
  } catch (err) {
    responderError(res, err, 'energia precio producto');
  }
}

export async function putTarifa(req: Request, res: Response) {
  try {
    const b = (req.body ?? {}) as Record<string, unknown>;
    const franja = b.franja === undefined || b.franja === null ? 'UNICA' : typeof b.franja === 'string' ? b.franja.trim().toUpperCase() : '';
    if (!/^[A-Z_]{1,30}$/.test(franja)) return void res.status(400).json({ error: 'La franja no es válida.' });
    const v = vigenciaMotivo(b, 'copKwh', 'El valor del kWh');
    if (typeof v === 'string') return void res.status(400).json({ error: v });
    res.json(await svc.guardarTarifa(req.usuario!.userId, ipDe(req), { copKwh: v.valor, desde: v.desde, hasta: v.hasta, franja, motivo: v.motivo }));
  } catch (err) {
    responderError(res, err, 'energia tarifa');
  }
}
