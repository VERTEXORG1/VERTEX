import { ZONA_COLOMBIA } from '../fechaColombia';
import type { EstadoCodigo, EstadoLote, Lote } from './produccion.service';

/* Textos y cifras del Programa de producción (boceto E6c). */

const corta = new Intl.DateTimeFormat('es-CO', {
  timeZone: ZONA_COLOMBIA,
  day: '2-digit',
  month: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
  hourCycle: 'h23',
});

/** "dd/mm hh:mm" en hora de Colombia; "—" sin fecha */
export function fmt(iso: string | null | undefined): string {
  if (!iso) return '—';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '—';
  const p = Object.fromEntries(corta.formatToParts(d).map((x) => [x.type, x.value]));
  return `${p.day}/${p.month} ${p.hour}:${p.minute}`;
}

/** Cifra con separadores de Colombia; "—" si no hay dato */
export function n0(v: number | null | undefined, decimales = 0): string {
  if (v == null || Number.isNaN(v)) return '—';
  return Number(v).toLocaleString('es-CO', { minimumFractionDigits: decimales, maximumFractionDigits: decimales });
}

/** Duración en palabras: "2 d 4 h", "3 h 10 min" */
export function dur(minutos: number): string {
  const m = Math.round(Math.abs(minutos));
  const d = Math.floor(m / 1440);
  const h = Math.floor((m % 1440) / 60);
  const mi = m % 60;
  return [d ? `${d} d` : '', h ? `${h} h` : '', !d && mi ? `${mi} min` : ''].filter(Boolean).join(' ') || '0 min';
}

/** Los 6 estados que ve el usuario (dec. 118) */
export const TEXTO_ESTADO: Record<EstadoCodigo, string> = {
  PROGRAMADO: 'PROGRAMADO',
  EN_PROCESO: 'EN PROCESO',
  SUSPENDIDO: 'SUSPENDIDO',
  EN_TRANSICION: 'EN TRANSICIÓN',
  CERRADO: 'CERRADO',
  CANCELADO: 'CANCELADO',
};

export const ESTADOS: EstadoCodigo[] = ['PROGRAMADO', 'EN_PROCESO', 'SUSPENDIDO', 'EN_TRANSICION', 'CERRADO', 'CANCELADO'];

/** Código viejo que entiende el filtro ?estado= del backend; En transición no tiene (se filtra aquí) */
export const FILTRO_ESTADO: Record<EstadoCodigo, EstadoLote | ''> = {
  PROGRAMADO: 'PROGRAMADO',
  EN_PROCESO: 'EN_PROCESO',
  SUSPENDIDO: 'DETENIDO',
  EN_TRANSICION: '',
  CERRADO: 'TERMINADO',
  CANCELADO: 'CANCELADO',
};

const DE_VIEJO: Record<EstadoLote, EstadoCodigo> = { PROGRAMADO: 'PROGRAMADO', EN_PROCESO: 'EN_PROCESO', DETENIDO: 'SUSPENDIDO', TERMINADO: 'CERRADO', CANCELADO: 'CANCELADO' };

/** Estado a mostrar de un lote: estado_codigo del backend o, si falta, el viejo traducido */
export function codigoEstado(l: Pick<Lote, 'estado' | 'estado_codigo'>): EstadoCodigo {
  return l.estado_codigo ?? DE_VIEJO[l.estado];
}

export const NOMBRE_ACCION: Record<string, string> = {
  INICIAR: 'Iniciar',
  DETENER: 'Detener',
  REANUDAR: 'Reanudar',
  FINALIZAR: 'Finalizar',
  CANCELAR: 'Cancelar',
  PROD_CANCELAR: 'Cancelar',
  PROD_FINALIZAR: 'Finalizar',
};
