/** Contrato de la pestaña Mantenimiento: copia literal de apps/frontend/src/contracts/mantenimiento.ts (no se cambia aquí). */
/** Dónde está el CERO al corte (grupo del mapa de desgaste del boceto) */
export type GrupoMapa = 'L1' | 'L2' | 'L3' | 'L4' | 'L5' | 'L6' | 'B1' | 'B2' | 'DISP';

export interface CicloCero {
  cero: string;
  /** Casos PENDIENTES (sin cerrar) del equipo en la bandeja, detectados antes del corte */
  pendientes: number;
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
  /** Horas reales de marcha en el ciclo hasta el corte (v2.LecturasInversor5min.seg_marcha / 3600, por sonda) */
  horasCiclo: number | null;
  /** Horas del plan (cada_horas; si el plan es solo por calendario, cada_dias × 24) */
  cadaHoras: number | null;
  /** Horas de marcha por día en los últimos 7 días con datos antes del corte */
  ritmoHorasDia: number | null;
  /** Fecha en que SAP pide el preventivo (inicio + cada_dias) */
  fechaSap: string | null;
  /** Fecha estimada en que las horas reales llegarían al plan, al ritmo actual; null si ritmo 0/null */
  fechaHoras: string | null;
  /** Horas reales que tendrá el día que SAP pide el preventivo */
  horasAlSap: number | null;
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
  /** v2.Intervenciones.intervencion_num (antes `id`, un uuid) */
  intervencion_num: number;
  numeroSap: string | null;
  cero: string;
  tipo: string;
  columna: ColumnaOrden;
  lugar: string | null;
  /** Horas-hombre o trabajo en horas; null si no hay */
  horas: number | null;
  inicio: string | null;
  fin: string | null;
  hitos: HitoOrden;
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
  /** El mes del corte está cerrado (horas de v2.ResumenDiarioEquipo) */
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

export interface RespuestaKpi {
  mes: string;
  planta: KpiFila;
  porLinea: KpiFila[];
  porCero: KpiFila[];
}
