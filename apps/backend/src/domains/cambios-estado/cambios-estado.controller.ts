import type { Request, Response } from 'express';
import { PlantaError } from '../admin-planta/admin-planta.db';
import { ipDe, responderError } from '../identity/responder';
import * as svc from './cambios-estado.service';

const ENTERO_POSITIVO = /^[1-9]\d{0,9}$/;
const MAX_INT = 2147483647;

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

/** Revisa los puntos (si otra revisión está en curso, se lista igual) y devuelve la lista */
export async function getCambios(_req: Request, res: Response) {
  try {
    try {
      await svc.detectar();
    } catch (err) {
      if (!(err instanceof PlantaError && err.codigo === 'OCUPADO')) throw err;
    }
    res.json(await svc.listar());
  } catch (err) {
    responder(res, err, 'cambios de estado');
  }
}

export async function postClasificar(req: Request, res: Response) {
  try {
    const id = typeof req.params.id === 'string' ? req.params.id : '';
    const motivo = (typeof req.body?.motivo === 'string' ? req.body.motivo.trim().toUpperCase() : '') as svc.Motivo;
    const notaCruda: unknown = req.body?.nota;
    const nota = typeof notaCruda === 'string' && notaCruda.trim() ? notaCruda.trim() : null;
    const cambioNum = ENTERO_POSITIVO.test(id) ? Number(id) : 0;
    if (!cambioNum || cambioNum > MAX_INT) return rechazar(res, 'El aviso no es válido.');
    if (!svc.MOTIVOS.includes(motivo)) return rechazar(res, 'Elige un motivo: retirado, sonda dañada, mantenimiento, apagado u otro.');
    if (notaCruda != null && typeof notaCruda !== 'string') return rechazar(res, 'La nota debe ser texto.');
    if (nota && nota.length > 500) return rechazar(res, 'La nota admite hasta 500 caracteres.');
    res.json(await svc.clasificar(req.usuario!.userId, cambioNum, motivo, nota, ipDe(req)));
  } catch (err) {
    responder(res, err, 'clasificación de cambio de estado');
  }
}
