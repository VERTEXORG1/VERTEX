import { DEMO_MODE } from '../../../shared/api';
import { llamarAdmin } from '../adminApi';

/* "Registro de cambios" (F04): GET /api/admin/auditoria. Las fechas llegan en UTC (ISO); se muestran en hora de Colombia. */

export type AreaRegistro = 'SEG' | 'PLA' | 'AJU' | 'PRO' | 'MAN';
export type ResultadoRegistro = 'EXITO' | 'FALLO' | 'DENEGADO';

export interface FilaRegistro {
  id: string;
  fuente: 'AUDITORIA' | 'CAMBIO_ESTADO';
  fecha: string;
  accion: string;
  categoria: string | null;
  area: AreaRegistro | null;
  origen: 'MANUAL' | 'AUTOMATICO' | null;
  resultado: ResultadoRegistro;
  usuario: string | null;
  entidad: string | null;
  entidad_id: string | null;
  cero: string | null;
  caja: string | null;
  sonda: string | null;
  valor_anterior: string | null;
  valor_nuevo: string | null;
  detalle: string | null;
  motivo: string | null;
}

export interface ContadoresRegistro {
  cambios: number;
  manuales: number;
  automaticos: number;
  fallos: number;
}

export interface PorAreaRegistro {
  todo: number;
  SEG: number;
  PLA: number;
  AJU: number;
  PRO: number;
  MAN: number;
}

export interface RespuestaRegistro {
  filas: FilaRegistro[];
  contadores: ContadoresRegistro;
  porArea: PorAreaRegistro;
  desplazar: number;
  tam: number;
}

export interface ParametrosRegistro {
  /** AAAA-MM-DD en hora de Colombia */
  desde?: string;
  hasta?: string;
  area?: AreaRegistro | '';
  desplazar?: number;
  tam?: number;
}

export const TAM_PAGINA = 50;

const VACIA: RespuestaRegistro = {
  filas: [],
  contadores: { cambios: 0, manuales: 0, automaticos: 0, fallos: 0 },
  porArea: { todo: 0, SEG: 0, PLA: 0, AJU: 0, PRO: 0, MAN: 0 },
  desplazar: 0,
  tam: TAM_PAGINA,
};

/** Una página del registro (la consola nunca se ve en la demo: ahí queda vacía) */
export function leerRegistro(p: ParametrosRegistro = {}): Promise<RespuestaRegistro> {
  if (DEMO_MODE) return Promise.resolve(VACIA);
  const q = new URLSearchParams();
  if (p.desde) q.set('desde', p.desde);
  if (p.hasta) q.set('hasta', p.hasta);
  if (p.area) q.set('area', p.area);
  q.set('desplazar', String(p.desplazar ?? 0));
  q.set('tam', String(p.tam ?? TAM_PAGINA));
  return llamarAdmin<RespuestaRegistro>(`/api/admin/auditoria?${q.toString()}`);
}
