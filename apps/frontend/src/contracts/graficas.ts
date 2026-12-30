/**
 * Contrato de la pestaña Gráficas de las pantallas (fijado por el orquestador, 11/12/2026). El backend lo copia tal cual.
 * Boceto: BOCETO_C3/boceto_C3_aprobado.html, `vistaGraf` (3117–) y catálogos GV/GAMB/GAGR/GOPN/GC (2924–2990).
 * Solo ADMINISTRADOR (403 para otros roles; 401 sin sesión). Horas UTC ISO; la interfaz muestra hora de Colombia.
 * Lo que la base no tiene → null → «—» (nunca inventar). Período: «solo el mes en curso» del boceto = el mes Colombia
 * de la última LecturasInversor5min (hoy julio 2026 en VERTEX_PRUEBA); desde/hasta deben caer en ese mes (400 si no).
 *
 * GET    /api/graficas/objetos                        → ObjetosGraficas
 * GET    /api/graficas/series?amb=C&obj=CERO-011&vars=corr,temp&desde=AAAA-MM-DD&hasta=AAAA-MM-DD&agr=h → SeriesGraficas
 * GET    /api/graficas/vistas                         → VistaGuardada[]   (solo las del usuario de la sesión)
 * POST   /api/graficas/vistas   body VistaNueva       → VistaGuardada     (mismo nombre del usuario = reemplaza, sin distinguir mayúsculas)
 * DELETE /api/graficas/vistas/:id                     → 204               (solo si es del usuario; si no, 404)
 *
 * Base (agente 09): graficas.listar_objetos_grafica, graficas.obtener_series_grafica, graficas.obtener_bandas_grafica, graficas.guardar_vista_grafica,
 * graficas.listar_vistas_grafica, graficas.borrar_vista_grafica (tabla GraficasGuardadas de V027; sin migración nueva).
 */

/** C=CERO, K=Caja, L=Línea, P=Planta, T=Tramo (GAMB del boceto) */
export type Ambito = 'C' | 'K' | 'L' | 'P' | 'T';
export const AMBITOS: Record<Ambito, string> = { C: 'CERO', K: 'Caja', L: 'Línea', P: 'Planta', T: 'Tramo' };

/** 5 = 5 min, h = hora, d = día (día Colombia). Con 5 min se devuelven solo las últimas 48 h del rango (nota). */
export type Agregacion = '5' | 'h' | 'd';
export const AGREGACIONES: Record<Agregacion, string> = { '5': '5 min', h: 'Hora', d: 'Día' };

export type Operacion = 'avg' | 'max' | 'min' | 'sum' | 'last';

/**
 * Catálogo de variables: ids y textos literales del GV del boceto (el frontend lo copia con n, u, col, a, amb, est, ref, g).
 * `amb` = ámbitos donde aplica. La agregación entre equipos del ámbito dentro de un intervalo usa la misma operación
 * (sum suma todos; avg promedia; max/min; last = último valor).
 * Fuente y escala (base → unidad mostrada):
 *  corr    LI5.corr_prom_ca/100 A avg CKLPT        corrp  LI5.corr_pico_arranque_ca/100 A max CKLP
 *  frec    LI5.frec_prom_chz/100 Hz avg CKLPT      fref   LI5.frec_ref_chz/100 Hz avg CKLP
 *  pot     LI5.pot_prom_w/1000 kW avg CKLP         volt   LI5.volt_sal_prom_dv/10 V avg CKLP
 *  busdc   LI5.bus_dc_min_v V min CKLP             par    LI5.par_prom_dpct/10 % avg CKLP
 *  sobre   LI5.sobrecarga_max_dpct/10 % max CKLP   tdis   LI5.t_disipador_max_c °C max CKLP
 *  kwh     LI5.energia_wh/1000 kWh sum CKLP        marcha LI5.seg_marcha/60 min sum CKLP
 *  arr     LI5.arranques n sum CKLP                anom   LI5.anomalia_idx_m/1000 adim. avg CKLP (estimada)
 *  temp    LI5.temp_motor_max_dc/10 °C max CKLPT   (ref 70 «umbral TEMP_MOTOR»)
 *  rssi    LN5.rssi_prom_dbm dBm avg CKLP          perd   ventanas esperadas (1 cada 5 min por nodo) − recibidas, sum CKLP
 *  recon   LN5.reconexiones n sum CKLP             cola   LN5.cola n max CKLP
 *  mberr   LN5.modbus_errores n sum CKLP           tnodo  LN5.t_nodo_c °C avg CKLP
 *  bat     LN5.bateria_pct % avg K
 *  vel     LI5.frec_prom_chz/100 × TramosLinea.m_min_por_hz m/min avg T
 *  enc     minutos de EstadoTramos con segmento 1 (Activo) solapados al intervalo, sum CKLP
 *  evt     ídem segmento 3 (Evento), sum CKLP          cambios conteo de CambiosEstado.detectado_en, sum CKLP
 *  m2      ProduccionTramoM2.m2_primera repartido por ProduccionTramos (inicio_real–fin_real) proporcional al tiempo, sum LP
 *  kwhtr   ProduccionTramos.kwh, mismo reparto, sum LP
 *  kwhm2   kwhtr ÷ (m2_primera+m2_segunda+m2_rotura) del intervalo, avg LP
 *  pzmin   CapacidadLineaFormato.piezas_min vigente del formato del lote en curso, avg LP
 *  cop     energia_wh/1000 × TarifasEnergia.cop_kwh vigente (planta), sum CKLP
 *  paromin minutos de Paros con detiene_linea = 1 solapados al intervalo, sum LP
 *  copop   energia.CostoOportunidad.cop repartido por minutos del paro, sum LP (estimada)
 *  precio  PreciosProducto.cop_m2 vigente (calidad PRIMERA) del producto/formato del lote en curso, avg LP
 *  hmar    mantenimiento.CicloEquipo.horas_ciclo (valor actual, mismo en todo el rango), last C (ref 2160 HORAS_CICLO_OBJETIVO)
 *  hcal    mantenimiento.CicloEquipo.dias_ciclo × 24, last C (ref 2160 «SAP 90 d × 24 h»)
 *  hh      IntervencionPersonal.horas por la fecha de su intervención, sum CKLP
 * Pertenencia de equipos/nodos al ámbito (en cada lectura, no la foto de hoy):
 *  C: LI5.equipo_num = el del CERO; sus variables de nodo = nodo de la caja del punto donde se leyó.
 *  T: equipo con Equipos.tramo_id = el tramo.   K: puntos de la caja (Puntos) y su nodo (AsignacionNodoCaja vigente).
 *  L: cajas de la línea (y sus tramos para lo de producción).   P: toda la planta.
 */
export type VariableId =
  | 'corr' | 'corrp' | 'frec' | 'fref' | 'pot' | 'volt' | 'busdc' | 'par' | 'sobre' | 'tdis' | 'kwh' | 'marcha' | 'arr'
  | 'anom' | 'temp' | 'rssi' | 'perd' | 'recon' | 'cola' | 'mberr' | 'tnodo' | 'bat' | 'vel' | 'enc' | 'evt' | 'cambios'
  | 'm2' | 'kwhtr' | 'kwhm2' | 'pzmin' | 'cop' | 'paromin' | 'copop' | 'precio' | 'hmar' | 'hcal' | 'hh';

export interface ObjetoAmbito {
  codigo: string; // CERO-011, L1-C01, «Línea 1» (texto del boceto), L1-T01, «Planta Cúcuta» (Plantas.nombre)
  linea: number | null; // para resaltar con la selección global
}

export interface ObjetosGraficas {
  /** Rango con datos: mes Colombia de la última lectura (fechas AAAA-MM-DD, hora de Colombia) */
  mes: { desde: string; hasta: string };
  objetos: Record<Ambito, ObjetoAmbito[]>; // C: CEROS con alguna lectura en el mes primero; resto en orden de código
}

export interface PuntoSerie {
  t: string; // inicio del intervalo, UTC ISO
  /** un valor por variable pedida que aplica en el ámbito; null = sin dato */
  v: Partial<Record<VariableId, number | null>>;
}

export interface Banda {
  inicio: string; // UTC ISO
  fin: string | null; // null = en curso
  texto: string; // lote: «L2-2607-01 · <producto>»; paro: «Paro · <causa o 'sin clasificar'>»; corte: «Corte de energía · <alcance>»
}

export interface SeriesGraficas {
  amb: Ambito;
  obj: string;
  agr: Agregacion;
  desde: string; // UTC ISO efectivo (con 5 min puede recortarse a las últimas 48 h)
  hasta: string; // UTC ISO
  nota: string | null; // 'Con 5 min se muestran las últimas 48 h del rango (576 puntos por variable).' o null
  /** variables pedidas que no aplican en el ámbito (no salen en puntos) */
  noAplican: VariableId[];
  puntos: PuntoSerie[]; // todos los intervalos del rango, también los vacíos (v con null)
  bandas: {
    lotes: Banda[]; // solo ámbitos L y P (ProduccionLotes de la línea / planta)
    paros: Banda[]; // Paros del ámbito
    cortes: Banda[]; // InterrupcionesEnergiaRed y EventosTension del ámbito
  };
}

/** variables_json de GraficasGuardadas: el `j` del boceto (gAplicar) */
export interface VistaJson {
  v: VariableId[]; // 2–4 (400 si no)
  amb: Ambito;
  obj: string;
  agr: Agregacion;
  doble: boolean;
  eje: Partial<Record<VariableId, 'I' | 'D'>>;
}

export interface VistaGuardada {
  id: number; // grafica_id
  nombre: string; // ≤ 100
  j: VistaJson;
  desde: string | null; // AAAA-MM-DD (rango_desde)
  hasta: string | null;
  creada: string; // UTC ISO
}

export interface VistaNueva {
  nombre: string;
  j: VistaJson;
  desde: string;
  hasta: string;
}
