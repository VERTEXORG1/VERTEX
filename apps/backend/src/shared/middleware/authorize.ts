import type { NextFunction, Request, Response } from 'express';

/**
 * After authenticate: lets through users with at least one of the roles
 * (codes of seguridad.Roles); 403 otherwise. The procedures check the roles again
 * against the database.
 */
export function authorize(...roles: readonly string[]) {
  return autorizarRoles('No tienes permiso para esta acción.', ...roles);
}

/** Igual que authorize, con el mensaje 403 que se indique */
export function autorizarRoles(mensaje: string, ...roles: readonly string[]) {
  return (req: Request, res: Response, next: NextFunction) => {
    if (!req.usuario?.rol.some((r) => roles.includes(r))) {
      res.status(403).json({ error: mensaje });
      return;
    }
    next();
  };
}
