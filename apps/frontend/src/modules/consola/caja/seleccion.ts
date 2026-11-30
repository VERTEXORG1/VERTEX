/** Lo elegido en la vista de la caja (árbol o puntos de la figura); la ficha de la derecha lo muestra */
export interface Seleccion {
  tipo: 'caja' | 'nodo' | 'inversor' | 'cero' | 'sonda';
  /** Número de toma (inversor, CERO y sonda) */
  toma?: number;
}

export const mismaSeleccion = (a: Seleccion, b: Seleccion) => a.tipo === b.tipo && a.toma === b.toma;

/** Diálogo abierto desde las acciones de la caja o desde la ficha */
export type DialogoCaja =
  | { tipo: 'activar' | 'anexar' | 'cambiar' | 'editar' | 'apagar' | 'retirar' | 'agregarToma' | 'quitarToma' }
  | { tipo: 'inversor'; toma?: number };
