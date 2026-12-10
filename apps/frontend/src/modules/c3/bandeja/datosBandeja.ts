/** Mapeo del contrato de la Bandeja a lo que pinta la vista del boceto; horas en Colombia. Lo que falta es «—». */
import type { CasoBandeja, CausaParo, TipoCaso } from '../../../contracts/bandeja';
import { OFFSET_COLOMBIA_MS, formatearDiaMes, formatearHora } from '../../../shared/hora/horaColombia';

export const TIPOS: Record<TipoCaso, [string, string]> = {
  adv: ['▲', '#F6B83C'], paro: ['■', '#FF5468'], red: ['◆', '#A98BFF'], tension: ['◆', '#A98BFF'],
  huerf: ['?', '#F6B83C'], rev: ['✓', '#2BE0F0'], frec: ['≈', '#2BE0F0'], corte: ['■', '#FF5468'],
};

const dia = (ms: number) => Math.floor((ms - OFFSET_COLOMBIA_MS) / 86400000);

/** «hoy 10:05» / «ayer 16:40» / «09/07 10:05» */
export function etiquetaHora(iso: string | null | undefined, ahora = Date.now()): string {
  const ms = iso ? new Date(iso).getTime() : NaN;
  if (!Number.isFinite(ms)) return '—';
  const d = dia(ahora) - dia(ms);
  if (d === 0) return `hoy ${formatearHora(iso)}`;
  if (d === 1) return `ayer ${formatearHora(iso)}`;
  return `${formatearDiaMes(iso)} ${formatearHora(iso)}`;
}

/** «hace 6 min» / «hace 2 h» / «hoy 14:02» / «ayer» / «09/07» */
export function etiquetaCorta(iso: string | null | undefined, ahora = Date.now()): string {
  const ms = iso ? new Date(iso).getTime() : NaN;
  if (!Number.isFinite(ms)) return '—';
  const min = Math.floor((ahora - ms) / 60000);
  const d = dia(ahora) - dia(ms);
  if (min >= 0 && min < 60) return `hace ${Math.max(1, min)} min`;
  if (d === 0 && min >= 0 && min < 360) return `hace ${Math.floor(min / 60)} h`;
  if (d === 0) return `hoy ${formatearHora(iso)}`;
  if (d === 1) return 'ayer';
  return formatearDiaMes(iso);
}

export const REFUERZOS: Record<string, string[]> = {
  arranque: ['desconexión o sonda retirada tras el pico', 'apagado a los 30–40 min', 'acostado (necesita baliza)'],
  temp: ['temperatura sube 3 ventanas seguidas', 'corriente sobre la típica', 'aspas a menos de 46 rpm'],
  corriente: ['pico al arrancar ≥ 1,6 ×', 'temperatura en aumento', 'apagado a los 30–40 min'],
};

export interface FiltroBandeja { sub: string; bfil: string | null; linea: number | null }

/** Pendientes / Historial por `resuelto`, filtro de tipo (adv|paro) y de línea */
export function filtrarCasos(casos: CasoBandeja[], f: FiltroBandeja): CasoBandeja[] {
  return casos
    .filter((c) => (f.sub === 'hist') === !!c.resuelto)
    .filter((c) => !f.bfil || c.grupo === f.bfil)
    .filter((c) => !f.linea || c.linea === f.linea);
}

export const nombreCausa = (causas: CausaParo[], id: number | null | undefined): string | null => (id == null ? null : causas.find((c) => c.id === id)?.nombre ?? null);

/** Banderas del dibujo del caso (fail/warn/aviso/estF) según el tipo, como las del boceto */
export function marcasEscena(c: CasoBandeja) {
  const [ico] = TIPOS[c.tipo];
  const o: { fail?: Record<string, number>; warn?: Record<string, number>; estF?: Record<string, string>; aviso: string } = { aviso: `${ico} ${c.cabecera}` };
  if (c.tipo === 'red') o.fail = { esp: 1, ap: 1 };
  else if (c.tipo === 'huerf') o.fail = { son: 1 };
  else if (c.tipo === 'corte' || c.tipo === 'tension') {
    o.fail = { pow: 1 };
    if (c.cero) o.estF = { [c.cero]: c.tipo === 'corte' ? 'stop' : 'warn' };
  } else if (c.tipo === 'adv') o.warn = c.grafica === 'temp' ? { son: 1 } : { mot: 1, inv: 1 };
  else if (c.tipo === 'rev') o.warn = { bom: 1 };
  return o;
}
