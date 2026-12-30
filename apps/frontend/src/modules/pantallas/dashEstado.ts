import { useCallback, useEffect, useState } from 'react';
import type { VariableSerie } from '../../contracts/series';
import { useSeleccion } from './seleccion';

/** Estado compartido por la cabecera (Desde → Hasta, variable) y las cuatro tarjetas del Dashboard */
/** Batería del ESP32 de la caja del CERO elegido, para el anillo de la barra (solo administrador) */
export type BateriaVista =
  | { tipo: 'pendiente' }
  | { tipo: 'noaplica'; motivo: string }
  | { tipo: 'valor'; pct: number; instante: string | null };

export interface DashEstado {
  desde: string;
  hasta: string;
  variable: VariableSerie;
  /** Punto elegido en la tendencia (null: la que decida el backend) */
  punto: number | null;
  /** Ciclo romano elegido en la dona (índice; null: todos) */
  ciclo: number | null;
  unidad: 'h' | 'd' | 's' | 'm';
  /** Modo de la tendencia: Resumen (todo el período en el ancho) o Detalle (escala fija, con desplazamiento) */
  modo: 'resumen' | 'detalle';
  bateria: BateriaVista;
  setModo: (m: DashEstado['modo']) => void;
  setBateria: (b: BateriaVista) => void;
  setRango: (desde: string, hasta: string) => void;
  setVariable: (v: VariableSerie) => void;
  setPunto: (t: number | null) => void;
  setCiclo: (c: number | null) => void;
  setUnidad: (u: DashEstado['unidad']) => void;
}

export function useDashEstado(): DashEstado {
  // Las fechas son las efectivas: las del árbol o, si se eligieron en la pestaña, las locales (los atajos 7/15/30/Todo son locales)
  const { rango, setRangoLocal: setRango } = useSeleccion();
  const [variable, setV] = useState<VariableSerie>('corr');
  const [punto, setPunto] = useState<number | null>(null);
  const [ciclo, setCiclo] = useState<number | null>(null);
  const [unidad, setUnidad] = useState<DashEstado['unidad']>('h');
  const [modo, setModo] = useState<DashEstado['modo']>('resumen');
  const [bateria, setBateriaE] = useState<BateriaVista>({ tipo: 'pendiente' });
  const setBateria = useCallback((b: BateriaVista) => setBateriaE((a) => (JSON.stringify(a) === JSON.stringify(b) ? a : b)), []);
  useEffect(() => {
    setCiclo(null);
    setPunto(null);
  }, [rango.desde, rango.hasta]);
  const setVariable = useCallback((v: VariableSerie) => {
    setV(v);
    setPunto(null);
  }, []);
  return { ...rango, variable, punto, ciclo, unidad, modo, bateria, setModo, setBateria, setRango, setVariable, setPunto, setCiclo, setUnidad };
}
