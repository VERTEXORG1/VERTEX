/** GET /api/periodo/momento: qué estaba activo (línea, CEROS, cajas) en un período, o «ahora» (últimos 15 min) */
export interface LoteMomento {
  codigo?: string | null;
  producto?: string | null;
  inicio?: string | null;
  fin?: string | null;
}

export interface CeroMomento {
  ceroId: string;
  codigo: string;
  cajaId: string | null;
  cajaCodigo: string | null;
  /** El CERO estuvo encendido en el período (o en los últimos 15 min si es «ahora») */
  activoEnPeriodo: boolean;
  lote: LoteMomento | null;
  horasEnMarcha: number | null;
  /** Instante UTC (ISO) de la última lectura */
  ultimaLectura: string | null;
}

export interface CajaMomento {
  cajaId: string;
  codigo: string;
  orden: number | null;
  esSensorPiezas: boolean;
  /** La caja envió datos en el período: al menos un CERO activo */
  activaEnPeriodo: boolean;
  cerosActivos: number;
}

export interface Momento {
  periodo: { desde: string; hasta: string; esAhora: boolean };
  linea: { id: string; codigo: string; activaPorCalendario: boolean };
  lote: LoteMomento | null;
  lotes: LoteMomento[];
  ceros: CeroMomento[];
  cajas: CajaMomento[];
}

/** Período global en UTC (ISO); null = «ahora» */
export interface PeriodoUtc {
  desde: string;
  hasta: string;
}
