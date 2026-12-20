import { OFFSET_COLOMBIA_MS } from '../../../shared/hora/horaColombia';

/** Día 'AAAA-MM-DD' de Colombia (UTC−5) de un instante en ms. Lanza RangeError si ms no es válido */
export const diaCol = (ms: number): string => new Date(ms - OFFSET_COLOMBIA_MS).toISOString().slice(0, 10);

/** Mes 'AAAA-MM' de Colombia de un instante en ms */
export const mesCol = (ms: number): string => diaCol(ms).slice(0, 7);

/** Día de Colombia de un instante ISO; '' si no hay valor o no es válido */
export function diaColIso(v: string | null | undefined): string {
  const t = v ? Date.parse(v) : NaN;
  return Number.isNaN(t) ? '' : diaCol(t);
}
