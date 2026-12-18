/* Copia literal de apps/frontend/src/contracts/graficas.ts (contrato fijado por el orquestador, 11/12/2026). */

/** C=CERO, K=Caja, L=Línea, P=Planta, T=Tramo */
export type Ambito = 'C' | 'K' | 'L' | 'P' | 'T';
export const AMBITOS: Record<Ambito, string> = { C: 'CERO', K: 'Caja', L: 'Línea', P: 'Planta', T: 'Tramo' };

/** 5 = 5 min, h = hora, d = día (día Colombia). Con 5 min se devuelven solo las últimas 48 h del rango (nota). */
export type Agregacion = '5' | 'h' | 'd';
export const AGREGACIONES: Record<Agregacion, string> = { '5': '5 min', h: 'Hora', d: 'Día' };

export type Operacion = 'avg' | 'max' | 'min' | 'sum' | 'last';

export type VariableId =
  | 'corr' | 'corrp' | 'frec' | 'fref' | 'pot' | 'volt' | 'busdc' | 'par' | 'sobre' | 'tdis' | 'kwh' | 'marcha' | 'arr'
  | 'anom' | 'temp' | 'rssi' | 'perd' | 'recon' | 'cola' | 'mberr' | 'tnodo' | 'bat' | 'vel' | 'enc' | 'evt' | 'cambios'
  | 'm2' | 'kwhtr' | 'kwhm2' | 'pzmin' | 'cop' | 'paromin' | 'copop' | 'precio' | 'hmar' | 'hcal' | 'hh';

/** Ámbitos donde aplica cada variable (columna `amb` del catálogo del contrato / de graficas.obtener_series_grafica) */
export const VARIABLES_AMB: Record<VariableId, string> = {
  corr: 'CKLPT', corrp: 'CKLP', frec: 'CKLPT', fref: 'CKLP', pot: 'CKLP', volt: 'CKLP', busdc: 'CKLP', par: 'CKLP',
  sobre: 'CKLP', tdis: 'CKLP', kwh: 'CKLP', marcha: 'CKLP', arr: 'CKLP', anom: 'CKLP', temp: 'CKLPT', rssi: 'CKLP',
  perd: 'CKLP', recon: 'CKLP', cola: 'CKLP', mberr: 'CKLP', tnodo: 'CKLP', bat: 'K', vel: 'T', enc: 'CKLP', evt: 'CKLP',
  cambios: 'CKLP', m2: 'LP', kwhtr: 'LP', kwhm2: 'LP', pzmin: 'LP', cop: 'CKLP', paromin: 'LP', copop: 'LP', precio: 'LP',
  hmar: 'C', hcal: 'C', hh: 'CKLP',
};

export interface ObjetoAmbito {
  codigo: string;
  linea: number | null;
}

export interface ObjetosGraficas {
  mes: { desde: string; hasta: string };
  objetos: Record<Ambito, ObjetoAmbito[]>;
}

export interface PuntoSerie {
  t: string; // inicio del intervalo, UTC ISO
  v: Partial<Record<VariableId, number | null>>;
}

export interface Banda {
  inicio: string;
  fin: string | null;
  texto: string;
}

export interface SeriesGraficas {
  amb: Ambito;
  obj: string;
  agr: Agregacion;
  desde: string;
  hasta: string;
  nota: string | null;
  noAplican: VariableId[];
  puntos: PuntoSerie[];
  bandas: {
    lotes: Banda[];
    paros: Banda[];
    cortes: Banda[];
  };
}

export interface VistaJson {
  v: VariableId[]; // 2–4
  amb: Ambito;
  obj: string;
  agr: Agregacion;
  doble: boolean;
  eje: Partial<Record<VariableId, 'I' | 'D'>>;
}

export interface VistaGuardada {
  id: number;
  nombre: string;
  j: VistaJson;
  desde: string | null;
  hasta: string | null;
  creada: string;
}

export interface VistaNueva {
  nombre: string;
  j: VistaJson;
  desde: string;
  hasta: string;
}
