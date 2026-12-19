/**
 * Contrato de la pestaña Red y nodos de las pantallas (fijado por el orquestador, 12/12/2026). El backend lo copia tal cual.
 * GET /api/red/vista?desde=<ISO>&hasta=<ISO>   (≤ 62 días; sin período = mes Colombia de la última LecturasNodo5min)
 * Solo lectura. Horas UTC ISO. Lo que la base no tiene → null → «—».
 * Fuentes: Nodos (+ AsignacionNodoCaja vigente al `hasta` → CajasInversores, Lineas), PuntosAcceso, LecturasNodo5min
 * (rssi_prom_dbm, rssi_min_dbm, bssid, reconexiones, seg_sin_red, causa_reinicio, cola), ResumenMensualNodo (vacía hoy:
 * si no hay fila se calcula del detalle del período), InterrupcionesEnergiaRed, Balizas (es_referencia, lugar_id).
 * Selección global: línea elegida → solo su fila resaltada; CERO elegido → resalta la caja/nodo donde está (cajaDelCero).
 */

/** Umbrales del boceto (PARAM_NODO): señal débil < −75 dBm; meta −67 dBm */
export const RSSI_DEBIL = -75;
export const RSSI_META = -67;

export type EstadoNodo = 'ok' | 'debil' | 'sin';

export interface NodoRed {
  nodoNum: number;
  nombre: string; // v2: 'NODO <código de caja>' (p. ej. NODO L2-C03); nodoNum = caja_num
  tipo: string | null; // v2: siempre 'CAJA' (ya no hay RECEPTOR_BANCO)
  linea: number | null; // por AsignacionNodoCaja vigente al `hasta`
  caja: string | null; // CajasInversores código (p. ej. L2-C03)
  cajaPosicion: number | null; // 1–10 en la línea (para el orden del dibujo)
  ap: string | null; // PuntosAcceso.nombre según el bssid más frecuente de sus lecturas; null si no hay
  /** Última lectura del período */
  rssiAhora: number | null;
  ultimaLectura: string | null;
  /** 'sin' si no hay lectura en los últimos 15 min del período (o ninguna); 'debil' si rssiAhora < −75; si no 'ok' */
  estado: EstadoNodo;
  cola: number | null; // cola de la última lectura (lecturas en memoria)
  /** Del período (o de ResumenMensualNodo si cubre todo el período) */
  rssiProm: number | null;
  rssiMin: number | null;
  ventanasBajo: number | null; // lecturas con rssi_prom < −75
  ventanasRecibidas: number | null;
  ventanasEsperadas: number | null; // minutos del período ÷ 5, solo mientras el nodo estuvo asignado; null si no se puede
  reconexiones: number | null;
  reinicios: number | null; // lecturas con causa_reinicio no nula
}

export interface PuntoAcceso {
  nombre: string;
  bssid: string | null;
  lado: string | null; // texto del lado (banco 1 / banco 2) si existe
  lineas: number[]; // líneas cuyos nodos hablan con este AP (por bssid); [] si no hay lecturas
}

export interface Interrupcion {
  /** EventosRed.clase v2: SIN_DATOS, FALLA_NODO, ENERGIA_PLANTA, ENERGIA_CAJA, RED_TOTAL, RED_LOCAL (los viejos ya no salen) */
  clase: 'SIN_DATOS' | 'FALLA_NODO' | 'ENERGIA_PLANTA' | 'ENERGIA_CAJA' | 'RED_TOTAL' | 'RED_LOCAL' | string;
  inicio: string;
  fin: string | null;
  duracionMin: number | null;
  linea: number | null;
  cajasAfectadas: number | null;
}

export interface RespuestaRed {
  desde: string;
  hasta: string;
  resumen: {
    nodos: number; // nodos con asignación a caja vigente (más receptores)
    conSenal: number; // estado ok + debil
    debiles: number;
    sinSenal: number;
    /** Σ ventanasRecibidas ÷ Σ ventanasEsperadas × 100 en el último día del período; null si no se puede */
    ventanasHoyPct: number | null;
  };
  aps: PuntoAcceso[];
  nodos: NodoRed[]; // ordenados por línea y posición de caja
  /** Receptores de banco (Nodos.tipo = RECEPTOR_BANCO) y baliza fija (Balizas.es_referencia = 1); [] si no hay */
  /** v2: siempre [] (el receptor de banco no se migró) */
  receptores: { nodo: string; lugar: string | null; balizaReferencia: string | null }[];
  /** Interrupciones de los últimos 7 días hasta `hasta` (InterrupcionesEnergiaRed); [] si vacía */
  interrupciones: Interrupcion[];
  /** Días (AAAA-MM-DD Colombia) de la franja de 7 días, para el eje del dibujo */
  dias7: string[];
  /** Líneas apagadas (sus nodos se dibujan en gris, sin alarma); opcional */
  lineasApagadas?: number[];
}
