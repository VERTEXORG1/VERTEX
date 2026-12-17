import type { NextFunction, Request, Response } from 'express';
import { DbUnavailableError } from '../../domains/equipos/equipos.service';
import { responderError } from '../../domains/identity/responder';
import { permisosDe, RANGO, type NivelPestana } from '../permisos';

/**
 * After authenticate: lets through the user whose effective level (read from the database, not the token)
 * reaches `nivel` in AT LEAST ONE of the tabs; 403 otherwise. If the database fails: 503, never lets through.
 */
export function pestana(nivel: Exclude<NivelPestana, 'NO'>, ...codigos: readonly string[]) {
  return async (req: Request, res: Response, next: NextFunction) => {
    if (!req.usuario) {
      res.status(401).json({ error: 'Inicia sesión para continuar.' });
      return;
    }
    try {
      const p = await permisosDe(req.usuario.userId);
      if (!codigos.some((c) => RANGO[(p.niveles as Record<string, NivelPestana>)[c] ?? 'NO'] >= RANGO[nivel])) {
        res.status(403).json({ error: 'No tienes permiso para esta pestaña.' });
        return;
      }
    } catch (err) {
      responderError(res, err instanceof DbUnavailableError ? err : new DbUnavailableError(err), 'permisos');
      return;
    }
    next();
  };
}
