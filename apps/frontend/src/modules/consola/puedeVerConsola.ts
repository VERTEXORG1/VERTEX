import { leerSesion } from '../auth/auth.service';
import { DEMO_MODE } from '../../shared/api';

/** Role that sees the console (the JWT carries it in `rol`) */
export const ROL_CONSOLA = 'ADMINISTRADOR';

/**
 * True if this tab's session may see the console: only the Administrador, never in the demo.
 */
export function puedeVerConsola(): boolean {
  if (DEMO_MODE) return false;
  return !!leerSesion()?.rol.includes(ROL_CONSOLA);
}
