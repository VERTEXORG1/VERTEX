import type { NextFunction, Request, Response } from 'express';
import jwt from 'jsonwebtoken';
import { DbUnavailableError } from '../../domains/equipos/equipos.service';
import { responderError } from '../../domains/identity/responder';
import type { TokenPayload } from '../../domains/identity/types/auth.types';
import { permisosDe } from '../permisos';
import { rutaPermitidaSinPlanta, sinAreaDePlanta } from './sinPlanta';

const SESION_TERMINADA = 'Tu sesión terminó; vuelve a iniciar sesión.';

/**
 * Requires a valid "Authorization: Bearer <JWT>" and leaves its claims in
 * req.usuario, with the roles the database has TODAY (not the token's). A
 * suspended or retired user gets 401. A token with debe_cambiar (temporary
 * password) only passes where the password change is allowed. Without the
 * plant areas only the whitelist passes (sinPlanta.ts). Database down: 503.
 */
function crearAuthenticate(permitirCambioPendiente: boolean) {
  return async (req: Request, res: Response, next: NextFunction) => {
    const [tipo, token] = (req.headers.authorization ?? '').split(' ');
    if (tipo !== 'Bearer' || !token) {
      res.status(401).json({ error: 'Inicia sesión para continuar.' });
      return;
    }

    let payload: TokenPayload;
    try {
      payload = jwt.verify(token, process.env.JWT_SECRET as string, { algorithms: ['HS256'] }) as TokenPayload;
    } catch {
      res.status(401).json({ error: SESION_TERMINADA });
      return;
    }
    if (typeof payload?.userId !== 'string' || !Array.isArray(payload.rol)) {
      res.status(401).json({ error: SESION_TERMINADA });
      return;
    }

    let permisos;
    try {
      permisos = await permisosDe(payload.userId);
    } catch (err) {
      responderError(res, err instanceof DbUnavailableError ? err : new DbUnavailableError(err), 'sesión');
      return;
    }
    if (!permisos.activo) {
      res.status(401).json({ error: SESION_TERMINADA });
      return;
    }

    if (payload.debe_cambiar && !permitirCambioPendiente) {
      res.status(403).json({ error: 'Debes cambiar tu contraseña antes de continuar.', debe_cambiar: true });
      return;
    }

    if (sinAreaDePlanta(permisos) && !rutaPermitidaSinPlanta(req, payload)) {
      res.status(403).json({
        error: permisos.areas.INSUMOS_GAS === 'NO' ? 'Tu usuario no tiene áreas habilitadas.' : 'Tu usuario solo puede consultar la estación de GLP.',
      });
      return;
    }

    req.usuario = { ...payload, rol: permisos.roles };
    next();
  };
}

/** Signed-in user who already changed their temporary password */
export const authenticate = crearAuthenticate(false);

/** Signed-in user, also with a pending password change (the change itself) */
export const authenticateCambioPendiente = crearAuthenticate(true);
