import { llamarAdmin } from '../consola/adminApi';

/** Ficha de GET /api/admin/minado/resumen: un código de chequeo y sus errores abiertos */
export interface ResumenCodigo {
  codigo: string;
  descripcion: string;
  tabla: string;
  accionSugerida: string;
  abiertos: number;
}

/** Fila de GET /api/admin/minado/errores (fechas ISO UTC) */
export interface ErrorMinado {
  errorId: number | string;
  filaId: number | string | null;
  codigo: string;
  tabla: string;
  clave: string | null;
  fechaDato: string | null;
  detalle: string | null;
  descripcion: string;
  explicacion: string | null;
  accionSugerida: string | null;
  estado: string;
  creado: string | null;
  usuario: string | null;
  accion: string | null;
  valorAnterior: string | null;
  valorNuevo: string | null;
  /** Lote al que pertenece la fila, si el servidor lo informa (en ProduccionLotes la clave ya es el lote) */
  loteId?: number | string | null;
}

export type AccionMinado = 'CAMBIAR_FECHA' | 'CORRER' | 'CANCELAR' | 'ELIMINAR';

export interface CuerpoAccion {
  accion: AccionMinado;
  columna?: string;
  /** ISO UTC */
  nuevaFecha?: string;
}

export interface RespuestaAccion {
  ok: boolean;
  mensaje: string;
}

const BASE = '/api/admin/minado';

export const listarResumen = (mes: string) => llamarAdmin<ResumenCodigo[]>(`${BASE}/resumen?mes=${encodeURIComponent(mes)}`);

export const listarErrores = (mes: string, codigo: string) =>
  llamarAdmin<ErrorMinado[]>(`${BASE}/errores?mes=${encodeURIComponent(mes)}&codigo=${encodeURIComponent(codigo)}&estado=ABIERTO`);

export const listarColumnasFecha = () => llamarAdmin<Record<string, string[]>>(`${BASE}/columnas-fecha`);

export const ejecutarAccion = (errorId: number | string, cuerpo: CuerpoAccion) =>
  llamarAdmin<RespuestaAccion>(`${BASE}/errores/${encodeURIComponent(String(errorId))}/accion`, { method: 'POST', body: cuerpo });

export const revisarMes = (mes: string) => llamarAdmin<ResumenCodigo[]>(`${BASE}/revisar`, { method: 'POST', body: { mes } });

/** Hora de Colombia (AAAA-MM-DDThh:mm, campo datetime-local) de un instante UTC */
export function aColombiaLocal(iso: string | null | undefined): string {
  if (!iso) return '';
  const t = new Date(iso).getTime();
  return Number.isNaN(t) ? '' : new Date(t - 5 * 3600_000).toISOString().slice(0, 16);
}

/** Instante UTC (ISO) de una fecha y hora escritas en hora de Colombia (UTC−5, sin horario de verano) */
export function deColombiaAUtc(local: string): string | null {
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(local)) return null;
  const t = new Date(`${local.slice(0, 16)}:00-05:00`);
  return Number.isNaN(t.getTime()) ? null : t.toISOString();
}
