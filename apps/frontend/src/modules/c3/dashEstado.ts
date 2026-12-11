import { useCallback, useState } from 'react';
import type { VariableSerie } from '../../contracts/series';
import { DESDE_INICIAL, HASTA_INICIAL } from './dash.service';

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
  /** Toma elegida en la tendencia (null: la que decida el backend) */
  toma: number | null;
  /** Ciclo romano elegido en la dona (índice; null: todos) */
  ciclo: number | null;
  unidad: 'h' | 'd' | 's' | 'm';
  /** Modo de la tendencia: Resumen (todo el período en el ancho) o Detalle (escala fija, con desplazamiento) */
  modo: 'resumen' | 'detalle';
  bateria: BateriaVista;
  /** Primer día con datos del CERO elegido (AAAA-MM-DD, Colombia); null mientras no se conoce */
  primerDia: string | null;
  setPrimerDia: (d: string | null) => void;
  setModo: (m: DashEstado['modo']) => void;
  setBateria: (b: BateriaVista) => void;
  setRango: (desde: string, hasta: string) => void;
  setVariable: (v: VariableSerie) => void;
  setToma: (t: number | null) => void;
  setCiclo: (c: number | null) => void;
  setUnidad: (u: DashEstado['unidad']) => void;
}

export function useDashEstado(): DashEstado {
  const [rango, setR] = useState({ desde: DESDE_INICIAL, hasta: HASTA_INICIAL });
  const [variable, setV] = useState<VariableSerie>('corr');
  const [toma, setToma] = useState<number | null>(null);
  const [ciclo, setCiclo] = useState<number | null>(null);
  const [unidad, setUnidad] = useState<DashEstado['unidad']>('h');
  const [modo, setModo] = useState<DashEstado['modo']>('resumen');
  const [bateria, setBateriaE] = useState<BateriaVista>({ tipo: 'pendiente' });
  const [primerDia, setPrimerDia] = useState<string | null>(null);
  const setBateria = useCallback((b: BateriaVista) => setBateriaE((a) => (JSON.stringify(a) === JSON.stringify(b) ? a : b)), []);
  const setRango = useCallback((desde: string, hasta: string) => {
    setR({ desde, hasta });
    setCiclo(null);
    setToma(null);
  }, []);
  const setVariable = useCallback((v: VariableSerie) => {
    setV(v);
    setToma(null);
  }, []);
  return { ...rango, variable, toma, ciclo, unidad, modo, bateria, primerDia, setPrimerDia, setModo, setBateria, setRango, setVariable, setToma, setCiclo, setUnidad };
}
