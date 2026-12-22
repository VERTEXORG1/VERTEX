import { llamarAdmin } from '../adminApi';

/*
 * Programa de producción (F04, diseño E6): /api/produccion. Las horas llegan en UTC (ISO)
 * y se muestran en hora de Colombia. Las cifras decimales llegan como números.
 */

export type EstadoLote = 'PROGRAMADO' | 'EN_PROCESO' | 'DETENIDO' | 'TERMINADO' | 'CANCELADO';
/** Estado que se muestra (dec. 118): 6 estados; EN_TRANSICION = lote abierto nacido en un mes anterior */
export type EstadoCodigo = 'PROGRAMADO' | 'EN_PROCESO' | 'SUSPENDIDO' | 'EN_TRANSICION' | 'CERRADO' | 'CANCELADO';
export type AccionLote = 'INICIAR' | 'DETENER' | 'REANUDAR' | 'FINALIZAR' | 'CANCELAR';

export interface Lote {
  lote_id: number;
  codigo: string;
  producto: string;
  formato: string;
  area_m2: number;
  linea: number;
  estado: EstadoLote;
  condicion?: 'EN_TRANSICION' | null;
  estado_codigo?: EstadoCodigo;
  estado_mostrado?: string;
  inicio_prog: string;
  fin_prog: string;
  m2_programados: number;
  adelantado: boolean;
  pendiente: boolean;
}

export interface Recuadros {
  m2_programados: number | null;
  piezas: number | null;
  m2_sensor: number | null;
  m2_primera: number | null;
  m2_segunda: number | null;
  m2_rotura: number | null;
  horas: number | null;
  ah: number | null;
}

export interface CajaTramo {
  caja_codigo: string;
  posicion: number;
  cero_codigo: string | null;
  piezas: number | null;
  m2: number | null;
  perdida: number | null;
  obstruido_s: number | null;
  horas: number;
  ah: number;
}

export interface Tramo {
  tramo_id: number;
  numero: number;
  formato: string;
  area_m2: number;
  inicio_clic: string;
  inicio_por: string | null;
  inicio_nota: string;
  inicio_real: string | null;
  inicio_fuente: 'PAQUETE' | 'CLIC' | null;
  cierre_tipo: 'DETENER' | 'FINALIZAR' | 'CANCELAR' | null;
  cierre_clic: string | null;
  cierre_por: string | null;
  cierre_nota: string | null;
  fin_real: string | null;
  fin_fuente: 'PAQUETE' | 'CLIC' | null;
  piezas_prom: number | null;
  m2_prom: number | null;
  perdida: number | null;
  obstruido_s: number | null;
  horas: number | null;
  ah: number | null;
  sellado_en: string | null;
  hash: string | null;
  m2_primera: number | null;
  m2_segunda: number | null;
  m2_rotura: number | null;
  m2_nota: string | null;
  m2_por: string | null;
  m2_en: string | null;
  cajas: CajaTramo[];
}

export interface CabeceraLote extends Omit<Lote, 'pendiente'> {
  creado_en: string;
  creado_por: string | null;
  cancelado_en: string | null;
  cancelado_por: string | null;
  cancelado_nota: string | null;
  atraso_inicio_min: number | null;
  atraso_fin_min: number | null;
  en_proceso_linea: string | null;
  anteriores: string | null;
}

export interface Movimiento {
  fecha: string;
  username: string | null;
  accion: string;
  nota: string | null;
}

export interface DetalleLote {
  lote: CabeceraLote;
  tramos: Tramo[];
  movimientos: Movimiento[];
  /** Recuadros de la pantalla para este lote (suma de sus tramos) */
  recuadros?: Recuadros | null;
}

export interface ResumenCarga {
  filas: number;
  validas: number;
  con_aviso: number;
  rechazadas: number;
  codigo_desde: string | null;
  codigo_hasta: string | null;
  cargadas: number;
}

export interface FilaCarga {
  fila: number;
  producto: string | null;
  formato: string | null;
  linea_txt: string | null;
  inicio: string | null;
  fin: string | null;
  inicio_txt: string | null;
  fin_txt: string | null;
  m2: number | null;
  m2_txt: string | null;
  estado: 'VALIDA' | 'AVISO' | 'RECHAZADA';
  mensaje: string | null;
  codigo: string | null;
}

export interface Carga {
  resumen: ResumenCarga;
  filas: FilaCarga[];
}

export interface Ajuste {
  clave: string;
  valor: string;
  descripcion: string | null;
  actualizado_en: string | null;
  actualizado_por: string | null;
}

export function listarLotes(linea: string, estado: string, mes = '') {
  const q = new URLSearchParams();
  if (mes) q.set('mes', mes);
  if (linea) q.set('linea', linea);
  if (estado) q.set('estado', estado);
  const s = q.toString();
  return llamarAdmin<{ lotes: Lote[]; recuadros: Recuadros }>(`/api/produccion/lotes${s ? `?${s}` : ''}`);
}

export const detalleLote = (id: number, mes = '') => llamarAdmin<DetalleLote>(`/api/produccion/lotes/${id}${mes ? `?mes=${encodeURIComponent(mes)}` : ''}`);

export const validarPrograma = (texto: string) => llamarAdmin<Carga>('/api/produccion/programa/validar', { method: 'POST', body: { texto } });

/** Comprueba la clave del usuario de la sesión; si no es correcta lanza con el mensaje del backend */
export const verificarClave = async (clave: string): Promise<void> => {
  await llamarAdmin<{ ok: boolean }>('/api/produccion/clave', { method: 'POST', body: { clave } });
};

export const cargarPrograma = (texto: string, password_actual: string) =>
  llamarAdmin<Carga>('/api/produccion/programa', { method: 'POST', body: { texto, password_actual } });

/** Cambio de un lote del programa: solo los campos que cambian; inicio/fin 'AAAA-MM-DD', linea '1'..'6' */
export interface CambioLotePrograma {
  lote_id: number;
  producto?: string;
  formato?: string;
  linea?: string;
  inicio?: string;
  fin?: string;
  m2_programados?: number;
  m2_stock?: number;
  m2_necesidad?: number;
  umbral_pct?: number;
}

/** Edición reautenticada de un programa confirmado (motivo 10–300 caracteres) */
export const modificarPrograma = (programaId: number, motivo: string, password_actual: string, cambios: CambioLotePrograma[]) =>
  llamarAdmin<unknown>(`/api/produccion/programa/${programaId}`, { method: 'PUT', body: { motivo, password_actual, cambios } });

/** Corrección de un cierre de lote: crea una versión nueva (solo digitados y fecha; el censado es un total del sensor; motivo 10–300 caracteres) */
export interface CuerpoCierre {
  digitadoPrimera: number | null;
  digitadoSegunda: number | null;
  digitadoRotura: number | null;
  finReal: string | null;
}
export const corregirCierreLote = (loteId: number, c: CuerpoCierre, motivo: string, password_actual: string) =>
  llamarAdmin<{ version: number }>(`/api/produccion/lotes/${loteId}/cierre`, { method: 'POST', body: { ...c, motivo, password_actual } });

export interface M2Tramo {
  m2_primera: number;
  m2_segunda: number;
  m2_rotura: number;
}

/** Cambio de estado; con DETENER o FINALIZAR puede llevar los m² del tramo (se graban juntos, todo o nada) */
export const accionLote = (id: number, accion: AccionLote, nota: string, password_actual: string, m2?: M2Tramo | Record<string, unknown>) =>
  llamarAdmin<{ estado: EstadoLote; tramo_numero: number | null }>(`/api/produccion/lotes/${id}/accion`, {
    method: 'POST',
    body: { accion, ...(nota ? { nota } : {}), ...(m2 && 'clave' in m2 ? {} : { password_actual }), ...(m2 ?? {}) },
  });

/** Corrige el inicio real de un lote en proceso (pide la clave; queda en auditoría) */
export const corregirInicioReal = (loteId: number, inicio_real: string, password_actual: string) =>
  llamarAdmin<unknown>(`/api/produccion/lotes/${loteId}/inicio-real`, { method: 'POST', body: { inicio_real, password_actual } });

/** Solo tramos cerrados (p. ej. un lote detenido que aún no los tiene) */
export const guardarM2 = (tramoId: number, m2: M2Tramo, nota: string, password_actual: string) =>
  llamarAdmin<unknown>(`/api/produccion/tramos/${tramoId}/m2`, { method: 'PUT', body: { ...m2, nota, password_actual } });

export const leerAjustes = () => llamarAdmin<{ ajustes: Ajuste[] }>('/api/produccion/config');

export const cambiarAjuste = (clave: string, valor: string, password_actual: string) =>
  llamarAdmin<unknown>('/api/produccion/config', { method: 'PUT', body: { clave, valor, password_actual } });
