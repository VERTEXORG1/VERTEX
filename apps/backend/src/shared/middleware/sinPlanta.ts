import type { Request } from 'express';
import type { TokenPayload } from '../../domains/identity/types/auth.types';
import type { PermisosUsuario } from '../permisos';

/*
 * Usuario sin las áreas LINEAS ni MANTENIMIENTO (p. ej. CONSULTA_GLP): lista blanca. Todo lo que no esté aquí se niega,
 * también las rutas que se agreguen después. Las de gas (estación y sus datos) exigen además el área
 * INSUMOS_GAS con su nivel: VER para consultar, EDITAR para anotar, corregir o anular (gas.routes.ts).
 */
const PERMITIDAS = new Set([
  'POST /api/gas/pase',
  'GET /api/gas/version',
  'GET /api/gas/lecturas',
  'POST /api/gas/lecturas',
  'POST /api/gas/lecturas/corregir',
  'POST /api/gas/lecturas/anular',
  'GET /api/gas/situacion',
  'GET /api/gas/historial',
  'GET /api/gas/estados',
  'POST /api/gas/estados',
  'POST /api/gas/estados/corregir',
  'POST /api/gas/estados/anular',
  'POST /api/gas/descargues',
  'POST /api/gas/descargues/corregir',
  'POST /api/gas/descargues/anular',
  'GET /api/identity/permisos',
]);
/** Solo con clave temporal pendiente: es la forma de dejarla */
const CAMBIO_CLAVE = 'POST /api/identity/password/cambiar';

export const sinAreaDePlanta = (p: PermisosUsuario) => !p.esAdmin && p.areas.LINEAS === 'NO' && p.areas.MANTENIMIENTO === 'NO';

/** Método y ruta completa exactos (distingue mayúsculas; solo se ignora una barra final): ante la duda, se niega */
export function rutaPermitidaSinPlanta(req: Request, usuario: TokenPayload): boolean {
  const ruta = `${req.method} ${(req.baseUrl + req.path).replace(/\/$/, '')}`;
  return PERMITIDAS.has(ruta) || (usuario.debe_cambiar === true && ruta === CAMBIO_CLAVE);
}
