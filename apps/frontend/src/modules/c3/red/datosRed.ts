import type { NodoRed, PuntoAcceso, RespuestaRedC3 } from '../../../contracts/red';
import { RSSI_DEBIL } from '../../../contracts/red';
export { LCOLV } from '../energia/datosEnergia';

/** Topes de dibujo: líneas, nodos por línea (caben con el ancho ampliado), receptores, interrupciones y puntos de acceso */
export const MAX_LINEAS = 6;
export const MAX_NODOS_LINEA = 10;
export const MAX_RECEPTORES = 4;
export const MAX_INTERRUP = 200;
export const MAX_APS = 4;

export const VACIA: RespuestaRedC3 = {
  desde: '', hasta: '',
  resumen: { nodos: 0, conSenal: 0, debiles: 0, sinSenal: 0, ventanasHoyPct: null },
  aps: [], nodos: [], receptores: [], interrupciones: [], dias7: [],
};

/** Nodos de una línea (con caja), por posición, con tope */
export const nodosDeLinea = (R: RespuestaRedC3, n: number): NodoRed[] =>
  R.nodos.filter((k) => k.linea === n).sort((a, b) => (a.cajaPosicion ?? 99) - (b.cajaPosicion ?? 99) || a.nodoNum - b.nodoNum).slice(0, MAX_NODOS_LINEA);

/** Líneas (1–6) que tienen nodos */
export const lineasConNodos = (R: RespuestaRedC3): number[] =>
  [1, 2, 3, 4, 5, 6].filter((n) => R.nodos.some((k) => k.linea === n));

/** Orden de las líneas en el dibujo: lado del AP-1 (1, 2, 6) y lado del AP-2 (3, 4, 5), como el boceto */
export const LADO_AP1 = [1, 2, 6];
export const LADO_AP2 = [3, 4, 5];
const ORDEN_BOCETO = [...LADO_AP1, ...LADO_AP2];

/**
 * Líneas de cada AP: las de la base; una línea con nodos que ningún AP trae (p. ej. L1 y L4) va al lado que le toca en el boceto
 * (1,2,6 al primero; 3,4,5 al segundo; un solo AP: todas). Nunca se pierde una línea con nodos. Orden del boceto: 1,2,6 y 3,4,5.
 */
export function lineasPorAp(R: RespuestaRedC3): { ap: PuntoAcceso; lineas: number[] }[] {
  const aps = R.aps.slice(0, MAX_APS);
  const con = lineasConNodos(R);
  if (!aps.length) return [];
  const lado = (n: number): number => (aps.length === 1 ? 0 : Math.min(aps.length - 1, LADO_AP2.includes(n) ? 1 : 0));
  const grupos: number[][] = aps.map(() => []);
  con.forEach((n) => {
    const i = aps.findIndex((a) => a.lineas.includes(n));
    grupos[i >= 0 ? i : lado(n)].push(n);
  });
  const pos = (n: number) => ORDEN_BOCETO.indexOf(n);
  return aps.map((ap, i) => ({ ap, lineas: grupos[i].sort((a, b) => pos(a) - pos(b)) }));
}

/** Línea apagada según la respuesta (campo opcional) */
export const lineaApagada = (R: RespuestaRedC3, n: number | null | undefined): boolean => n != null && (R.lineasApagadas ?? []).includes(n);

/** Nodos que cuentan para el panel «Atención»: sin los de líneas apagadas */
export const nodosEncendidos = (R: RespuestaRedC3): NodoRed[] => R.nodos.filter((k) => !lineaApagada(R, k.linea));

/** Tabla RSSI: por rssiProm ascendente (sin dato al final) */
export const ordenRssi = (ns: NodoRed[]): NodoRed[] =>
  ns.slice().sort((a, b) => (a.rssiProm ?? Infinity) - (b.rssiProm ?? Infinity) || a.nodoNum - b.nodoNum);

/** Reinicios (del período) desde los que un nodo pide atención */
export const REINICIOS_ATENCION = 4;

export type MotivoAtencion = 'sin' | 'debil' | 'reinicios';
/** Motivo por el que un nodo requiere atención (estado ≠ ok, RSSI < −75 o reinicios ≥ 4); null si no */
export function motivoAtencion(k: NodoRed): MotivoAtencion | null {
  if (k.estado === 'sin') return 'sin';
  if (k.estado === 'debil' || (k.rssiAhora != null && k.rssiAhora < RSSI_DEBIL)) return 'debil';
  if ((k.reinicios ?? 0) >= REINICIOS_ATENCION) return 'reinicios';
  return null;
}
export const nodosAtencion = (ns: NodoRed[]): { nodo: NodoRed; motivo: MotivoAtencion }[] =>
  ns.flatMap((nodo) => { const motivo = motivoAtencion(nodo); return motivo ? [{ nodo, motivo }] : []; });
