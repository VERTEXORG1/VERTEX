import type { Caja, Toma } from './planta.types';

/** Pendientes de una toma, calculados con los datos que hay (la API aún no da eventos ni contacto) */
export function pendientesToma(t: Toma): string[] {
  const lista: string[] = [];
  if (!t.cero) lista.push('CERO desconectado');
  if (!t.sonda) lista.push('Sonda sin conectar');
  if (!t.inversor) lista.push('Inversor sin asignar');
  if (t.sonda_irregular) lista.push('La sonda envía datos de forma irregular');
  return lista;
}

/** Hay al menos un CERO conectado en alguna toma de la caja */
export const tieneCero = (c: Caja) => c.tomas.some((t) => !!t.cero);

/** Caja en funcionamiento: tiene nodo y al menos un CERO conectado */
export const enFuncionamiento = (c: Caja) => c.activa && !!c.nodo && tieneCero(c);
