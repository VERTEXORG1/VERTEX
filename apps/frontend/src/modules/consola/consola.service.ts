import { DEMO_MODE } from '../../shared/api';
import { apiFetch } from '../auth/auth.service';
import { sondasDemo } from './plantaDemo';

export interface Sonda {
  rom: string;
  alias: string | null;
  estado: 'activa' | 'baja';
  cero: string | null;
  /** UTC ISO date of the assignment */
  desde: string | null;
}

export const listarSondas = (): Promise<Sonda[]> =>
  DEMO_MODE
    ? Promise.resolve(sondasDemo())
    : apiFetch<{ sondas: Sonda[] }>('/api/admin/sondas').then((r) => r.sondas);
