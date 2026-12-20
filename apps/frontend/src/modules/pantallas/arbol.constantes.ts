/**
 * Cómo se piden los puntos de cada caja en /api/arbol:
 *  - 'periodo': todos los CEROS que trabajaron en cada punto durante el periodo (opción B; el dibujo de la planta los lista).
 *  - 'cierre': solo el CERO al cierre del periodo, como antes (opción A). Cambiar esta constante basta para volver.
 */
export const MODO_PUNTOS: 'periodo' | 'cierre' = 'periodo';
