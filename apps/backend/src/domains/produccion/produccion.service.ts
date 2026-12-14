import sql from 'mssql';
import { ejecutarSp } from '../admin-planta/admin-planta.db';
import type { FilaPegada } from './programa';

/*
 * Programa de producción (F04, diseño E6, V015). Las reglas viven en los
 * procedimientos sp_vx_produccion_*_v2; aquí solo se llaman y se arma la respuesta.
 */

type Fila = Record<string, unknown>;

export const ESTADOS = ['PROGRAMADO', 'EN_PROCESO', 'DETENIDO', 'TERMINADO', 'CANCELADO'] as const;
export type Estado = (typeof ESTADOS)[number];

export const ACCIONES = ['INICIAR', 'DETENER', 'REANUDAR', 'FINALIZAR', 'CANCELAR'] as const;
export type Accion = (typeof ACCIONES)[number];

export const CLAVES_CONFIG = [
  'PROD_ESPERA_PAQUETE_MIN',
  'PROD_HUECO_MAX_MIN',
  'PROD_FORMATO_TOLERANCIA_PCT',
  'PROD_FORMATO_PAQUETES',
] as const;
export type ClaveConfig = (typeof CLAVES_CONFIG)[number];

/** Confirma las horas reales pendientes y sella los tramos cerrados (idempotente) */
export async function confirmarHoras(): Promise<Fila | undefined> {
  return (await ejecutarSp('dbo.sp_vx_produccion_horas_confirmar_v2', [])).recordset[0];
}

/** Igual que confirmarHoras, pero un fallo no impide responder (la siguiente vuelta lo reintenta) */
export async function confirmarHorasSinFallar(): Promise<void> {
  try {
    await confirmarHoras();
  } catch (err) {
    console.warn(`Producción: confirmación de horas fallida (${err instanceof Error ? err.message : String(err)})`);
  }
}

/** mes: 'AAAA-MM' (primer día del mes) o null = mes actual en hora de Colombia (lo resuelve el procedimiento) */
const primerDia = (mes: string | null) => (mes ? `${mes}-01` : null);

export async function listar(linea: number | null, estado: Estado | null, mes: string | null = null) {
  const { recordsets } = await ejecutarSp('dbo.sp_vx_produccion_lotes_listar_v2', [
    ['linea', sql.TinyInt, linea],
    ['estado', sql.VarChar(12), estado],
    ['mes', sql.VarChar(10), primerDia(mes)],
  ]);
  const [lotes, recuadros] = recordsets;
  return { lotes: lotes ?? [], recuadros: recuadros?.[0] ?? {} };
}

export async function detalle(loteId: number, mes: string | null = null) {
  const { recordsets } = await ejecutarSp('dbo.sp_vx_produccion_lote_detalle_v2', [
    ['lote_id', sql.Int, loteId],
    ['mes', sql.VarChar(10), primerDia(mes)],
  ]);
  const [cabecera, tramos, cajas, movimientos, recuadros] = recordsets;
  return {
    lote: cabecera?.[0] ?? null,
    tramos: (tramos ?? []).map((t) => ({
      ...t,
      cajas: (cajas ?? []).filter((c) => c.tramo_id === t.tramo_id).map(({ tramo_id: _t, ...c }) => c),
    })),
    movimientos: movimientos ?? [],
    /** Recuadros de la pantalla para este lote (suma de sus tramos) */
    recuadros: recuadros?.[0] ?? null,
  };
}

export async function cargarPrograma(actorId: string, filas: FilaPegada[], confirmar: boolean, ip: string | null) {
  const { recordsets } = await ejecutarSp('dbo.sp_vx_produccion_programa_cargar_v2', [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['filas', sql.NVarChar(sql.MAX), JSON.stringify(filas)],
    ['confirmar', sql.Bit, confirmar],
    ['ip_origen', sql.VarChar(45), ip],
  ]);
  const [resumen, detalleFilas] = recordsets;
  return { resumen: resumen?.[0] ?? {}, filas: detalleFilas ?? [] };
}

export interface CambiosPrograma {
  motivo: string;
  cambios: string | null;
  agregar: string | null;
  fecha_lanzamiento: string | null;
  turnos_dia: number | null;
  horas_turno: number | null;
  rendimiento_pct: number | null;
}

/** Edición reautenticada de un programa confirmado; devuelve lo que devuelve el procedimiento */
export async function modificarPrograma(actorId: string, programaId: number, d: CambiosPrograma, ip: string | null) {
  const r = await ejecutarSp('dbo.sp_vx_programa_modificar_v2', [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['programa_id', sql.Int, programaId],
    ['motivo', sql.NVarChar(300), d.motivo],
    ['cambios', sql.NVarChar(sql.MAX), d.cambios],
    ['ip_origen', sql.VarChar(45), ip],
    ['fecha_lanzamiento', sql.Date, d.fecha_lanzamiento],
    ['turnos_dia', sql.TinyInt, d.turnos_dia],
    ['horas_turno', sql.TinyInt, d.horas_turno],
    ['rendimiento_pct', sql.Decimal(5, 2), d.rendimiento_pct],
    ['agregar', sql.NVarChar(sql.MAX), d.agregar],
  ]);
  return r.recordsets.length > 1 ? r.recordsets : r.recordset;
}

/** Cambio de estado; con DETENER o FINALIZAR puede llevar los m² del tramo (misma transacción) */
export async function accion(actorId: string, loteId: number, a: Accion, nota: string, ip: string | null, m2: M2 | null = null) {
  const r = await ejecutarSp('dbo.sp_vx_produccion_lote_accion_v2', [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['lote_id', sql.Int, loteId],
    ['accion', sql.VarChar(10), a],
    ['nota', sql.NVarChar(500), nota],
    ['ip_origen', sql.VarChar(45), ip],
    ['m2_primera', sql.Decimal(12, 2), m2?.m2_primera ?? null],
    ['m2_segunda', sql.Decimal(12, 2), m2?.m2_segunda ?? null],
    ['m2_rotura', sql.Decimal(12, 2), m2?.m2_rotura ?? null],
  ]);
  return r.recordset[0];
}

export interface M2 {
  m2_primera: number;
  m2_segunda: number;
  m2_rotura: number;
}

export async function guardarM2(actorId: string, tramoId: number, m2: M2, nota: string, ip: string | null) {
  const r = await ejecutarSp('dbo.sp_vx_produccion_m2_guardar_v2', [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['tramo_id', sql.Int, tramoId],
    ['m2_primera', sql.Decimal(12, 2), m2.m2_primera],
    ['m2_segunda', sql.Decimal(12, 2), m2.m2_segunda],
    ['m2_rotura', sql.Decimal(12, 2), m2.m2_rotura],
    ['nota', sql.NVarChar(500), nota],
    ['ip_origen', sql.VarChar(45), ip],
  ]);
  return r.recordset[0];
}

export async function leerConfig() {
  return (await ejecutarSp('dbo.sp_vx_produccion_config_leer_v2', [])).recordset;
}

export async function cambiarConfig(actorId: string, clave: ClaveConfig, valor: string, ip: string | null) {
  const r = await ejecutarSp('dbo.sp_vx_produccion_config_cambiar_v2', [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['clave', sql.VarChar(80), clave],
    ['valor', sql.NVarChar(20), valor],
    ['ip_origen', sql.VarChar(45), ip],
  ]);
  return r.recordset[0];
}

const CINCO_MIN = 5 * 60 * 1000;

/** Temporizador del backend: confirma horas y sella tramos cada 5 min */
export function iniciarConfirmadorHoras(intervaloMs = CINCO_MIN): NodeJS.Timeout {
  const vuelta = async () => {
    try {
      const r = await confirmarHoras();
      if (Number(r?.confirmadas ?? 0) + Number(r?.sellados ?? 0) > 0) console.log(`Producción: ${JSON.stringify(r)}`);
    } catch (err) {
      console.warn(`Producción: confirmación de horas fallida (${err instanceof Error ? err.message : String(err)})`);
    }
  };
  const t = setInterval(vuelta, intervaloMs);
  t.unref();
  return t;
}
