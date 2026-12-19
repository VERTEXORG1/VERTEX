import type { NextFunction, Request, Response } from 'express';
import { DbUnavailableError } from '../../domains/equipos/equipos.service';
import { responderError } from '../../domains/identity/responder';
import { permisosDe } from '../permisos';

/**
 * After authenticate: lets through whoever edits MANTENIMIENTO or has the CARGAR_ORDENES_MANT action
 * (read from the database, not the token); 403 otherwise. If the database fails: 503, never lets through.
 */
export async function puedeCargarOrdenes(req: Request, res: Response, next: NextFunction) {
  if (!req.usuario) {
    res.status(401).json({ error: 'Inicia sesión para continuar.' });
    return;
  }
  try {
    const p = await permisosDe(req.usuario.userId);
    if (p.niveles.MANTENIMIENTO !== 'EDITAR' && !p.cargarOrdenes) {
      res.status(403).json({ error: 'No tienes permiso para cargar órdenes de mantenimiento.' });
      return;
    }
  } catch (err) {
    responderError(res, err instanceof DbUnavailableError ? err : new DbUnavailableError(err), 'permisos');
    return;
  }
  next();
}
