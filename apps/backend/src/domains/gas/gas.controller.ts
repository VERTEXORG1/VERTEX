import type { Request, Response } from 'express';
import * as svc from './gas.service';

const PASE_INVALIDO = 'El pase de la estación no es válido o venció; vuelve a abrirla.';

function responderFallo(res: Response, err: unknown) {
  if (err instanceof svc.NoDisponible) {
    res.status(503).json({ error: 'La estación de gas no está disponible.' });
    return;
  }
  console.error('estación de gas:', err instanceof Error ? err.message : err);
  res.status(500).json({ error: 'No se pudo abrir la estación de gas.' });
}

export async function postPase(req: Request, res: Response) {
  try {
    const { exp } = req.usuario as { exp?: number };
    if (!exp) {
      res.status(401).json({ error: 'Tu sesión terminó; vuelve a iniciar sesión.' });
      return;
    }
    const html = await svc.leerArchivo(svc.HTML);
    res.json({ url: `/api/gas/ver/${svc.firmarPase(html.numero, exp)}/${svc.HTML}`, version: html.huella });
  } catch (err) {
    responderFallo(res, err);
  }
}

export async function getVersion(_req: Request, res: Response) {
  try {
    res.json({ version: (await svc.leerArchivo(svc.HTML)).huella });
  } catch (err) {
    responderFallo(res, err);
  }
}

/** Sin cabecera Authorization (lo pide un iframe): la llave es el pase de la ruta */
export async function getArchivo(req: Request, res: Response) {
  res.set({
    'Cache-Control': 'private, no-store',
    'X-Content-Type-Options': 'nosniff',
    'Referrer-Policy': 'no-referrer',
    'Content-Security-Policy': "frame-ancestors 'self'",
  });
  const nombre = req.params.archivo;
  if (nombre !== svc.HTML && nombre !== svc.DATOS) {
    res.status(404).json({ error: 'Archivo no encontrado.' });
    return;
  }
  const version = svc.versionDelPase(String(req.params.pase));
  if (version === null) {
    res.status(401).json({ error: PASE_INVALIDO });
    return;
  }
  try {
    const { texto } = await svc.leerArchivo(nombre);
    if (nombre === svc.HTML) res.type('text/html; charset=utf-8').send(texto);
    else res.type('text/javascript; charset=utf-8').send(svc.datosParaPase(texto, version));
  } catch (err) {
    responderFallo(res, err);
  }
}
