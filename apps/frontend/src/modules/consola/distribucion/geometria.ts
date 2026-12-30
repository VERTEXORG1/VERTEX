import type { Caja } from '../planta.types';

/** Ancho de una caja en el escritorio: 224 con dos puntos; cada punto suma 108 */
export const anchoCaja = (puntos: number) => Math.max(224, 8 + 108 * puntos);

/** Separación entre cajas del escritorio (224 de caja + 16 de aire) */
export const PASO = 16;

export interface Hueco {
  caja: Caja;
  x: number;
  w: number;
}

/** Las posiciones de la línea que se dibujan: siempre todas, en su orden (las apagadas como caja fantasma) */
export function huecosDeLinea(cajas: Caja[]): Caja[] {
  return [...cajas].sort((a, b) => a.posicion - b.posicion);
}

/** Coloca los huecos de izquierda a derecha (escritorio) */
export function colocarEscritorio(huecos: Caja[]): Hueco[] {
  let x = 10;
  return huecos.map((caja) => {
    const w = caja.activa ? anchoCaja(caja.puntos.length) : 224;
    const h = { caja, x, w };
    x += w + PASO;
    return h;
  });
}

/** Alto de la caja del celular según sus puntos (dos por fila) */
export const altoMovil = (puntos: number) => 48 + 70 * Math.max(1, Math.ceil(puntos / 2));

export interface HuecoMovil {
  caja: Caja;
  y: number;
  h: number;
}

/** Coloca los huecos de arriba abajo (celular) */
export function colocarMovil(huecos: Caja[]): HuecoMovil[] {
  let y = 52;
  return huecos.map((caja) => {
    const h = caja.activa ? altoMovil(caja.puntos.length) : 80;
    const r = { caja, y, h };
    y += h + 14;
    return r;
  });
}

export const activas = (cajas: Caja[]) => cajas.filter((c) => c.activa).length;
