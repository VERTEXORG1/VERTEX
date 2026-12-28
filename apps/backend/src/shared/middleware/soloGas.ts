import type { Request } from 'express';
import type { TokenPayload } from '../../domains/identity/types/auth.types';

/*
 * Rol de solo consulta de la estación de GLP (seguridad.Roles). Lista blanca: todo lo que no esté aquí se niega,
 * también las rutas que se agreguen después. Restringe siempre, aunque el usuario tenga además otros roles.
 */
export const ROL_SOLO_GAS = 'CONSULTA_GLP';

const PERMITIDAS = new Set(['POST /api/gas/pase', 'GET /api/gas/version', 'GET /api/identity/permisos']);
/** Solo con clave temporal pendiente: es la forma de dejarla */
const CAMBIO_CLAVE = 'POST /api/identity/password/cambiar';

export const esSoloGas = (usuario: TokenPayload) => usuario.rol.includes(ROL_SOLO_GAS);

/** Método y ruta completa exactos (distingue mayúsculas; solo se ignora una barra final): ante la duda, se niega */
export function rutaPermitidaSoloGas(req: Request, usuario: TokenPayload): boolean {
  const ruta = `${req.method} ${(req.baseUrl + req.path).replace(/\/$/, '')}`;
  return PERMITIDAS.has(ruta) || (usuario.debe_cambiar === true && ruta === CAMBIO_CLAVE);
}
