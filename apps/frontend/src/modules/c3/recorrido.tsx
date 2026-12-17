import type { PeriodoUtc } from '../../contracts/momento';
import { diaCol, mesDePeriodo } from './energia/datosEnergia';

/** Mes (AAAA-MM) que representa el período de la pestaña, y su texto «dd/mm a dd/mm» si no es un mes completo */
export function mesDeTab(periodo: PeriodoUtc | null): { ym: string | null; texto: string } {
  return periodo ? mesDePeriodo(periodo, diaCol(Date.now())) : { ym: null, texto: '' };
}
