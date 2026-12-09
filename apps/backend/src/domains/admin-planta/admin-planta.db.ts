import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';
import { ReglaError } from '../identity/identity.repository';

/*
 * Ejecucion de procedimientos sp_vx_* de la consola de planta (F04, Etapa 2) y
 * traduccion de sus THROW 50400/50403/50404/50409 a errores HTTP. Los mensajes
 * de los procedimientos empiezan por un codigo ("CAJA_CON_NODO: ...") que el
 * frontend usa para pedir la confirmacion.
 */

/** Error de regla con codigo opcional (p. ej. TRASLADO_REQUIERE_CONFIRMACION) */
export class PlantaError extends ReglaError {
  constructor(
    status: number,
    message: string,
    readonly codigo: string | null,
  ) {
    super(status, message);
    this.name = 'PlantaError';
  }
}

const ESTADO_DE_THROW: Record<number, number> = { 50400: 400, 50403: 403, 50404: 404, 50409: 409 };
const CODIGO = /^([A-Z][A-Z_]{3,}):\s*([\s\S]*)$/;

/** Error de base de datos → DbUnavailableError, PlantaError o el mismo error */
export function traducir(err: unknown): unknown {
  const base = errorDeBase(err);
  if (base) return base;
  if (err instanceof sql.RequestError) {
    const estado = ESTADO_DE_THROW[err.number ?? 0];
    if (estado) {
      const m = CODIGO.exec(err.message);
      return new PlantaError(estado, m ? m[2] : err.message, m ? m[1] : null);
    }
  }
  return err;
}

export type Tipo = sql.ISqlType | (() => sql.ISqlType);
export type Parametro = [nombre: string, tipo: Tipo, valor: unknown];

export interface Resultado {
  recordset: Record<string, unknown>[];
  recordsets: Record<string, unknown>[][];
}

/** Ejecuta un procedimiento y devuelve sus conjuntos de resultados */
export async function ejecutarSp(nombre: string, parametros: Parametro[]): Promise<Resultado> {
  try {
    const req = new sql.Request();
    for (const [n, t, v] of parametros) req.input(n, t, v);
    const r = await req.execute(nombre);
    return {
      recordset: (r.recordset ?? []) as Record<string, unknown>[],
      recordsets: r.recordsets as unknown as Record<string, unknown>[][],
    };
  } catch (err) {
    throw traducir(err);
  }
}

/** Consulta de solo lectura (texto fijo, sin parametros del usuario) → filas */
export async function ejecutarConsulta(texto: string): Promise<Record<string, unknown>[]> {
  try {
    const r = await new sql.Request().query(texto);
    return (r.recordset ?? []) as Record<string, unknown>[];
  } catch (err) {
    throw traducir(err);
  }
}

/** Parametros comunes de toda escritura */
export function escritura(actorId: string, ip: string | null): Parametro[] {
  return [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['ip_origen', sql.VarChar(45), ip],
  ];
}
