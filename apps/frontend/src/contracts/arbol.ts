/** GET /api/arbol: líneas, tramos y CEROS fuera de línea (contrato S4, árbol único de C3) */
export interface CeroArbol {
  codigo: string;
  caja_codigo: string | null;
  nodo_mac: string | null;
  estado: string | null;
  lote: { codigo: string; producto: string | null } | null;
  rssi: number | null;
  /** Instante UTC de la última señal (ISO) */
  rssi_ts: string | null;
}

export interface TramoArbol {
  numero: number;
  activo: boolean;
  caja_codigo: string | null;
  nodo_mac: string | null;
}

export interface LineaArbol {
  numero: number;
  nombre: string;
  ceros: CeroArbol[];
  tramos: TramoArbol[];
}

export type ClaveBanco = 'BANCO_1' | 'BANCO_2' | 'DISPONIBLES';

export interface FueraArbol {
  clave: ClaveBanco;
  nombre: string;
  ceros: CeroArbol[];
}

export interface ArbolData {
  /** Instante UTC (ISO) de la consulta */
  actualizado: string;
  lineas: LineaArbol[];
  fuera: FueraArbol[];
}
