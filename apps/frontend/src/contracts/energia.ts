/**
 * Contrato de la pestaña Energía y costos de las pantallas (fijado por el orquestador, 12/12/2026). El backend lo copia tal cual.
 * GET /api/energia/vista?desde=<ISO>&hasta=<ISO>[&lote=<loteId>]
 *   - Sin período: igual que Producción (mes Colombia del último lote ≤ ahora; si no hay, mes en curso). Período ≤ 62 días.
 *   - Con `lote` (+ `desde`/`hasta` del período global): el lote se recorta a ese período (su intersección con el mes) y solo
 *     cuenta su línea (soloLinea). Se elige desde la caja de cada línea del dibujo (lista: Todos · lotes · «Sin lote»).
 * Solo lectura. Horas UTC ISO. Lo que la base no tiene va en null → «—». Pesos solo con VER_COSTOS (mismo criterio que
 * Bandeja); sin permiso: verCostos = false y TODOS los campos en COP van en null (pantalla: candado del boceto).
 * Selección global (como las demás pestañas): línea elegida → su fila resaltada, las demás al 30 %; CERO elegido → aro cian.
 */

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
  /** Horas encendido en el período (Σ seg_marcha / 3600); null sin dato. Opcional: el backend lo añade */
  horas?: number | null;
  /** Aporte por línea (un tramo/CERO puede haber pasado por varias); vacío o ausente → se usa `linea`/`kwh` */
  porLinea?: { linea: number; kwh: number | null; horas: number | null }[];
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
  /** kWh del lote dentro del período (modo mes); null/ausente → «—». Opcional: lo añade el backend */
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
  desde: string; // 'AAAA-MM-DD'
  hasta: string | null;
  copKwh: number | null; // null sin VER_COSTOS
  esEstimado: boolean;
  fuente: string | null;
  costoId?: number; // id de la fila en TarifasEnergia
  franja?: string | null; // código de franja
}

export interface PrecioProducto {
  producto: string;
  formato: string;
  calidad: string; // PRIMERA / SEGUNDA
  desde: string;
  hasta: string | null;
  copM2: number | null;
  esEstimado: boolean;
  precioId?: number;
  productoId?: number | null;
  formatoId?: number | null;
  calidadCodigo?: string; // código del catálogo (calidad es el texto)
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
    /** Horas del período (hasta − desde, o hasta el último dato si sigue en curso); null sin dato. Opcional */
    horasPeriodo?: number | null;
    lineas: EnergiaLinea[]; // siempre 1–6
    ceros: EnergiaCero[]; // todos los CEROS con punto en alguna línea en el período, ordenados por línea y caja
  };
  lotes: LoteOpcion[]; // lotes que tocan los meses del período (selector «Por lote»)
  medidores: Medidor[]; // [] si la base no tiene medidores
  precios: { tarifas: Tarifa[]; productos: PrecioProducto[] }; // productos [] (PreciosProducto vacía hoy)
  oportunidad: FilaOportunidad[]; // siempre 1–6; energia.CostoOportunidad vacía → campos null
  informe: FilaInforme[]; // siempre 1–6
  /** Modo mes: kWh de cada línea en el período fuera de todo lote (cambio de producto); null/ausente → «—». Opcional */
  sinLote?: { linea: number; kwh: number | null }[];
  /** Selector de equipos por tipo: todos los equipos activos (CERO, TRAMO, OTRO), kWh del período o null sin corriente minada */
  equipos?: EquipoEnergia[];
}
