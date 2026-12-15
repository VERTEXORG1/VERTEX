import type { Momento } from '../../../contracts/momento';
import type { FichaEquipo, FichaMotor } from '../../../contracts/fichaEquipo';

/*
 * Adaptador de datos de la pestaña Equipos: lo que el boceto sacaba de arreglos de ejemplo (horas del CERO, total del
 * período) sale del momento del período (GET /api/periodo/momento). Lo demás (CEROS, cajas, tomas, inversor, sonda)
 * ya lo arma construirDatos (planta/datosPlanta.ts). Sin dato = NaN y el dibujo muestra «—».
 */
export interface ExtraEquipo {
  /** Horas en marcha del CERO en el período (Momento.ceros[].horasEnMarcha) */
  horas: number;
  /** Horas totales del período (hasta − desde) */
  totalHoras: number;
  /** GET /api/equipos/:cero/ficha del CERO elegido; null: sin dato (todo «—») */
  ficha: FichaEquipo | null;
}

export function extraEquipo(cero: string | null, momento: Momento | null, ficha: FichaEquipo | null = null): ExtraEquipo {
  const c = cero ? momento?.ceros.find((x) => x.codigo === cero) : null;
  const h = c?.horasEnMarcha;
  let total = NaN;
  if (momento) {
    const ms = new Date(momento.periodo.hasta).getTime() - new Date(momento.periodo.desde).getTime();
    if (Number.isFinite(ms) && ms > 0) total = ms / 3_600_000;
  }
  return { horas: typeof h === 'number' ? h : NaN, totalHoras: total, ficha };
}

/** Fecha corta (dd/mm/aaaa) de un instante ISO; sin dato «—» */
export function fechaCorta(iso: string | null | undefined): string {
  if (!iso) return '—';
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? '—' : d.toLocaleDateString('es-CO', { day: '2-digit', month: '2-digit', year: 'numeric', timeZone: 'America/Bogota' });
}

/** «dd/mm hh:mm» (Colombia) */
export function fechaHoraCorta(iso: string | null | undefined): string {
  const t = iso ? Date.parse(iso) : NaN;
  if (Number.isNaN(t)) return '—';
  const c = new Date(t - 5 * 3_600_000).toISOString();
  return `${c.slice(8, 10)}/${c.slice(5, 7)} ${c.slice(11, 16)}`;
}

/** Motor de la ficha por pieza: «imp» = motor grande (IMPELLER/BOMBA), «aspa» = motor del agitador (ASPA/AGITADOR) */
export function motorDe(ficha: FichaEquipo | null, rol: 'imp' | 'aspa'): FichaMotor | null {
  const ms = ficha?.motores ?? [];
  if (rol === 'aspa') return ms.find((m) => /ASPA|AGITA/i.test(m.funcion)) ?? null;
  return ms.find((m) => !/ASPA|AGITA/i.test(m.funcion)) ?? null;
}

/** «Marca modelo» del motor o «—» */
export function modeloMotor(m: FichaMotor | null): string {
  const t = [m?.marca, m?.modelo].filter((x) => x && String(x).trim()).join(' ');
  return t || '—';
}

/** Días enteros desde un instante hasta ahora; NaN sin dato */
export function diasDesde(iso: string | null | undefined): number {
  if (!iso) return NaN;
  const t = new Date(iso).getTime();
  return Number.isFinite(t) ? Math.max(0, Math.floor((Date.now() - t) / 86_400_000)) : NaN;
}

/** Valor numérico o NaN (el dibujo muestra «—» con NaN) */
export const num = (v: number | null | undefined): number => (typeof v === 'number' && Number.isFinite(v) ? v : NaN);
