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

/** Líneas de cada AP: las de la base; si ningún AP las trae, como el boceto (1,2,6 al primero; 3,4,5 al segundo; un solo AP: todas) */
export function lineasPorAp(R: RespuestaRedC3): { ap: PuntoAcceso; lineas: number[] }[] {
  const aps = R.aps.slice(0, MAX_APS);
  const con = lineasConNodos(R);
  const conBase = aps.some((a) => a.lineas.length > 0);
  return aps.map((ap, i) => {
    let ls: number[];
    if (conBase) ls = ap.lineas.filter((n) => con.includes(n));
    else if (aps.length === 1) ls = con;
    else ls = con.filter((n) => ((i === 0 ? [1, 2, 6] : [3, 4, 5]) as number[]).includes(n));
    return { ap, lineas: ls };
  });
}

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
