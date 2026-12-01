/** Single source of the "Encendido" green: donut sector, legend dot and Sonda dot */
export const COLOR_ENCENDIDO = '#4CAF50';

/** Dot of the "Sonda" row: green = Encendido, grey = Apagado, red = anything else */
export type SondaColor = 'verde' | 'gris' | 'rojo';

export const COLOR_SONDA: Record<SondaColor, string> = { verde: COLOR_ENCENDIDO, gris: '#90A4AE', rojo: '#E53935' };
