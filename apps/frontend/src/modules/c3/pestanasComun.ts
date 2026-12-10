import type { ArbolData, CeroArbol } from '../../contracts/arbol';
import type { Seleccion } from './seleccion';

export interface CeroUbicado extends CeroArbol {
  /** Línea (1..6) o null si está fuera de línea */
  linea: number | null;
  /** Nombre del grupo: «Línea 1», «Banco 1», «Disponibles» */
  grupo: string;
  /** true: banco o Disponibles (fuera de línea) */
  fuera: boolean;
  disponible: boolean;
}

/** Todos los CEROS del árbol con su línea o banco */
export function todosLosCeros(arbol: ArbolData): CeroUbicado[] {
  const r: CeroUbicado[] = [];
  for (const l of arbol.lineas) for (const c of l.ceros) r.push({ ...c, linea: l.numero, grupo: l.nombre, fuera: false, disponible: false });
  for (const f of arbol.fuera) for (const c of f.ceros) r.push({ ...c, linea: null, grupo: f.nombre, fuera: true, disponible: f.clave === 'DISPONIBLES' });
  return r;
}

/** CEROS que cubre la selección global (línea, banco o CERO; sin selección: todos) */
export function cerosDeSeleccion(arbol: ArbolData, s: Seleccion): CeroUbicado[] {
  return todosLosCeros(arbol).filter((c) => {
    if (s.cero) return c.codigo === s.cero;
    if (s.linea) return c.linea === s.linea;
    if (s.banco) return c.fuera && arbol.fuera.find((f) => f.clave === s.banco)?.ceros.some((x) => x.codigo === c.codigo);
    return true;
  });
}
