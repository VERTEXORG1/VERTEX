/** GET /api/series y GET /api/dashboard/resumen (pestaña Dashboard de las pantallas). Todos los instantes son ISO UTC. */
export interface InversorSerie { inversor_num: number; posicion_en_caja: number; inversor_serie: string; funcion: string | null; caja_num: number | null }
export type Inversores = InversorSerie[];
export type VariableSerie = 'corr' | 'frec' | 'pot' | 'volt' | 'temp' | 'sobre' | 'rssi';

export interface SeriesRespuesta {
  cero: string;
  variable: VariableSerie;
  nombre: string;
  unidad: string;
  desde: string;
  hasta: string;
  paso_min: 5 | 15 | 60 | 240;
  agregacion: 'max' | 'min';
  fuente: 'inversor' | 'nodo';
  /** Inversores.inversor_num elegido (antes `toma`) */
  inversor_num: number | null;
  inversores: Inversores;
  aviso: string | null;
  nominal: number | null;
  umbral_min: number | null;
  umbral_max: number | null;
  puntos: { t: string; v: number }[];
  eventos: { instante: string; fin: string | null; tipo: 'FALLA' | 'SOBRECARGA' | 'ALARMA' | 'REARME'; codigo_falla_id: number | null }[];
}

export type Estado = 'ENCENDIDO' | 'APAGADO' | 'EVENTO' | 'MANTENIMIENTO';

export interface ResumenRespuesta {
  cero: string;
  desde: string;
  hasta: string;
  primer_dato: string | null;
  horas: Record<Estado, number>;
  ciclos: { numero: number; romano: string; inicio: string; fin: string; completo: boolean; horas: Record<Estado, number> }[];
  /** Tramo del rango anterior al primer ciclo con número (o todo el rango si no hay cortes). Opcional en pruebas */
  previo?: { inicio: string; fin: string; horas: Record<Estado, number> } | null;
  /** Mantenimientos que tocan el período, con sus fechas completas. Opcional en pruebas */
  mantenimientos?: { inicio: string; fin: string }[];
  info: {
    estado: Estado | null;
    producto: string | null;
    lote: string | null;
    linea: number | null;
    caja_codigo: string | null;
    doble: boolean;
    inversores: Inversores;
    caja_num: number | null;
    sondas: { alias: string | null; estado: string | null; funcion: string | null; desde: string }[];
    /** Última lectura de NIVEL_BATERIA del ESP32 de la caja (solo el prototipo de L1-C01); null = no aplica. Opcional mientras el backend no la envíe. */
    bateria?: { pct: number | null; instante: string | null } | null;
  };
  bloques: { n: number; estado: Estado; inicio: string; fin: string; minutos: number; /** Solo en EVENTO: las que lo causaron */ variables?: string[] }[];
  bloques_total: number;
  /** Línea de tiempo del período: [estado, a, b] con a y b en minutos enteros desde `desde` (todos los bloques). Opcional mientras el backend no la envíe. */
  linea_tiempo?: Array<[Estado, number, number, string[]?]>;
  ubicacion: { ubicacion_codigo: string | null; ubicacion_nombre: string | null; linea: number | null; caja_codigo: string | null; caja_posicion: number | null };
}
