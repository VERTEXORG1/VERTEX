import type { CicloCero, GrupoMapa, OrdenMant, RespuestaKpi, KpiFila } from '../../../contracts/mantenimiento';
import type { ClaveBanco } from '../../../contracts/arbol';

/** Orden de las filas del mapa de desgaste del boceto */
export const GRUPOS: GrupoMapa[] = ['L1', 'L2', 'L3', 'L4', 'L5', 'L6', 'B1', 'B2', 'DISP'];
export const COLOR_GRUPO: Record<GrupoMapa, string> = {
  L1: '#2BE0F0', L2: '#5FE29A', L3: '#B28CFF', L4: '#F6B83C', L5: '#FF6FA8', L6: '#FF8A4C', B1: '#A98BFF', B2: '#A98BFF', DISP: '#5FE29A',
};
/** Botones de mes del boceto (Jul…Dic de 2026) */
export const MESES = ['Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
export const claveMes = (i: number): string => `2026-${String(i + 7).padStart(2, '0')}`;
export const BANCO_DE_GRUPO: Partial<Record<GrupoMapa, ClaveBanco>> = { B1: 'BANCO_1', B2: 'BANCO_2', DISP: 'DISPONIBLES' };
export const MAX_POR_GRUPO = 24;

export const frac = (a: number | null, b: number | null): number | null => (a == null || b == null || !(b > 0) ? null : a / b);

/** CERO por defecto: el de la selección global si existe; si no, el de mayor diasCiclo con línea */
export function ceroPorDefecto(ceros: CicloCero[], global: string | null): string | null {
  if (global && ceros.some((c) => c.cero === global)) return global;
  const conLinea = ceros.filter((c) => c.linea != null).sort((a, b) => (b.diasCiclo ?? -1) - (a.diasCiclo ?? -1));
  return (conLinea[0] ?? ceros[0])?.cero ?? null;
}

/** Rango real de horasCiclo de los CEROS con línea; null si no hay ninguno con dato */
export function rangoHoras(ceros: CicloCero[]): [number, number] | null {
  const hs = ceros.filter((c) => c.linea != null && c.horasCiclo != null).map((c) => c.horasCiclo as number);
  return hs.length ? [Math.min(...hs), Math.max(...hs)] : null;
}

/** Última orden del CERO (por inicio; sin inicio, la última de la lista) */
export function ultimaOrden(ordenes: OrdenMant[], cero: string | null): OrdenMant | null {
  const o = ordenes.filter((x) => x.cero === cero);
  if (!o.length) return null;
  return [...o].sort((a, b) => (Date.parse(b.inicio ?? '') || 0) - (Date.parse(a.inicio ?? '') || 0))[0];
}

/** Elegido + los 4 de menor MTBF (sin MTBF al final) */
export function filasPorCero(kpi: RespuestaKpi, cero: string | null): { elegido: KpiFila | null; peores: KpiFila[] } {
  const elegido = kpi.porCero.find((f) => f.etiqueta === cero) ?? null;
  const resto = kpi.porCero.filter((f) => f !== elegido).sort((a, b) => (a.mtbf == null ? 1 : 0) - (b.mtbf == null ? 1 : 0) || (a.mtbf ?? 0) - (b.mtbf ?? 0));
  return { elegido, peores: resto.slice(0, 4) };
}

/** «26 h», «3 h 20 min», «45 min»; «—» sin dato */
export function duracionMin(min: number | null): string {
  if (min == null || !Number.isFinite(min)) return '—';
  const h = Math.floor(min / 60), m = Math.round(min % 60);
  return h && m ? `${h} h ${m} min` : h ? `${h} h` : `${m} min`;
}
