/** GET /api/arbol: líneas, tramos y CEROS fuera de línea (contrato S4, árbol único de las pantallas) */
export interface CeroArbol {
  codigo: string;
  /** Motores del equipo: 1 (sencillo) o 2 (doble motor); opcional: el backend puede no enviarlo */
  motores?: number | null;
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
  /** Código del equipo (MT-xxx) del motor del tramo; es el «cero» de sus anomalías */
  equipo_codigo?: string | null;
}

/** Un CERO que trabajó en un punto durante el periodo (solo con modo=periodo); instantes UTC (ISO) */
export interface TramoHistorialPunto {
  codigo: string;
  desde: string;
  hasta: string;
}

export interface PuntoHistorial {
  posicion_en_caja: number;
  historial: TramoHistorialPunto[];
}

export interface CajaHistorial {
  caja_codigo: string;
  puntos: PuntoHistorial[];
}

export interface LineaArbol {
  numero: number;
  nombre: string;
  ceros: CeroArbol[];
  tramos: TramoArbol[];
  /** La línea está apagada: no cuenta como falla (opcional: el backend puede no enviarlo) */
  apagada?: boolean;
  /** Nodos (cajas) de la línea y los que tienen señal al `datosHasta` (opcionales) */
  nodos?: number;
  nodosConSenal?: number;
  /** Historial de los puntos de cada caja en el periodo (solo con modo=periodo) */
  cajas_historial?: CajaHistorial[];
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
  /** Instante UTC (ISO) del último dato recibido; con él se mide la señal (opcional) */
  datosHasta?: string | null;
}
