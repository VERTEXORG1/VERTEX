import jwt from 'jsonwebtoken';
import { afterEach, vi } from 'vitest';
import { estado, permisosDeFalso, reiniciar } from './permisosFalso';

// La base no existe en las pruebas: los permisos salen de la tabla de roles del contrato (permisosFalso.ts)
vi.mock('../shared/permisos', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../shared/permisos')>()),
  permisosDe: permisosDeFalso,
  vaciarCachePermisos: vi.fn(),
}));

// Cada token verificado registra los roles de su usuario, como si la base los tuviera (ver estado.rolesBase)
const verificar = jwt.verify.bind(jwt) as (...a: unknown[]) => unknown;
vi.spyOn(jwt, 'verify').mockImplementation(((...a: unknown[]) => {
  const p = verificar(...a) as { userId?: unknown; rol?: unknown } | null;
  if (typeof p?.userId === 'string' && Array.isArray(p.rol)) estado.roles.set(p.userId.toLowerCase(), p.rol as string[]);
  return p;
}) as typeof jwt.verify);

afterEach(() => reiniciar());
