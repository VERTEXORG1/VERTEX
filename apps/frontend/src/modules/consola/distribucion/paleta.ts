import type { KeyboardEvent } from 'react';

/**
 * Paletas de la caja 2.5D: claras (la cabecera, el cuerpo y la franja del nodo ya no pesan) y solo los recuadros de los puntos
 * (`celda`) quedan oscuros, con los mismos valores del boceto. Con nodo: azul petróleo muy claro. Sin nodo: gris azulado claro.
 */
export const PALETA = {
  nodo: { lado: '#8FB3C1', base: '#7DA2B1', cuerpo: '#D3E4EB', cab: '#B5D0DB', tope: '#4FB3C7', franja: '#E6F0F4', borde: '#3C6B7D', celda: '#0A3A49' },
  gris: { lado: '#A8B5BD', base: '#97A5AF', cuerpo: '#E0E6EA', cab: '#CBD3D9', tope: '#9AA9B3', franja: '#EDF0F2', borde: '#6D8797', celda: '#2F4752' },
} as const;

/** Colores de los indicadores */
export const VERDE = '#2FBF6B';
export const ROJO = '#E5483D';
export const GRIS_PUNTO = '#9AA9B3';

/** Enter o espacio activan un elemento SVG con role="link" o "button" */
export const abrirConTeclado = (alAbrir: () => void) => (e: KeyboardEvent) => {
  if (e.key === 'Enter' || e.key === ' ') {
    e.preventDefault();
    alAbrir();
  }
};
