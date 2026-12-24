import type { Request, Response } from 'express';
import { PlantaError } from '../admin-planta/admin-planta.db';
import { responderError } from '../identity/responder';
import { MES } from '../admin-espacio/admin-espacio.service';
import * as svc from './cierre.service';

function responder(res: Response, err: unknown, contexto: string) {
  if (err instanceof PlantaError) {
    res.status(err.status).json({ error: err.message, mensaje: err.message, ...(err.codigo ? { codigo: err.codigo } : {}) });
    return;
  }
  responderError(res, err, contexto);
}

const rechazar = (res: Response, mensaje: string) => res.status(400).json({ error: mensaje, mensaje });
const param = (req: Request, n: string) => (typeof req.params[n] === 'string' ? (req.params[n] as string) : '');
const leerMes = (req: Request) => (MES.test(param(req, 'mes')) ? param(req, 'mes') : null);
const MSG_MES = 'El mes debe tener formato AAAA-MM.';

export async function postCerrar(req: Request, res: Response) {
  try {
    const mes = leerMes(req);
    if (!mes) return rechazar(res, MSG_MES);
    res.status(202).json(await svc.iniciarCierre(req.usuario!.userId, mes));
  } catch (err) {
    responder(res, err, 'cierre del mes');
  }
}

export function getEstado(req: Request, res: Response) {
  const mes = leerMes(req);
  if (!mes) return rechazar(res, MSG_MES);
  res.json(svc.estadoCierre(mes));
}

export async function postCopiaDrive(req: Request, res: Response) {
  try {
    const mes = leerMes(req);
    if (!mes) return rechazar(res, MSG_MES);
    const { copias } = await svc.reintentarDrive(req.usuario!.userId, mes);
    res.json({ copias });
  } catch (err) {
    responder(res, err, 'copia a Drive');
  }
}

export async function postCopiaUsb(req: Request, res: Response) {
  try {
    const mes = leerMes(req);
    if (!mes) return rechazar(res, MSG_MES);
    if (req.body?.destino !== 'USB') return rechazar(res, 'El destino debe ser USB.');
    if (req.body?.huellaConfirmada !== true) return rechazar(res, 'Confirma que el SHA-256 del archivo guardado coincide (huellaConfirmada: true).');
    res.json(await svc.registrarCopiaUsb(req.usuario!.userId, mes));
  } catch (err) {
    responder(res, err, 'copia en USB');
  }
}

export async function postCopiaCorreo(req: Request, res: Response) {
  try {
    const mes = leerMes(req);
    if (!mes) return rechazar(res, MSG_MES);
    const destino: unknown = req.body?.destino;
    if (typeof destino !== 'string' || !(svc.DESTINOS_CORREO as readonly string[]).includes(destino)) return rechazar(res, 'El destino debe ser CORREO_1 o CORREO_2.');
    res.status(202).json(await svc.iniciarCopiaCorreo(req.usuario!.userId, mes, destino as (typeof svc.DESTINOS_CORREO)[number]));
  } catch (err) {
    responder(res, err, 'copia por correo');
  }
}

export async function getDescarga(req: Request, res: Response) {
  try {
    const mes = leerMes(req);
    if (!mes) return rechazar(res, MSG_MES);
    const id = /^\d+$/.test(param(req, 'archivoId')) ? Number(param(req, 'archivoId')) : NaN;
    if (!Number.isInteger(id)) return rechazar(res, 'El archivo debe ser un número.');
    const { ruta, nombre } = await svc.archivoParaDescarga(mes, id);
    res.download(ruta, nombre, (err) => {
      if (err && !res.headersSent) responder(res, err, 'descarga del archivo');
    });
  } catch (err) {
    responder(res, err, 'descarga del archivo');
  }
}

export async function postPurgar(req: Request, res: Response) {
  try {
    const mes = leerMes(req);
    if (!mes) return rechazar(res, MSG_MES);
    if (req.body?.confirmar !== 'PURGAR') return rechazar(res, 'Para purgar escribe PURGAR en «confirmar».');
    res.json(await svc.purgarMesArchivado(mes));
  } catch (err) {
    responder(res, err, 'purga del mes');
  }
}
