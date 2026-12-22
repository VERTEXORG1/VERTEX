import type { FilaFlujo, RespuestaProduccion } from '../../../contracts/produccion';
import { diaCol, diaColIso } from '../comun/tiempo';

export const LCOLV = ['', '#2BE0F0', '#FFEB3B', '#B28CFF', '#F6B83C', '#FF6FA8', '#FF8A4C'];
export const SUBS_PROD: [string, string][] = [['editar', 'Programa'], ['flujo', 'Flujo'], ['cal', 'Calendario']];
export const PENDIENTE = 'Pendiente: sin ruta en el backend';
export const MAX_FILAS = 500;
const MESES_NOMBRE = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

export const EJEMPLO_PROG = 'Línea\tProducto\tFormato\tDesde\tHasta\tm² meta\tPiezas/min\n1\tKalahari Beige\t60×60\t2026-12-01\t2026-12-20\t25350\t42\n2\tTravertino Avorio\t45×90\t2026-12-01\t2026-12-31\t34440\t30\n4\tRústico Gris\t50×50\t2026-12-01\t2026-12-15\t22800\t56\n3\tPizarra Negra\t30×60\t2026-12-16\t2026-12-31\t18000\t60\n6\tMadera Roble\t20×120\t2026-12-03\t2026-12-31\t21900\t48';

export const esc = (s: unknown): string => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c] as string);
export const fx = (n: number | null | undefined, d = 0): string => (n == null || Number.isNaN(Number(n)) ? '—' : Number(n).toLocaleString('es-CO', { minimumFractionDigits: d, maximumFractionDigits: d }));

/** «julio 2026» a partir de 'AAAA-MM'; el texto original si no se entiende */
export function mesNombre(mes: string): string {
  const m = /^(\d{4})-(\d{2})$/.exec(mes);
  return m && Number(m[2]) >= 1 && Number(m[2]) <= 12 ? `${MESES_NOMBRE[Number(m[2]) - 1]} ${m[1]}` : mes || '—';
}

/** AAAA-MM-DD en Colombia (UTC−5) de un instante ISO; '' si no es válido */
export function isoDia(v: string | null): string {
  return diaColIso(v);
}

/** Día del mes (1…diasMes) de un instante, recortado al mes 'AAAA-MM'; null si no es válido */
export function diaEnMes(v: string, mes: string, diasMes: number): number | null {
  const d = isoDia(v);
  if (!d) return null;
  const m = d.slice(0, 7);
  return m < mes ? 1 : m > mes ? diasMes : Math.min(diasMes, Math.max(1, Number(d.slice(8, 10))));
}

/** Día de hoy en Colombia si cae en el mes 'AAAA-MM'; si no, null */
export function hoyEnMes(mes: string, ahora = Date.now()): number | null {
  const d = diaCol(ahora);
  return d.slice(0, 7) === mes ? Number(d.slice(8, 10)) : null;
}

/** Las 6 filas del flujo, ordenadas por línea (las que falten se completan apagadas) */
export function seisFilas(R: RespuestaProduccion): FilaFlujo[] {
  return [1, 2, 3, 4, 5, 6].map((n) => R.flujo.filas.find((f) => f.linea === n) ?? {
    linea: n, estadoCalendario: 'APAGADA_PROGRAMA', activa: false, ppm: null, formato: null, lote: null, m2: null, m2Total: null, kwh: null, kwhPorM2: null,
  });
}

/** Mayor m² total de las filas (≥ 1): la barra de m² de 250 px se escala a él */
export function maxM2(filas: FilaFlujo[]): number {
  return Math.max(1, ...filas.map((f) => f.m2Total ?? 0));
}

/** Línea a resaltar: la elegida; si no, la del lote que contiene el CERO elegido; si no, null */
export function lineaResaltada(R: RespuestaProduccion, linea: number | null, cero: string | null): number | null {
  if (linea) return linea;
  if (!cero) return null;
  return R.flujo.filas.slice(0, 6).find((f) => f.lote?.ceros?.some((c) => c.cero === cero))?.linea ?? null;
}

/**
 * Respuesta provisional al elegir un lote: copia de la base donde la fila de la línea del lote toma de su `lotesMes[]`
 * lo ya conocido (igual que el servidor, vista.service.ts); ppm y CEROS del lote no se conocen: null / vacío.
 * null si el lote no está en la base.
 */
export function respuestaProvisional(base: RespuestaProduccion, loteId: number): RespuestaProduccion | null {
  const f0 = base.flujo.filas.find((f) => f.lotesMes?.some((l) => l.loteId === loteId));
  const l = f0?.lotesMes?.find((x) => x.loteId === loteId);
  if (!f0 || !l) return null;
  const estado = base.lotes.find((x) => x.loteId === loteId)?.estado ?? (f0.lote?.loteId === loteId ? f0.lote.estado : '');
  const fila: FilaFlujo = {
    ...f0, ppm: null, formato: l.formato || null, m2: l.m2, m2Total: l.m2Total, kwh: l.kwh, kwhPorM2: l.kwhPorM2, loteElegidoId: loteId,
    lote: { loteId, codigo: l.codigo, producto: l.producto, formato: l.formato, estado, avancePct: l.avance, avancePrevioPct: l.avancePrevio, ceros: [] },
  };
  return { ...base, flujo: { ...base.flujo, filas: base.flujo.filas.map((f) => (f === f0 ? fila : f)) } };
}

/** Entero sin signo con separador de miles */
export const nm = (n: number) => String(Math.abs(Math.round(n))).replace(/\B(?=(\d{3})+(?!\d))/g, '.');

/** Cuentas de m² de una fila: proy. = req. × (1 + umbral); reales = 1.ª + 2.ª + rotura (sin dato = 0; null sin ninguno); Dif. = 1.ª frente a req. */
export function calcM2(base: number | null, umbralPct: number, p1: number | null, p2: number | null, rotura: number | null) {
  const proy = base == null ? null : Math.round(base * (1 + umbralPct / 100));
  const reales = p1 == null && p2 == null && rotura == null ? null : (p1 ?? 0) + (p2 ?? 0) + (rotura ?? 0);
  const brecha = reales == null || base == null ? null : (p1 ?? 0) - base;
  const pct = brecha == null || !base ? null : (brecha / base) * 100;
  return { proy, reales, brecha, pct };
}

export const textoPct = (pct: number) => `${pct > 0 ? '+' : pct < 0 ? '−' : ''}${Math.abs(pct).toFixed(1).replace('.', ',')} %`;
