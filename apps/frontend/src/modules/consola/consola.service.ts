import { DEMO_MODE } from '../../shared/api';
import { apiFetch } from '../auth/auth.service';

/** Capture option: A = one device per CERO (today), B = one node per inverter box */
export type Opcion = 'A' | 'B';

export interface OpcionActiva {
  opcion: Opcion;
  /** UTC ISO date since the option is active */
  desde: string;
}

export interface Sonda {
  rom: string;
  alias: string | null;
  estado: 'activa' | 'baja';
  cero: string | null;
  /** UTC ISO date of the assignment */
  desde: string | null;
}

/** Demo site: no backend, simulated data and no writes */
const DEMO_OPCION: OpcionActiva = { opcion: 'A', desde: '2026-11-01T00:00:00Z' };
const DEMO_SONDAS: Sonda[] = [
  { rom: '28FF641E8C160471', alias: 'Motor 1 · bobinado', estado: 'activa', cero: 'CERO-010', desde: '2026-10-05T14:00:00Z' },
  { rom: '28AA3B5D5314013C', alias: 'Motor 2 · carcasa', estado: 'activa', cero: 'CERO-011', desde: '2026-10-12T09:30:00Z' },
  { rom: '2896C3A00C0000F1', alias: null, estado: 'baja', cero: null, desde: null },
];

export const leerOpcion = (): Promise<OpcionActiva> =>
  DEMO_MODE ? Promise.resolve(DEMO_OPCION) : apiFetch<OpcionActiva>('/api/admin/opcion');

/** Changes the option (the reason goes to the audit log); the backend answers 400 without it */
export const cambiarOpcion = (opcion: Opcion, motivo: string): Promise<OpcionActiva> =>
  DEMO_MODE
    ? Promise.reject(new Error('En la demo no se guardan cambios'))
    : apiFetch<OpcionActiva>('/api/admin/opcion', { method: 'PUT', body: { opcion, motivo } });

export const listarSondas = (): Promise<Sonda[]> =>
  DEMO_MODE
    ? Promise.resolve(DEMO_SONDAS)
    : apiFetch<{ sondas: Sonda[] }>('/api/admin/sondas').then((r) => r.sondas);
