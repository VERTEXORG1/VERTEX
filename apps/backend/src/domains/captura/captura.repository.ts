import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';

/*
 * Data access of the capture domain (V010). Duplicates, catalog and motor
 * lookups live in red.recibir_lote_ventanas_5min; Node only authenticates the
 * device and validates the batch. The tests replace this module with a fake.
 */

export interface CredencialDispositivo {
  codigo: string;
  /** SHA-256 of the device key */
  clave_hash: Buffer;
  /** CERO the device belongs to; null when the device is a node (V017) */
  equipo_codigo: string | null;
  /** 'CERO' | 'NODO' (V017; absent on older databases) */
  tipo?: string | null;
  /** MAC of the node when the device is a node */
  nodo_mac?: string | null;
  /** v2: the box that carries the ESP32 (red.Cajas.caja_num) */
  caja_num?: number;
}

/** One reading as the procedure receives it (already validated) */
export interface RegistroLote {
  /** event_time exactly as the device sent it: the duplicate key */
  record_id: string;
  /** Same instant, UTC, without the Z (DATETIME2) */
  event_time: string;
  /** The whole batch is kept compressed in red.PaquetesRecibidos */
  registro: unknown;
}

export interface ResultadoLote {
  recibidas: number;
  nuevas: number;
  duplicadas: number;
  mediciones: number;
  /** v2: ventanas de caja guardadas, eventos del inversor y ventanas omitidas */
  ventanas_nodo?: number;
  eventos?: number;
  omitidas?: number;
  /** [V032] alarma de lecturas sin identificar de las cajas del nodo; vacio = baliza apagada */
  alarma?: AlarmaCaja[];
}

export interface AlarmaCaja {
  caja_num?: number;
  caja_codigo?: string;
  inversor_num?: number | null;
  inversor_en_caja: number | null;
  punto_en_caja: number | null;
  desde: Date | string;
  ventanas: number;
}

// the device code ('NODO-' + MAC of red.Cajas.mac) is VARCHAR(50)
export const MAX_CODIGO_DISPOSITIVO = 50;

async function ejecutar<T>(fn: () => Promise<T>): Promise<T> {
  try {
    return await fn();
  } catch (err) {
    throw errorDeBase(err) ?? err;
  }
}

/** red.obtener_credencial_dispositivo: null when it cannot send batches */
export function obtenerCredencial(codigo: string): Promise<CredencialDispositivo | null> {
  return ejecutar(async () => {
    const result = await new sql.Request()
      .input('codigo', sql.VarChar(MAX_CODIGO_DISPOSITIVO), codigo)
      .execute<CredencialDispositivo>('red.obtener_credencial_dispositivo');
    return result.recordset[0] ?? null;
  });
}

/** red.recibir_lote_ventanas_5min */
export function recibirLote(dispositivo: string, registros: RegistroLote[]): Promise<ResultadoLote> {
  return ejecutar(async () => {
    const result = await new sql.Request()
      .input('dispositivo_codigo', sql.VarChar(MAX_CODIGO_DISPOSITIVO), dispositivo)
      .input('registros', sql.NVarChar(sql.MAX), JSON.stringify(registros))
      .input('provenance', sql.VarChar(20), 'REAL')
      .input('con_alarma', sql.Bit, 1)
      .execute<ResultadoLote>('red.recibir_lote_ventanas_5min');
    const alarma = ((result.recordsets as unknown as AlarmaCaja[][])[1] ?? []).map((f) => ({
      caja_num: f.caja_num,
      caja_codigo: f.caja_codigo,
      inversor_num: f.inversor_num,
      inversor_en_caja: f.inversor_en_caja,
      punto_en_caja: f.punto_en_caja,
      desde: f.desde,
      ventanas: f.ventanas,
    }));
    return { ...result.recordset[0], alarma };
  });
}
