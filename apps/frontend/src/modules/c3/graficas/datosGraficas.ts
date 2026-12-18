import type { Ambito, Agregacion, Operacion, VariableId } from '../../../contracts/graficas';
import { AGREGACIONES, AMBITOS } from '../../../contracts/graficas';

/** Catálogo GV del boceto C3 (BOCETO_C3/boceto_C3_aprobado.html 2924–2960) sin las funciones f(t): las series vienen de la base */
export interface VarGraf {
  id: VariableId;
  g: string;
  n: string;
  u: string;
  col: string;
  a: Operacion;
  amb: string;
  est?: boolean;
  ref?: [number, string][];
}

export const GV: VarGraf[] = [
  { id: 'corr', g: 'inv', n: 'Corriente', u: 'A', col: 'LecturasInversor5min.corr_prom_ca', a: 'avg', amb: 'CKLPT' },
  { id: 'corrp', g: 'inv', n: 'Pico de corriente al arrancar', u: 'A', col: 'LecturasInversor5min.corr_pico_arranque_ca', a: 'max', amb: 'CKLP' },
  { id: 'frec', g: 'inv', n: 'Frecuencia de salida', u: 'Hz', col: 'LecturasInversor5min.frec_prom_chz', a: 'avg', amb: 'CKLPT' },
  { id: 'fref', g: 'inv', n: 'Consigna del operario', u: 'Hz', col: 'LecturasInversor5min.frec_ref_chz', a: 'avg', amb: 'CKLP' },
  { id: 'pot', g: 'inv', n: 'Potencia', u: 'kW', col: 'LecturasInversor5min.pot_prom_w', a: 'avg', amb: 'CKLP' },
  { id: 'volt', g: 'inv', n: 'Voltaje de salida', u: 'V', col: 'LecturasInversor5min.volt_sal_prom_dv', a: 'avg', amb: 'CKLP' },
  { id: 'busdc', g: 'inv', n: 'Bus DC mínimo', u: 'V', col: 'LecturasInversor5min.bus_dc_min_v', a: 'min', amb: 'CKLP' },
  { id: 'par', g: 'inv', n: 'Par', u: '%', col: 'LecturasInversor5min.par_prom_dpct', a: 'avg', amb: 'CKLP' },
  { id: 'sobre', g: 'inv', n: 'Sobrecarga térmica', u: '%', col: 'LecturasInversor5min.sobrecarga_max_dpct', a: 'max', amb: 'CKLP' },
  { id: 'tdis', g: 'inv', n: 'Temperatura del disipador', u: '°C', col: 'LecturasInversor5min.t_disipador_max_c', a: 'max', amb: 'CKLP' },
  { id: 'kwh', g: 'inv', n: 'Energía', u: 'kWh', col: 'LecturasInversor5min.energia_wh', a: 'sum', amb: 'CKLP' },
  { id: 'marcha', g: 'inv', n: 'Minutos en marcha', u: 'min', col: 'LecturasInversor5min.seg_marcha', a: 'sum', amb: 'CKLP' },
  { id: 'arr', g: 'inv', n: 'Arranques', u: 'n', col: 'LecturasInversor5min.arranques', a: 'sum', amb: 'CKLP' },
  { id: 'anom', g: 'inv', n: 'Índice de anomalía (estimado)', u: 'adim.', col: 'LecturasInversor5min.anomalia_idx_m', a: 'avg', amb: 'CKLP', est: true },
  { id: 'temp', g: 'son', n: 'Temperatura del motor', u: '°C', col: 'LecturasInversor5min.temp_motor_max_dc', a: 'max', amb: 'CKLPT', ref: [[70, 'umbral TEMP_MOTOR']] },
  { id: 'rssi', g: 'nodo', n: 'RSSI', u: 'dBm', col: 'LecturasNodo5min.rssi_prom_dbm', a: 'avg', amb: 'CKLP', ref: [[-75, 'RSSI_DEBIL_DBM'], [-67, 'RSSI_META_DBM']] },
  { id: 'perd', g: 'nodo', n: 'Paquetes perdidos (ventanas faltantes)', u: 'n', col: 'LecturasNodo5min (esperadas − recibidas)', a: 'sum', amb: 'CKLP' },
  { id: 'recon', g: 'nodo', n: 'Reconexiones Wi-Fi', u: 'n', col: 'LecturasNodo5min.reconexiones', a: 'sum', amb: 'CKLP' },
  { id: 'cola', g: 'nodo', n: 'Lecturas en cola', u: 'n', col: 'LecturasNodo5min.cola', a: 'max', amb: 'CKLP' },
  { id: 'mberr', g: 'nodo', n: 'Errores Modbus', u: 'n', col: 'LecturasNodo5min.modbus_errores', a: 'sum', amb: 'CKLP' },
  { id: 'tnodo', g: 'nodo', n: 'Temperatura del nodo', u: '°C', col: 'LecturasNodo5min.t_nodo_c', a: 'avg', amb: 'CKLP' },
  { id: 'bat', g: 'nodo', n: 'Batería del nodo PILOTO', u: '%', col: 'LecturasNodo5min.bateria_pct', a: 'avg', amb: 'K', ref: [[30, 'BATERIA_AVISO_PCT']] },
  { id: 'vel', g: 'inv', n: 'Velocidad de la correa', u: 'm/min', col: 'frec_prom_chz × TramosLinea.m_min_por_hz', a: 'avg', amb: 'T' },
  { id: 'enc', g: 'est', n: 'Minutos ENCENDIDO', u: 'min', col: 'EstadoTramos.segmento = ENCENDIDO', a: 'sum', amb: 'CKLP' },
  { id: 'evt', g: 'est', n: 'Minutos en EVENTO', u: 'min', col: 'EstadoTramos.segmento = EVENTO', a: 'sum', amb: 'CKLP' },
  { id: 'cambios', g: 'est', n: 'Cambios de estado', u: 'n', col: 'CambiosEstado (conteo)', a: 'sum', amb: 'CKLP' },
  { id: 'm2', g: 'prod', n: 'm² de primera', u: 'm²', col: 'ProduccionTramoM2.m2_primera', a: 'sum', amb: 'LP' },
  { id: 'kwhtr', g: 'prod', n: 'Energía de los CEROS del tramo', u: 'kWh', col: 'ProduccionTramos.kwh', a: 'sum', amb: 'LP' },
  { id: 'kwhm2', g: 'prod', n: 'kWh por m²', u: 'kWh/m²', col: 'ProduccionTramos.kwh ÷ ProduccionTramoM2.m2', a: 'avg', amb: 'LP' },
  { id: 'pzmin', g: 'prod', n: 'Velocidad nominal', u: 'pz/min', col: 'CapacidadLineaFormato.piezas_min', a: 'avg', amb: 'LP' },
  { id: 'cop', g: 'cos', n: 'Costo de la energía', u: 'COP', col: 'energia_wh × TarifasEnergia.cop_kwh', a: 'sum', amb: 'CKLP' },
  { id: 'paromin', g: 'cos', n: 'Minutos de paro', u: 'min', col: 'Paros (fin − inicio)', a: 'sum', amb: 'LP' },
  { id: 'copop', g: 'cos', n: 'Costo de oportunidad (estimado)', u: 'COP', col: 'energia.CostoOportunidad', a: 'sum', amb: 'LP', est: true },
  { id: 'precio', g: 'cos', n: 'Precio de venta vigente (sin IVA)', u: 'COP/m²', col: 'PreciosProducto.cop_m2', a: 'avg', amb: 'LP' },
  { id: 'hmar', g: 'mant', n: 'Horas de marcha desde la orden', u: 'h', col: 'mantenimiento.CicloEquipo (Σ SesionesMarcha.seg_marcha)', a: 'last', amb: 'C', ref: [[2160, 'HORAS_CICLO_OBJETIVO']] },
  { id: 'hcal', g: 'mant', n: 'Horas calendario (días SAP × 24)', u: 'h', col: 'mantenimiento.CicloEquipo · PlanesMantenimiento.cada_dias', a: 'last', amb: 'C', ref: [[2160, 'SAP 90 d × 24 h']] },
  { id: 'hh', g: 'mant', n: 'Horas-hombre', u: 'h', col: 'IntervencionPersonal.horas', a: 'sum', amb: 'CKLP' },
];
export const GVI: Record<string, VarGraf> = Object.fromEntries(GV.map((v) => [v.id, v]));
export const GG: [string, string][] = [['inv', 'Inversor'], ['son', 'Sonda'], ['nodo', 'Nodo y red'], ['est', 'Estados'], ['prod', 'Producción'], ['cos', 'Energía y costo'], ['mant', 'Mantenimiento']];
export const GAMB = AMBITOS;
export const GAGR = AGREGACIONES;
export const GOPN: Record<Operacion, string> = { avg: 'prom', max: 'máx', min: 'mín', sum: 'Σ', last: 'último' };

/** Cruces sugeridos literales del boceto: [id, nombre, variables, ámbito, objeto, agregación, qué buscar] */
export type Cruce = [string, string, VariableId[], Ambito, string, Agregacion, string];
export const GC: Cruce[] = [
  ['ct', 'Corriente vs temperatura del motor', ['corr', 'temp'], 'C', 'CERO-011', 'h', '¿La temperatura sigue a la carga con retraso? Si sube sin que suba la corriente: ventilación, rodamiento o sonda.'],
  ['sed', 'Pico al arrancar vs anomalía y EVENTO', ['corrp', 'anom', 'evt'], 'C', 'CERO-011', 'h', 'Posible sedimentación: pico ≥ SEDIM_PICO_FACTOR tras un paro, con la anomalía subiendo antes. Advertencia, no diagnóstico.'],
  ['lote', 'kWh/m² por lote', ['kwhm2', 'm2'], 'L', 'Línea 1', 'h', 'Con las bandas de lote: compara el consumo por m² entre productos y formatos (L1-2612-01 → 03).'],
  ['rssi', 'RSSI vs paquetes perdidos', ['rssi', 'perd', 'recon'], 'K', 'L1-C01', 'h', 'Bajo −75 dBm (RSSI_DEBIL_DBM) aparecen ventanas faltantes y reconexiones: reubicar el punto de acceso o la antena.'],
  ['sap', 'Horas de marcha vs días SAP (2.160 h)', ['hmar', 'hcal'], 'C', 'CERO-011', 'd', 'SAP vence por calendario (90 d × 24 h = 2.160 h); las horas reales van detrás. La brecha es lo que VERTEX propone ahorrar.'],
  ['paro', 'Paros vs costo de oportunidad', ['paromin', 'copop'], 'L', 'Línea 1', 'h', 'Minutos con detiene_linea = 1 × piezas/min × m²/pieza × precio vigente sin IVA. Sin precio vigente no se estima.'],
  ['bus', 'Bus DC mínimo vs paquetes perdidos', ['busdc', 'perd'], 'P', 'Planta Cúcuta', 'h', 'Bajón sin corte (EventosTension: el bus cae y el nodo sigue enviando) frente a corte real (InterrupcionesEnergiaRed).'],
  ['ref', 'Consigna del operario vs corriente', ['fref', 'corr'], 'C', 'CERO-011', 'h', 'Cambios de frecuencia de referencia (VISCOSIDAD, GRAMAJE, CAMBIO_PRODUCTO) y su efecto en la carga.'],
  ['cost', 'Energía vs costo de la energía', ['kwh', 'cop'], 'P', 'Planta Cúcuta', 'd', 'kWh medidos × tarifa vigente (650 COP/kWh, estimada). Comparar con el contador para la cobertura.'],
  ['calor', 'Disipador vs temperatura del nodo', ['tdis', 'tnodo'], 'K', 'L1-C01', 'h', 'Calor dentro de la caja: si ambos suben a mediodía es el ambiente; si solo el disipador, es la carga del inversor.'],
  ['bat', 'Batería del PILOTO vs RSSI', ['bat', 'rssi'], 'K', 'L1-C01', 'h', 'Nodo PILOTO con batería: aviso al 30 % (BATERIA_AVISO_PCT); con señal débil el radio gasta más.'],
  ['arr', 'Arranques vs ENCENDIDO y EVENTO', ['arr', 'enc', 'evt'], 'C', 'CERO-011', 'h', 'Arranques repetidos y tiempo en EVENTO (EstadoTramos) antes de un paro.'],
];

/** Aviso del boceto, con el mes real con datos (dd/mm → dd/mm) */
export const avisoPeriodo = (desdeDM: string, hastaDM: string): string =>
  `Solo el mes en curso (${desdeDM} → ${hastaDM}; el detalle de 5 min vive en la base hasta el cierre). Los meses cerrados se ven solo como totales en el Dashboard; nunca se baja el detalle desde Drive. Pesos con tarifa y precios vigentes sin IVA (IVA_PCT = 19 %), estimados.`;
export const PEND = 'Borrador del boceto: pulir colores, ejes y lectura del cruce. Series reales de la base por ámbito; en Tramo la base solo tiene lo que lea el inversor del equipo del tramo.';
export const COLORES_OSCURO = ['#2BE0F0', '#F6B83C', '#A98BFF', '#5FE29A'];
export const COLORES_CLARO = ['#0A8FA0', '#B7791F', '#6B4FD8', '#1E9E5A'];
