import { useSyncExternalStore } from 'react';
import type { ArbolData } from '../../contracts/arbol';

/** Motores de cada CERO (1 o 2), tal como los envía /api/arbol: los usan todas las pestañas para la marca «1M» / «2M» */
let motores: ReadonlyMap<string, number> = new Map();
const oyentes = new Set<() => void>();

export function publicarMotores(a: ArbolData): void {
  const n = new Map<string, number>();
  for (const c of [...a.lineas, ...a.fuera].flatMap((g) => g.ceros)) if (c.motores === 1 || c.motores === 2) n.set(c.codigo, c.motores);
  if (n.size === motores.size && [...n].every(([k, v]) => motores.get(k) === v)) return;
  motores = n;
  oyentes.forEach((f) => f());
}

/** «1M» (sencillo), «2M» (doble motor) o «» si no se conoce. `codigo`: «CERO-020» */
export function marcaM(codigo: string | null | undefined): '1M' | '2M' | '' {
  const m = codigo ? motores.get(codigo) : undefined;
  return m === 2 ? '2M' : m === 1 ? '1M' : '';
}

/** « 2M» con el espacio delante, para añadir tras el código; «» si no se conoce */
export const conM = (codigo: string | null | undefined): string => {
  const m = marcaM(codigo);
  return m && ` ${m}`;
};

/** Vuelve a dibujar el componente cuando llegan los tipos; el valor sirve de dependencia en los useMemo que arman HTML */
export function useMotores(): ReadonlyMap<string, number> {
  return useSyncExternalStore((f) => { oyentes.add(f); return () => oyentes.delete(f); }, () => motores);
}
