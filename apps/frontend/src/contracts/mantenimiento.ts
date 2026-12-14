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
  /** Horas de marcha por día en los últimos 7 días con datos antes del corte */
  ritmoHorasDia: number | null;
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
  /** El mes del corte está cerrado (fila COMPILACION en v2.ArchivosDetalle) */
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
