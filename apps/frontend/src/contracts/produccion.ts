/**
 * Contrato de la pestaña Producción de las pantallas (fijado por el orquestador, 12/12/2026). El backend lo copia tal cual.
 * GET /api/produccion/vista?desde=<ISO>&hasta=<ISO>[&lote=<id>]   (período ≤ 62 días; `lote` solo cambia la fila de la línea de ese lote)
 * Sin período (corrección 12/12): el mes Colombia del último lote con inicio_real (o inicio_prog) ≤ ahora; si no hay lotes,
 * el mes en curso. Así la pestaña nunca abre vacía cuando hay datos minados (julio 2026).
 * El frontend aplica la selección global (línea, CERO, período) igual que las pestañas anteriores: línea elegida → solo
 * esa fila resaltada (las demás al 30 %); CERO elegido → resalta el lote cuyo `ceros` lo contiene y su línea.
 * Solo lectura. Horas UTC ISO. Lo que la base no tiene va en null → «—» en pantalla.
 *
 * Alcance de los datos: los MESES que toca el período (corte por mes, dec. 113–116): mes(desde) … mes(hasta),
 * mes = calendario Colombia (UTC−5). m² y kWh salen del corte por mes (ProduccionLoteMes) y del cierre
 * (ProduccionLoteCierre, última versión); nunca se inventan ni se prorratean en el backend.
 */

export type EstadoCalendario = 'ACTIVA' | 'PARO_PROGRAMADO' | 'APAGADA_PROGRAMA';

/** m² por calidad: [primera, segunda, rotura] (rotura = pérdida); cada uno null si no hay dato */
export type M2Calidades = [number | null, number | null, number | null];

export interface LoteFlujo {
  loteId: number;
  codigo: string;
  producto: string;
  formato: string;
  estado: string; // ProduccionLotes.estado
  /** m² del lote en los meses del período ÷ m2_programados × 100, entero 0–100; null si m2_programados es 0/null */
  avancePct: number | null;
  /** Parte de `avancePct` hecha antes de empezar el período (gris en la dona) */
  avancePrevioPct?: number | null;
  /** CEROS que trabajaron en el lote en los meses del período (produccion.lote_equipo_mes, solo es_cero = 1), por kWh desc.
   *  Sirve para: resaltar el lote del CERO elegido en el árbol y la lista clicable del detalle */
  ceros: { cero: string; kwh: number | null; horas: number | null }[];
}

/**
 * Detalle del lote para la interactividad del proceso (clic en la fila del Flujo):
 * GET /api/produccion/vista/lote/:loteId?desde&hasta   (mismo período que la vista; recortado al período)
 */
export interface DetalleLote {
  lote: LoteFlujo & { linea: number; inicio: string | null; fin: string | null; m2Programados: number | null };
  /** Tramos del lote (ProduccionTramos): formato y horas reales; fin null = abierto */
  tramos: { numero: number; formato: string; inicio: string | null; fin: string | null }[];
  /** Por CERO dentro del período: kWh (energia_wh/1000), horas (seg_marcha/3600), arranques, caja al momento (código) */
  ceros: { cero: string; caja: string | null; kwh: number | null; horas: number | null; arranques: number | null }[];
  /** Serie por día Colombia dentro del período ∩ lote: piezas (LecturasPiezasNodo de la línea), m² = piezas × area_m2
   *  del formato del tramo, kWh de los CEROS del lote; ppm = piezas ÷ (lecturas con piezas > 0 × 5) */
  dias: { dia: string; piezas: number | null; m2: number | null; kwh: number | null; ppm: number | null }[];
}

/** Lote de la línea en el período, para la lista de la flecha ▾ de la caja del Flujo (14/12/2026) */
export interface LoteMesFlujo {
  loteId: number;
  codigo: string;
  producto: string;
  formato: string;
  desde: string | null;
  hasta: string | null;
  m2: M2Calidades;
  m2Total: number | null;
  kwh: number | null;
  kwhPorM2: number | null;
  avance: number | null;
  /** Parte de `avance` hecha antes de empezar el período */
  avancePrevio?: number | null;
}

/** Una fila del «Flujo · línea → lote → m² → kWh» (una por cada línea 1–6, siempre las 6) */
export interface FilaFlujo {
  linea: number;
  /** Estado del calendario (CalendarioLineas) que más tiempo cubre el período; sin filas = 'ACTIVA' */
  estadoCalendario: EstadoCalendario;
  /** true si estadoCalendario = 'ACTIVA' */
  activa: boolean;
  /** Piezas por minuto en el período: Σ piezas de LecturasPiezasNodo de las cajas de la línea
   *  ÷ (nº de lecturas con piezas > 0 × 5); null si no hay lecturas */
  ppm: number | null;
  /** Formato del lote mostrado (ProduccionFormatos.codigo); null sin lote */
  formato: string | null;
  /** Lote de la línea con mayor solape con el período (inicio_real/fin_real; si no hay real, inicio_prog/fin_prog);
   *  null si ninguno */
  lote: LoteFlujo | null;
  /** m² por calidad del lote en los meses del período: cierre digitado (última versión) si está cerrado;
   *  si no, ProduccionTramoM2 sumado; si ninguno, [m2 de ProduccionLoteMes, null, null]; null sin lote */
  m2: M2Calidades | null;
  /** m² totales (Σ m2 no nulos); null sin lote o si todos son null */
  m2Total: number | null;
  /** kWh de CEROS: Σ ProduccionLoteMes.kwh del lote en los meses del período; null si no hay filas */
  kwh: number | null;
  /** kwh / m2Total; null si alguno es null o m2Total = 0 */
  kwhPorM2: number | null;
  /** (14/12/2026, opcionales: sin ellos la pantalla muestra «—» y no hay flecha ▾) Lotes de la línea en el período, por fecha */
  lotesMes?: LoteMesFlujo[];
  /** kWh de la línea fuera de todo lote («Sin lote · cambio de producto») */
  sinLoteKwh?: number | null;
  /** Lote elegido con `lote=<id>` en la petición, si es de esta línea; null = la fila es el mes completo de la línea
   *  (entonces `lote` es el primero de lotesMes y m2/kwh/kwhPorM2 están sumados) */
  loteElegidoId?: number | null;
}

export interface Flujo {
  filas: FilaFlujo[];
  /** Totales de las líneas activas con dato; null si no hay ninguno */
  m2Total: number | null;
  kwhTotal: number | null;
  /** promedio planta = kwhTotal / m2Total; null si alguno es null o 0 */
  kwhPorM2Prom: number | null;
  /** true si todos los meses del período están cerrados (el boceto muestra «Mes cerrado: …») */
  mesCerrado: boolean;
}

/** Calendario de líneas del mes de `hasta` (recortado a ese mes, Colombia) */
export interface TramoCalendario {
  linea: number;
  desde: string; // ISO, recortado al inicio del mes
  hasta: string; // ISO, recortado al fin del mes (NULL en la base = fin del mes)
  estado: EstadoCalendario;
  motivo: string | null;
}

export interface Calendario {
  mes: string; // 'AAAA-MM'
  diasMes: number;
  tramos: TramoCalendario[];
}

/** Fila de «Lotes y cierre»: lotes de la planta que tocan los meses del período */
export interface FilaLote {
  loteId: number;
  codigo: string;
  linea: number;
  producto: string;
  formato: string;
  estado: string;
  /** Σ m² censados de la última versión del cierre; si no hay cierre, Σ ProduccionLoteMes.m2 de los meses; null si nada */
  m2Censados: number | null;
  /** Σ m² digitados de la última versión del cierre; null sin cierre */
  m2Digitados: number | null;
  /** Total m² censado de la última versión del cierre (un solo total, lo cuenta el sensor); null sin cierre */
  censado: number | null;
  /** Calidades digitadas del cierre (para el formulario de corrección); null sin cierre */
  digitado: M2Calidades | null;
  kwhCeros: number | null; // ProduccionLoteCierre.kwh_ceros (total del lote)
  /** kWh del mes consultado; kWh que se trasladan de otros meses y cuáles ('AAAA-MM'); solo hay traslado si el lote cruza de mes */
  kwhMes: number | null;
  kwhTraslado: number | null;
  trasladoMeses: string[];
  version: number | null;
  corrigeMotivo: string | null;
  cerradoEn: string | null;
  finTentativo: string | null; // ProduccionLotes.fin_tentativo
  /** Tramo abierto (para «Cerrar lote…» con m² del tramo); null si no hay */
  tramoAbiertoId: number | null;
}

/** Fila de «Programa del mes»: un lote del programa del mes de `hasta` */
export interface FilaPrograma {
  loteId: number;
  linea: number;
  producto: string;
  formato: string;
  desde: string; // inicio_prog
  hasta: string; // fin_prog
  m2Meta: number | null; // m2_programados
  ppm: number | null; // la base no guarda piezas/min del programa → null
  m2Stock: number | null;
  umbralPct: number | null;
  m2Esperados: number | null;
  duracionEstimadaH: number | null;
  finTentativo: string | null;
  /** Opcionales: los añade el backend (fin vigente, estado del lote, código, m² a producir, línea produciendo, ids de catálogo) */
  finVigente?: string | null;
  finReal?: string | null;
  inicioReal?: string | null;
  inicioVigente?: string | null;
  estado?: string;
  codigo?: string;
  m2Necesidad?: number | null;
  /** m² del cierre del lote (1.ª, 2.ª y rotura); null sin cierre */
  m2Primera?: number | null;
  m2Segunda?: number | null;
  m2Rotura?: number | null;
  produciendo?: boolean | null;
  productoId?: number;
  formatoId?: number;
  /** 'AAAA-MM' del programa de origen si el lote viene heredado de un mes anterior; null si es del mes */
  mesOrigen?: string | null;
  /** Solo en heredados: programa propio del lote (para modificar_programa) */
  programaId?: number;
}

export interface Programa {
  programaId: number;
  mes: string; // 'AAAA-MM'
  estado: string; // ProgramasMensuales.estado
  confirmadoEn: string | null;
  fechaLanzamiento: string | null; // 'AAAA-MM-DD'
  turnosDia: number | null;
  horasTurno: number | null;
  rendimientoPct: number | null;
  m2Total: number | null;
  filas: FilaPrograma[];
}

export interface RespuestaProduccion {
  desde: string;
  hasta: string;
  meses: string[]; // 'AAAA-MM' de los meses que toca el período
  flujo: Flujo;
  calendario: Calendario;
  lotes: FilaLote[];
  /** Programa del mes de `hasta`; null si no hay */
  programa: Programa | null;
  /** Registro de modificaciones del programa: la base no lo guarda aún → siempre [] (pantalla: «Sin modificaciones») */
  modificaciones: { cuando: string; quien: string; motivo: string; cambio: string }[];
  /** Catálogo para el lote nuevo del cierre (opcional) */
  catalogo?: { productos: { id: number; nombre: string; formatos?: number[] }[]; formatos: { id: number; nombre: string; areaM2?: number | null }[] };
  /** Lotes PROGRAMADO del mes siguiente (elegibles como siguiente al cerrar) */
  siguientesMes?: { loteId: number; codigo: string | null; linea: number; producto: string; formato: string; desde: string }[];
}

/** GET /api/produccion/lotes/:id/historial → { eventos }. `cuando` ISO UTC; las fechas de `antes`/`despues` llegan ISO UTC con Z */
export interface HistorialEvento {
  cuando: string;
  quien: string;
  cambio: string;
  detalle: { campo: string; antes: string | null; despues: string | null }[];
  motivo: string | null;
}
