/**
 * Contrato de la pestaña Mantenimiento (fijado por el orquestador, 11/12/2026). El backend lo copia tal cual.
 * «Lógica invertida»: el calendario SAP (cada_dias del plan) llega antes que las horas reales de marcha.
 * GET /api/mantenimiento?desde=<ISO>&hasta=<ISO>   (sin período = «ahora»; el corte del ciclo es `hasta` o ahora)
 * GET /api/mantenimiento/kpi?mes=<AAAA-MM>         (fiabilidad del mes)
 * Solo lectura. Horas UTC ISO. Lo que la base no tiene va en null → «—».
 */

/** Dónde está el CERO al corte (grupo del mapa de desgaste del boceto) */
export type GrupoMapa = 'L1' | 'L2' | 'L3' | 'L4' | 'L5' | 'L6' | 'B1' | 'B2' | 'DISP';

export interface CicloCero {
  cero: string;
  equipoNum: number;
  grupo: GrupoMapa;
  linea: number | null;
  caja: string | null;
  rol: string | null;
  /** Número del ciclo (I, II…) y su inicio: último preventivo con reinicia_ciclo antes del corte;
   *  si no hay, el inicio del plan vigente o la primera lectura del equipo */
  cicloNumero: number;
  cicloRomano: string;
  cicloInicio: string | null;
  /** Calendario SAP: días transcurridos del ciclo al corte y días del plan (cada_dias) */
  diasCiclo: number | null;
  /** Horas exactas (1 decimal) entre cicloInicio y el corte efectivo */
  horasCalendario: number | null;
  cadaDias: number | null;
  /** Horas reales de marcha en el ciclo hasta el corte (LecturasInversor5min.seg_marcha / 3600, por sonda) */
  horasCiclo: number | null;
  /** Horas del plan (cada_horas; si el plan es solo por calendario, cada_dias × 24) */
  cadaHoras: number | null;
  /** Promedio de horas de marcha por día de todo el ciclo actual (horas del ciclo / días desde el inicio VERTEX hasta el corte) */
  ritmoHorasDia: number | null;
  /** Desde cuándo cuenta SAP: última orden (fecha_ultima_sap de la carga confirmada o último preventivo cerrado); null sin orden previa */
  sapInicio: string | null;
  /** Desde cuándo cuenta VERTEX: nunca antes de la primera medición */
  vertexInicio: string | null;
  /** Días entre sapInicio y la primera medición; 0 si arrancan juntos. No se suman ni se inventan */
  diasSinMedir: number;
  /** Fecha en que SAP pide el preventivo (inicio + cada_dias) */
  fechaSap: string | null;
  /** Fecha estimada en que las horas reales llegarían al plan, al ritmo actual; null si ritmo 0/null */
  fechaHoras: string | null;
  /** Horas reales que tendrá el día que SAP pide el preventivo */
  horasAlSap: number | null;
  /** Pendientes de mantenimiento del CERO (opcional): con más de 0 el mapa lo hace titilar en rojo suave */
  pendientes?: number;
}

export interface HitoOrden {
  retiradoEn: string | null;
  llegadaLugarEn: string | null;
  lugar: string | null;
  esperaRepuestoMin: number | null;
  trabajoMin: number | null;
  regresoEn: string | null;
  prioridad: string | null;
}

export type ColumnaOrden = 'ABIERTA' | 'EN BANCO' | 'ESPERANDO REPUESTO' | 'CERRADA';

export interface OrdenMant {
  /** Intervenciones.intervencion_num (v2; antes `id` uuid) */
  intervencion_num: number;
  numeroSap: string | null;
  cero: string;
  /** Intervenciones.clase: PREVENTIVO / CORRECTIVO / INSPECCION */
  tipo: string;
  columna: ColumnaOrden;
  lugar: string | null;
  /** Horas-hombre o trabajo en horas; null si no hay */
  horas: number | null;
  inicio: string | null;
  fin: string | null;
  /** La orden toca el período consultado; las demás son de otras fechas */
  enPeriodo: boolean;
  especialidad: 'ELECTRICA' | 'MECANICA' | null;
  /** SAP contra VERTEX; null si la orden no tiene fecha programada de SAP o no tiene CERO */
  sap: ComparacionSap | null;
  hitos: HitoOrden;
}

export interface ComparacionSap {
  fechaSap: string;
  fechaUltima: string | null;
  /** Horas reales de marcha del ciclo el día que SAP pide la orden; proyectadas al ritmo actual si ese día aún no llega */
  horasEseDia: number | null;
  proyectada: boolean;
  /** Fecha en que se completan las horas del plan (2.160 h) */
  fechaHoras: string | null;
  /** fechaHoras − fechaSap en días enteros (positivo: SAP llega antes) */
  diferenciaDias: number | null;
}

export interface FilaRepuesto {
  codigo: string;
  nombre: string;
  tipoComponente: string | null;
  usadosMes: number | null;
  vecesSinExistencia: number | null;
}

export interface RespuestaMantenimiento {
  corte: string;
  /** El mes del corte está cerrado (fila COMPILACION en retencion.ArchivosMensuales) */
  mesCerrado: boolean;
  ceros: CicloCero[];
  ordenes: OrdenMant[];
  repuestos: FilaRepuesto[];
  personal: { codigo: string; rol: string | null; especialidad: string | null }[];
}

export interface KpiFila {
  etiqueta: string;
  horasMarcha: number | null;
  fallas: number | null;
  mtbf: number | null;
  mttr: number | null;
  /** % de preventivos a tiempo; null sin preventivos */
  preventivoATiempo: number | null;
}

/** GET /api/mantenimiento/kpi?desde=ISO&hasta=ISO[&causa=CODIGO] (hasta exclusivo; `mes=AAAA-MM` sigue sirviendo) */
export interface RespuestaKpi {
  desde: string;
  hasta: string;
  /** Tipo de falla filtrado (solo afecta fallas y MTBF); null = todas */
  causa: string | null;
  planta: KpiFila;
  porLinea: KpiFila[];
  porCero: KpiFila[];
  /** Tipos de falla (CausasParo.es_falla = 1) con sus paros confirmados en el rango, sin filtrar */
  causas: { codigo: string; nombre: string; fallas: number }[];
}

/** GET /api/mantenimiento/kpi/tendencia?hasta=AAAA-MM[&causa=CODIGO]: planta, los últimos 6 meses hasta ese mes, del más antiguo al más reciente */
export interface RespuestaTendencia {
  meses: ({ mes: string } & Omit<KpiFila, 'etiqueta'>)[];
}

/** Campos del Excel de SAP */
export type CampoSap = 'numero_sap' | 'equipo' | 'fecha_programada' | 'fecha_ultima_sap' | 'tipo' | 'descripcion';

export interface FilaCargaSap {
  /** Fila del Excel */
  fila: number;
  numeroSap: string;
  cero: string;
  especialidad: 'ELECTRICA' | 'MECANICA';
  /** AAAA-MM-DD */
  fechaProgramada: string;
  fechaUltima: string;
  descripcion: string | null;
}

/**
 * POST /api/mantenimiento/ordenes/sap?confirmar=0|1 · cuerpo: el .xlsx tal cual
 * (Content-Type application/vnd.openxmlformats-officedocument.spreadsheetml.sheet). ADMINISTRADOR o ING_MANTENIMIENTO.
 * confirmar=0: vista previa, no guarda nada. confirmar=1: guarda y confirma todo o nada.
 * 200 siempre que el archivo se pudo leer: si `faltan` o `errores` traen algo, no se guardó nada. 400 { mensaje } si no es un .xlsx legible; 403 sin rol.
 * GET /api/mantenimiento/ordenes/sap/plantilla: descarga plantilla_ordenes_SAP.xlsx (cualquier usuario con sesión).
 */
export interface RespuestaCargaSap {
  guardado: boolean;
  /** Títulos encontrados en la fila de encabezado */
  encontradas: string[];
  /** Qué título se usó para cada campo */
  reconocidas: { campo: CampoSap; titulo: string }[];
  /** Nombres legibles de TODAS las columnas obligatorias que faltan */
  faltan: string[];
  /** Todos los errores de datos, por fila */
  errores: { fila: number | null; motivo: string }[];
  filas: FilaCargaSap[];
  /** Avisos del cruce con la última orden cerrada en VERTEX (solo al guardar) */
  avisos: { cero: string; detalle: string }[];
}
