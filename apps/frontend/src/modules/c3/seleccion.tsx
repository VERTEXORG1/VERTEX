import { createContext, useCallback, useContext, useMemo, useState } from 'react';
import type { ReactNode } from 'react';
import type { ClaveBanco } from '../../contracts/arbol';

/** Selección global del árbol: la leen todas las pestañas. Nada se guarda entre sesiones. */
export interface Seleccion {
  linea: number | null;
  banco: ClaveBanco | null;
  cero: string | null;
  tramo: number | null;
}

export const SIN_SELECCION: Seleccion = { linea: null, banco: null, cero: null, tramo: null };

interface SeleccionCtx {
  seleccion: Seleccion;
  /** Línea o banco elegido está plegado (segundo clic): conserva CERO y tramo */
  plegada: boolean;
  /** Va a una línea, un banco o a «Todas las líneas»; borra CERO y tramo (el aviso lo pide el árbol) */
  irA: (destino: { linea?: number | null; banco?: ClaveBanco | null }) => void;
  /** CERO elegido (null: todos); `ubicacion` lo sitúa en su línea o banco */
  elegirCero: (codigo: string | null, ubicacion?: { linea?: number | null; banco?: ClaveBanco | null }) => void;
  elegirTramo: (numero: number | null) => void;
  alternarPlegado: () => void;
  limpiar: () => void;
}

const Ctx = createContext<SeleccionCtx | null>(null);

export function SeleccionProvider({ children, inicial = SIN_SELECCION }: { children: ReactNode; inicial?: Seleccion }) {
  const [seleccion, setSeleccion] = useState<Seleccion>(inicial);
  const [plegada, setPlegada] = useState(false);

  const irA = useCallback((d: { linea?: number | null; banco?: ClaveBanco | null }) => {
    setSeleccion({ linea: d.linea ?? null, banco: d.banco ?? null, cero: null, tramo: null });
    setPlegada(false);
  }, []);
  const elegirCero = useCallback((codigo: string | null, u?: { linea?: number | null; banco?: ClaveBanco | null }) => {
    setSeleccion((s) => ({
      linea: u ? (u.linea ?? null) : s.linea,
      banco: u ? (u.banco ?? null) : s.banco,
      cero: codigo,
      // El tramo se conserva solo dentro de la misma línea
      tramo: !u || (u.linea ?? null) === s.linea ? s.tramo : null,
    }));
    setPlegada(false);
  }, []);
  const elegirTramo = useCallback((numero: number | null) => {
    setSeleccion((s) => ({ ...s, tramo: numero }));
    setPlegada(false);
  }, []);
  const alternarPlegado = useCallback(() => setPlegada((p) => !p), []);
  const limpiar = useCallback(() => {
    setSeleccion(SIN_SELECCION);
    setPlegada(false);
  }, []);

  const valor = useMemo(
    () => ({ seleccion, plegada, irA, elegirCero, elegirTramo, alternarPlegado, limpiar }),
    [seleccion, plegada, irA, elegirCero, elegirTramo, alternarPlegado, limpiar],
  );
  return <Ctx.Provider value={valor}>{children}</Ctx.Provider>;
}

export function useSeleccion(): SeleccionCtx {
  const v = useContext(Ctx);
  if (!v) throw new Error('useSeleccion fuera de SeleccionProvider');
  return v;
}

export const NOMBRE_BANCO: Record<ClaveBanco, string> = { BANCO_1: 'Banco 1', BANCO_2: 'Banco 2', DISPONIBLES: 'Disponibles' };

/** «Línea 1 › CERO-011 › Tramo 3» (vacío si no hay selección) */
export function textoSeleccion(s: Seleccion): string {
  const p: string[] = [];
  if (s.linea) p.push(`Línea ${s.linea}`);
  if (s.banco) p.push(NOMBRE_BANCO[s.banco]);
  if (s.cero) p.push(s.cero);
  if (s.tramo && s.linea) p.push(`Tramo ${s.tramo}`);
  return p.join(' › ');
}
