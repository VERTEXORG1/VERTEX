/** Contrato de la pestaña Energía y costos de la vista: copia literal de apps/frontend/src/contracts/energia.ts (no se cambia aquí). */
export interface EnergiaCero {
  cero: string;
  linea: number; // línea donde estuvo (caja por sonda) la mayor parte del período
  caja: string | null;
  /** Σ LecturasInversor5min.energia_wh / 1000 del equipo (atribución por sonda, como Equipos/momento) en el período */
  kwh: number | null;
  horas: number | null; // Σ seg_marcha / 3600
  /** En marcha en el último intervalo con lectura del período (seg_marcha > 0): gira el ventilador */
  enMarcha: boolean;
}

/** Equipo del selector de la pantalla (CEROS, motores de tramo de correa y otros). Aditivo y opcional. */
export interface EquipoEnergia {
  tipo: 'CERO' | 'TRAMO' | 'OTRO';
  codigo: string;
  nombre: string;
  /** CERO: línea donde estuvo conectado en el período (null si sin punto); TRAMO/OTRO: línea de su ubicación (null si no tiene) */
  linea: number | null;
  /** Σ LecturasInversor5min.energia_wh / 1000 del equipo en el período (energia.energia_equipos_sistema); null si no hay corriente minada */
  kwh: number | null;
  /** Horas encendido en el período (2 decimales). TRAMO/OTRO corrigen los 20 min de cada lectura; null si no hay lecturas */
  horas: number | null;
  /** La misma energía repartida por la línea donde ocurrió; [] si no hay lecturas */
  porLinea: { linea: number; kwh: number; horas: number }[];
}

export interface EnergiaLinea {
  linea: number;
  kwh: number | null; // Σ kwh de sus CEROS; null si ninguno tiene dato
  pct: number | null; // kwh / total × 100
  activa: boolean; // calendario dominante = ACTIVA (misma regla que Producción)
}

export interface LoteOpcion {
  loteId: number;
  codigo: string;
  linea: number;
  producto: string;
  formato: string;
  desde: string | null; // inicio_real ?? inicio_prog
  hasta: string | null; // fin_real; null = en curso
  /** Solo modo 'mes': kWh de la línea del lote (CEROS + tramos + otros) dentro de [max(inicio lote, desde), min(fin lote, hasta)]; null si no se cruza con el período */
  kwhPeriodo?: number | null;
}

export interface Medidor {
  codigo: string;
  nombre: string;
  ambito: 'LINEA' | 'PLANTA' | string;
  linea: number | null;
  /** Lecturas mensuales (kWh) de los últimos 5 meses hasta el mes de `hasta` (las que existan) */
  lecturas: { mes: string; kwh: number | null }[];
}

export interface Tarifa {
  costoId: number | null;
  franja: string | null; // código FRANJA_TARIFA (UNICA…)
  desde: string; // 'AAAA-MM-DD'
  hasta: string | null;
  copKwh: number | null; // null sin VER_COSTOS
  esEstimado: boolean;
  fuente: string | null;
}

export interface PrecioProducto {
  precioId: number | null;
  productoId: number | null; // null = todos los productos
  formatoId: number | null; // null = todos los formatos
  producto: string;
  formato: string;
  calidad: string; // PRIMERA / SEGUNDA / ROTURA
  desde: string;
  hasta: string | null;
  copM2: number | null;
  esEstimado: boolean;
}

export interface FilaOportunidad {
  linea: number;
  activa: boolean;
  lote: string | null; // código · producto del lote del período
  minParados: number | null; // Σ energia.CostoOportunidad.minutos
  piezasMin: number | null;
  areaM2: number | null;
  formato: string | null;
  m2Perdidos: number | null;
  copM2: number | null;
  cop: number | null;
}

export interface FilaInforme {
  linea: number;
  activa: boolean;
  kwh: number | null;
  energiaCop: number | null; // kwh × tarifa vigente (por mes)
  horasTecnico: number | null; // IntervencionesMantenimiento (vacía → null)
  manoObraCop: number | null; // CostosUnitarios (vacía → null = «sin precio»)
  repuestosUnd: number | null;
  repuestosCop: number | null;
  oportunidadCop: number | null;
}

export interface RespuestaEnergia {
  desde: string;
  hasta: string;
  modo: 'mes' | 'lote';
  loteId: number | null;
  soloLinea: number | null;
  verCostos: boolean;
  /** Tarifa vigente al final del período (COP/kWh); null sin permiso o sin tarifa */
  tarifaVigente: number | null;
  flujo: {
    totalKwh: number | null;
    lineas: EnergiaLinea[]; // siempre 1–6
    ceros: EnergiaCero[]; // todos los CEROS con punto en alguna línea en el período, ordenados por línea y caja
    /** Horas del período con datos (hasta min(hasta, ahora, última lectura + 5 min)); null si ≤ 0 */
    horasPeriodo: number | null;
  };
  /** Solo modo 'mes': kWh de cada línea con consumo fuera de todo lote (cambios de producto) = kWh de la línea − Σ kwhPeriodo de sus lotes */
  sinLote?: { linea: number; kwh: number | null }[];
  lotes: LoteOpcion[]; // lotes que tocan los meses del período (selector «Por lote»)
  medidores: Medidor[]; // [] si la base no tiene medidores
  precios: { tarifas: Tarifa[]; productos: PrecioProducto[] }; // productos [] (PreciosProducto vacía hoy)
  oportunidad: FilaOportunidad[]; // siempre 1–6; energia.CostoOportunidad vacía → campos null
  informe: FilaInforme[]; // siempre 1–6
  /** Selector de equipos por tipo: todos los equipos activos (CERO, TRAMO, OTRO), kWh del período o null sin corriente minada */
  equipos?: EquipoEnergia[];
}
