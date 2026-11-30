/** Ancho de la figura de la caja: 680 con dos tomas, 300 más por cada toma */
export const anchoFigura = (tomas: number) => 300 * Math.max(1, tomas) + 80;
