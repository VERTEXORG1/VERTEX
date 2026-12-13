/** GET /api/series y GET /api/dashboard/resumen (pestaña Dashboard de C3). Todos los instantes son ISO UTC. */
export type Tomas = { numero: number; inversor_serie: string; funcion: string | null; nodo_num: number | null }[];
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
  toma: number | null;
  tomas: Tomas;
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
  info: {
    estado: Estado | null;
    producto: string | null;
    lote: string | null;
    linea: number | null;
    caja_codigo: string | null;
    doble: boolean;
    tomas: Tomas;
    sondas: { alias: string | null; estado: string | null; funcion: string | null; desde: string }[];
    /** Última lectura de NIVEL_BATERIA del ESP32 de la caja (solo el prototipo de L1-C01); null = no aplica. Opcional mientras el backend no la envíe. */
    bateria?: { pct: number | null; instante: string | null } | null;
  };
  bloques: { n: number; estado: Estado; inicio: string; fin: string; minutos: number }[];
  bloques_total: number;
  /** Línea de tiempo del período: [estado, a, b] con a y b en minutos enteros desde `desde` (todos los bloques). Opcional mientras el backend no la envíe. */
  linea_tiempo?: Array<[Estado, number, number]>;
  ubicacion: { lugar_codigo: string | null; lugar_nombre: string | null; linea: number | null; caja_codigo: string | null; caja_posicion: number | null };
}
