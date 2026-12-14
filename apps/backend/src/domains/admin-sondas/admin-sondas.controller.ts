import type { Request, Response } from 'express';
import { ipDe, responderError } from '../identity/responder';
import * as svc from './admin-sondas.service';

const texto = (v: unknown) => (typeof v === 'string' ? v.trim() : '');
const ROM = /^[0-9A-Fa-f]{16}$/;

function rechazar(res: Response, mensaje: string) {
  res.status(400).json({ error: mensaje });
}

/** ROM en mayusculas (16 hexadecimales), o null si falta o es invalido */
function leerRom(v: unknown): string | null {
  const rom = texto(v).toUpperCase();
  return ROM.test(rom) ? rom : null;
}

function responder(res: Response, err: unknown, contexto: string) {
  if (err instanceof svc.TrasladoSinConfirmarError) {
    res.status(409).json({ error: err.message, requiereConfirmacion: true, ceroActual: err.ceroActual });
    return;
  }
  responderError(res, err, contexto);
}

export async function getOpcion(_req: Request, res: Response) {
  try {
    res.json(await svc.leerOpcion());
  } catch (err) {
    responder(res, err, 'lectura de la opción');
  }
}

export async function putOpcion(req: Request, res: Response) {
  const opcion = texto(req.body?.opcion);
  const motivo = texto(req.body?.motivo);
  if (opcion !== 'A' && opcion !== 'B') return rechazar(res, 'La opción debe ser A o B.');
  if (!motivo) return rechazar(res, 'El motivo es obligatorio.');
  try {
    res.json(await svc.cambiarOpcion(req.usuario!.userId, opcion, motivo, ipDe(req)));
  } catch (err) {
    responder(res, err, 'cambio de opción');
  }
}

export async function getSondas(req: Request, res: Response) {
  try {
    res.json({ sondas: await svc.listarSondas(req.usuario!.userId) });
  } catch (err) {
    responder(res, err, 'listado de sondas');
  }
}

export async function postSonda(req: Request, res: Response) {
  const rom = leerRom(req.body?.rom);
  if (!rom) return rechazar(res, 'El ROM de la sonda es obligatorio (16 caracteres hexadecimales).');
  const alias = texto(req.body?.alias) || null;
  if (alias && alias.length > 100) return rechazar(res, 'El alias admite hasta 100 caracteres.');
  try {
    res.status(201).json(await svc.registrarSonda(req.usuario!.userId, rom, alias, ipDe(req)));
  } catch (err) {
    responder(res, err, 'registro de sonda');
  }
}

export async function postAsignar(req: Request, res: Response) {
  const rom = leerRom(req.body?.rom);
  const motivo = texto(req.body?.motivo);
  const cero = texto(req.params.codigo);
  if (!rom) return rechazar(res, 'El ROM de la sonda es obligatorio (16 caracteres hexadecimales).');
  if (!motivo) return rechazar(res, 'El motivo es obligatorio.');
  if (!cero || cero.length > 30) return rechazar(res, 'El código del CERO no es válido.');
  const funcion = texto(req.body?.funcion_codigo) || null;
  if (funcion && funcion.length > 20) return rechazar(res, 'El código de la función no es válido.');
  try {
    res.json(await svc.asignarSonda(req.usuario!.userId, rom, cero, motivo, req.body?.confirmarTraslado === true, ipDe(req), funcion));
  } catch (err) {
    responder(res, err, 'asignación de sonda');
  }
}

function accionSobreSonda(
  contexto: string,
  fn: (actor: string, rom: string, motivo: string, ip: string | null) => Promise<unknown>,
) {
  return async (req: Request, res: Response) => {
    const rom = leerRom(req.params.rom);
    const motivo = texto(req.body?.motivo);
    if (!rom) return rechazar(res, 'El ROM de la sonda no es válido.');
    if (!motivo) return rechazar(res, 'El motivo es obligatorio.');
    try {
      res.json(await fn(req.usuario!.userId, rom, motivo, ipDe(req)));
    } catch (err) {
      responder(res, err, contexto);
    }
  };
}

export const postDesasignar = accionSobreSonda('desasignación de sonda', (a, r, m, ip) => svc.desasignarSonda(a, r, m, ip));
export const postBaja = accionSobreSonda('baja de sonda', (a, r, m, ip) => svc.bajaSonda(a, r, m, ip));

export async function getHistorial(req: Request, res: Response) {
  const rom = leerRom(req.params.rom);
  if (!rom) return rechazar(res, 'El ROM de la sonda no es válido.');
  try {
    res.json({ historial: await svc.historialSonda(req.usuario!.userId, rom) });
  } catch (err) {
    responder(res, err, 'historial de sonda');
  }
}
