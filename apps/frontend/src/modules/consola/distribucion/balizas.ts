import type { Caja, LineaPlanta } from '../planta.types';

/**
 * Baliza encendida (02/12/2026): un nodo recibe del inversor corriente o voltaje en un punto
 * que no tiene sonda, así que no se sabe de qué CERO son los datos.
 * Aproximación aprobada (opción A) mientras llega la Etapa 3: la caja tiene nodo y el punto tiene
 * inversor asignado y no tiene sonda. En la Etapa 3 se le suma «y está llegando señal».
 */
export interface Baliza {
  caja: Caja;
  /** Números de los puntos con la baliza encendida (1 = T1, 2 = T2) */
  puntos: number[];
}

export function balizasDe(lineas: LineaPlanta[]): Baliza[] {
  const lista: Baliza[] = [];
  for (const l of lineas) {
    for (const c of l.cajas) {
      if (!c.activa || !c.nodo) continue;
      const puntos = c.puntos.filter((t) => !!t.inversor && !t.sonda).map((t) => t.punto);
      if (puntos.length) lista.push({ caja: c, puntos: puntos.sort((a, b) => a - b) });
    }
  }
  return lista;
}

/** Puntos con baliza (lo que cuenta el aviso) */
export const totalBalizas = (b: Baliza[]) => b.reduce((n, x) => n + x.puntos.length, 0);

/** Nodo completo: todos los puntos de la caja tienen la baliza encendida */
export const nodoCompleto = (b: Baliza) => b.puntos.length > 1 && b.puntos.length === b.caja.puntos.length;
