/** Mapeo del contrato de la Bandeja a lo que pinta la vista del boceto; horas en Colombia. Lo que falta es «—». */
import type { CasoBandeja, CausaParo, TipoCaso } from '../../../contracts/bandeja';
import { OFFSET_COLOMBIA_MS, formatearDiaMes, formatearHora } from '../../../shared/hora/horaColombia';

export const TIPOS: Record<TipoCaso, [string, string]> = {
  adv: ['▲', '#F6B83C'], paro: ['■', '#FF5468'], red: ['◆', '#A98BFF'], tension: ['◆', '#A98BFF'],
  huerf: ['?', '#F6B83C'], rev: ['✓', '#2BE0F0'], frec: ['≈', '#2BE0F0'], corte: ['■', '#FF5468'],
};

const dia = (ms: number) => Math.floor((ms - OFFSET_COLOMBIA_MS) / 86400000);

/** «hoy 10:05» / «ayer 16:40» / «09/07 10:05» */
const MES3 = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
/** «3 dic 10:42» (hora de Colombia) */
export function fechaFrase(iso: string | null | undefined): string {
  const ms = iso ? new Date(iso).getTime() : NaN;
  if (!Number.isFinite(ms)) return '—';
  const d = new Date(ms - OFFSET_COLOMBIA_MS);
  return `${d.getUTCDate()} ${MES3[d.getUTCMonth()]} ${formatearHora(iso)}`;
}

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

export interface FiltroBandeja { sub: string; bfil: string | null; linea: number | null; cero?: string | null }

/** Estado visible de un caso: por revisar / en revisión / cerrado / descartado */
export type EstadoCaso = 'pend' | 'rev' | 'cerr' | 'desc';
export function estadoCaso(c: CasoBandeja): EstadoCaso {
  if (c.resuelto) return c.cierre?.descartado ? 'desc' : 'cerr';
  return c.enRevision ? 'rev' : 'pend';
}
export const ETIQUETA_ESTADO: Record<EstadoCaso, [string, string]> = {
  pend: ['por revisar', 'w'], rev: ['en revisión', 'c'], cerr: ['cerrado', 'o'], desc: ['descartado', 'o'],
};

/** Casos de la línea y el CERO elegidos, sin filtro de tipo ni de subpestaña */
export const casosDelAmbito = (casos: CasoBandeja[], f: Pick<FiltroBandeja, 'linea' | 'cero'>): CasoBandeja[] =>
  casos.filter((c) => (!f.linea || c.linea === f.linea) && (!f.cero || c.cero === f.cero));

/** Anomalías (pendientes y luego cerrados, cada parte en su orden) o Historial (solo cerrados), con filtro de tipo, línea y CERO */
export function filtrarCasos(casos: CasoBandeja[], f: FiltroBandeja): CasoBandeja[] {
  const base = casosDelAmbito(casos, f).filter((c) => !f.bfil || c.grupo === f.bfil);
  if (f.sub === 'hist') return base.filter((c) => c.resuelto);
  // 20/12 (usuario): las cerradas salen de la lista; quedan en «De la señal al costo · historial»
  return base.filter((c) => !c.resuelto);
}

/** Números de los botones «Todos · N», «Advertencias · N», «Paros · N»: lo que la lista muestra al pulsarlos */
export function contarCasos(casos: CasoBandeja[], f: Pick<FiltroBandeja, 'sub' | 'linea' | 'cero'>) {
  const n = (bfil: string | null) => filtrarCasos(casos, { ...f, bfil }).length;
  return { todos: n(null), adv: n('adv'), paro: n('paro') };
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
