import type { ReactNode } from 'react';
import { puedeVerConsola } from './puedeVerConsola';

/** Guard: only the Administrador sees the children; the backend checks the role again */
export function RequiereAdmin({ children }: { children: ReactNode }) {
  if (!puedeVerConsola()) return null;
  return <>{children}</>;
}
