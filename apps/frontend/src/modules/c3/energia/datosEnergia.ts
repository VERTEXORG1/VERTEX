import type { EnergiaCero, EnergiaLinea, FilaInforme, FilaOportunidad, Medidor, RespuestaEnergiaC3 } from '../../../contracts/energia';
import { formatearDiaMes } from '../../../shared/hora/horaColombia';

/** Colores de línea del boceto (LCOLV, línea 837); el índice 0 no se usa */
export const LCOLV = ['', '#2BE0F0', '#5FE29A', '#B28CFF', '#F6B83C', '#FF6FA8', '#FF8A4C'];
/** Topes de dibujo: líneas fijas, ventiladores por fila (caben en el ancho del boceto) y series del gráfico de precios */
export const MAX_LINEAS = 6;
export const MAX_VENT = 10;
export const MAX_SERIES = 12;
export const MAX_SEGS = 8;
export const MESES_CORTOS = ['Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
const MES_LARGO = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];

export const SUBS_ENERGIA: [string, string][] = [['flujo', 'Flujo de energía'], ['medidores', 'Medidores'], ['precios', 'Precios'], ['oport', 'Costo de oportunidad']];

const lin = (n: number): EnergiaLinea => ({ linea: n, kwh: null, pct: null, activa: false });
export const VACIA: RespuestaEnergiaC3 = {
  desde: '', hasta: '', modo: 'mes', loteId: null, soloLinea: null, verCostos: true, tarifaVigente: null,
  flujo: { totalKwh: null, lineas: [1, 2, 3, 4, 5, 6].map(lin), ceros: [] },
  lotes: [], medidores: [], precios: { tarifas: [], productos: [] }, oportunidad: [], informe: [],
};

/** Las 6 líneas de la respuesta (rellena las que falten) */
export function lineasDe(R: RespuestaEnergiaC3): EnergiaLinea[] {
  return [1, 2, 3, 4, 5, 6].map((n) => R.flujo.lineas.find((l) => l.linea === n) ?? lin(n));
}
export const filaOport = (R: RespuestaEnergiaC3, n: number): FilaOportunidad | null => R.oportunidad.find((f) => f.linea === n) ?? null;
export const filaInforme = (R: RespuestaEnergiaC3, n: number): FilaInforme | null => R.informe.find((f) => f.linea === n) ?? null;

/** CEROS de una línea, con tope por fila */
export const cerosDeLinea = (R: RespuestaEnergiaC3, n: number): EnergiaCero[] => R.flujo.ceros.filter((c) => c.linea === n).slice(0, MAX_VENT);

/** Suma que ignora nulos; null si ninguno trae dato */
export function suma(xs: (number | null | undefined)[]): number | null {
  let t = 0, hay = false;
  for (const x of xs) if (x != null && !Number.isNaN(x)) { t += x; hay = true; }
  return hay ? t : null;
}

/** Fecha corta dd/mm de Colombia; vacío → «—» */
export const diaMes = (iso: string | null | undefined): string => (iso ? formatearDiaMes(iso) : '—');

/** «Diciembre 2026» del mes de Colombia en que empieza el período */
export function nombreMes(desde: string): string {
  const t = Date.parse(desde);
  if (Number.isNaN(t)) return '—';
  const d = new Date(t - 5 * 3600_000);
  return `${MES_LARGO[d.getUTCMonth()]} ${d.getUTCFullYear()}`;
}

/** Mes de «AAAA-MM» a etiqueta corta («2026-11» → «Nov»); si no se reconoce, tal cual */
export function etiquetaMes(mes: string): string {
  const m = /^(\d{4})-(\d{2})/.exec(mes);
  if (!m) return mes;
  return MES_LARGO[Number(m[2]) - 1]?.slice(0, 3) ?? mes;
}

/** Meses (AAAA-MM) presentes en los medidores, ordenados; los últimos 5 */
export function mesesMedidores(ms: Medidor[]): string[] {
  const s = new Set<string>();
  for (const m of ms.slice(0, 64)) for (const l of m.lecturas.slice(0, 24)) s.add(l.mes);
  return Array.from(s).sort().slice(-5);
}

/** Posición 0–6 de una fecha 'AAAA-MM-DD' en el eje Jul…Dic de 2026 del boceto (fuera de rango se recorta) */
export function posMes(f: string | null, porDefecto: number): number {
  const m = f ? /^(\d{4})-(\d{2})-(\d{2})/.exec(f) : null;
  if (!m) return porDefecto;
  const v = (Number(m[1]) - 2026) * 12 + (Number(m[2]) - 7) + (Number(m[3]) - 1) / 30;
  return Math.max(0, Math.min(6, v));
}
