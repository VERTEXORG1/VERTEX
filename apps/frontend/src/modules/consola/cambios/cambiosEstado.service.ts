import { DEMO_MODE } from '../../../shared/api';
import { ErrorAdmin, llamarAdmin } from '../adminApi';

/* "Cambió de estado" por punto y cortes de energía (F04, punto 2). Horas en UTC (ISO); se muestran en hora de Colombia. */

export type TipoCambio = 'SIN_DATOS' | 'SONDA' | 'REEMPLAZADO';
export type EstadoCambio = 'PENDIENTE' | 'CLASIFICADO' | 'CERRADO';
export type MotivoCambio = 'RETIRADO' | 'SONDA_DANADA' | 'MANTENIMIENTO' | 'APAGADO' | 'OTRO';
export type Quien = 'SISTEMA' | 'USUARIO';

export interface CambioEstado {
  /** v2: entero (antes guid) */
  cambio_num: number;
  cero: string;
  caja: string | null;
  /** v2: número del inversor (antes `toma`) */
  inversor_num: number | null;
  inversor2_num?: number | null;
  desde?: string | null;
  hasta?: string | null;
  ventanas?: number | null;
  resuelto_en?: string | null;
  modo_detectado?: string | null;
  tipo: TipoCambio;
  prioridad: 'ALTA' | 'NORMAL';
  estado: EstadoCambio;
  detectado_en: string;
  ultima_lectura: string | null;
  motivo: MotivoCambio | null;
  nota: string | null;
  detalle: string | null;
  clasificado_por: Quien | null;
  clasificado_usuario: string | null;
  clasificado_en: string | null;
  cerrado_por: Quien | null;
  cerrado_en: string | null;
}

export interface CorteEnergia {
  corte_id: string;
  inicio: string;
  fin: string | null;
  duracion_min: number | null;
  ceros_afectados: number;
  ceros: string | null;
}

/** Interrupción de energía o red (red.EventosRed tipo ENERGIA) */
export interface Interrupcion {
  evento_red_id: number;
  sistema: string | null;
  caja_num: number | null;
  inicio: string;
  fin: string | null;
  cajas_afectadas: number;
  inversores_en_marcha: number;
  alcance: string | null;
  clase: string | null;
  causa_id: number | null;
  origen: string | null;
}

export interface ListaCambios {
  pendientes_total: number;
  /** "Ahora" de la última revisión: la lectura más reciente de la planta */
  referencia: string | null;
  clave_min: number;
  pendientes: CambioEstado[];
  historial: CambioEstado[];
  cortes: CorteEnergia[];
  interrupciones?: Interrupcion[];
}

export const MOTIVOS: { valor: MotivoCambio; texto: string }[] = [
  { valor: 'RETIRADO', texto: 'Retirado' },
  { valor: 'SONDA_DANADA', texto: 'Sonda dañada' },
  { valor: 'MANTENIMIENTO', texto: 'Mantenimiento' },
  { valor: 'APAGADO', texto: 'Apagado' },
  { valor: 'OTRO', texto: 'Otro' },
];

export const textoMotivo = (m: MotivoCambio | null) => MOTIVOS.find((x) => x.valor === m)?.texto ?? '—';

export const TEXTO_TIPO: Record<TipoCambio, string> = {
  SIN_DATOS: 'Dejó de enviar',
  SONDA: 'Sin sonda',
  REEMPLAZADO: 'Reemplazado',
};

const VACIA: ListaCambios = { pendientes_total: 0, referencia: null, clave_min: 30, pendientes: [], historial: [], cortes: [] };

/** Revisa los puntos y trae la lista (la consola nunca se ve en la demo: ahí queda vacía) */
export const leerCambios = (): Promise<ListaCambios> => (DEMO_MODE ? Promise.resolve(VACIA) : llamarAdmin<ListaCambios>('/api/admin/cambios-estado'));

export const clasificarCambio = (id: number, motivo: MotivoCambio, nota: string) =>
  DEMO_MODE
    ? Promise.reject(new ErrorAdmin('Solo lectura en la demo'))
    : llamarAdmin(`/api/admin/cambios-estado/${id}/clasificar`, { method: 'POST', body: { motivo, nota: nota.trim() || null } });
