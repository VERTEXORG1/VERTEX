import sql from 'mssql';
import { errorDeBase } from '../equipos/equipos.service';
import { ReglaError } from '../identity/identity.repository';

/*
 * Consola de administrador (F04, Etapa 1): sondas y opcion de captura.
 * Las reglas y la auditoria viven en los procedimientos sp_vx_*; Node solo
 * los ejecuta con el actor y la IP, y traduce sus errores THROW.
 */

export type Opcion = 'A' | 'B';

export interface OpcionActiva {
  opcion: Opcion;
  desde: string;
}

export interface Sonda {
  sonda_id: number;
  funcion: string | null;
  rom: string;
  alias: string | null;
  estado: string;
  cero: string | null;
  desde: string | null;
}

/** Traslado de una sonda ya asignada a otro CERO sin confirmar (409) */
export class TrasladoSinConfirmarError extends ReglaError {
  constructor(
    message: string,
    readonly ceroActual: string | null,
  ) {
    super(409, message);
    this.name = 'TrasladoSinConfirmarError';
  }
}

const MENSAJE_POR_ESTADO: Record<number, string> = {
  400: 'Los datos enviados no son válidos.',
  403: 'No tienes permiso para esta acción.',
  404: 'No se encontró la sonda o el CERO indicado.',
  409: 'La acción entra en conflicto con el estado actual.',
};
const ESTADO_DE_THROW: Record<number, number> = { 50400: 400, 50403: 403, 50404: 404, 50409: 409 };

/** Error de base de datos → DbUnavailableError, ReglaError (mensaje en español) o el mismo error */
function traducir(err: unknown): unknown {
  const base = errorDeBase(err);
  if (base) return base;
  if (err instanceof sql.RequestError) {
    const estado = ESTADO_DE_THROW[err.number ?? 0];
    if (estado) {
      if (estado === 409 && err.message.startsWith('TRASLADO_REQUIERE_CONFIRMACION')) {
        const cero = /asignada a (\S+?)\.\s/.exec(err.message)?.[1] ?? null;
        return new TrasladoSinConfirmarError('La sonda ya está asignada a otro CERO. Confirma el traslado.', cero);
      }
      return new ReglaError(estado, MENSAJE_POR_ESTADO[estado]);
    }
  }
  return err;
}

async function ejecutar<T>(fn: () => Promise<T>): Promise<T> {
  try {
    return await fn();
  } catch (err) {
    throw traducir(err);
  }
}

function escritura(actorId: string, ip: string | null) {
  return new sql.Request().input('actor_id', sql.UniqueIdentifier, actorId).input('ip_origen', sql.VarChar(45), ip);
}

export function leerOpcion(): Promise<OpcionActiva> {
  return ejecutar(async () => {
    const r = await new sql.Request().execute('dbo.sp_vx_opcion_captura_leer_v2');
    return r.recordset[0] as OpcionActiva;
  });
}

export function cambiarOpcion(actorId: string, opcion: Opcion, motivo: string, ip: string | null): Promise<OpcionActiva> {
  return ejecutar(async () => {
    const r = await escritura(actorId, ip)
      .input('opcion', sql.Char(1), opcion)
      .input('motivo', sql.NVarChar(300), motivo)
      .execute('dbo.sp_vx_opcion_captura_cambiar_v2');
    return r.recordset[0] as OpcionActiva;
  });
}

export function listarSondas(actorId: string): Promise<Sonda[]> {
  return ejecutar(async () => {
    const r = await new sql.Request()
      .input('actor_id', sql.UniqueIdentifier, actorId)
      .input('incluir_baja', sql.Bit, 1).execute('dbo.sp_vx_sondas_listar_v2');
    return r.recordset as Sonda[];
  });
}

export function registrarSonda(actorId: string, rom: string, alias: string | null, ip: string | null) {
  return ejecutar(async () => {
    const r = await escritura(actorId, ip)
      .input('rom', sql.VarChar(16), rom)
      .input('alias', sql.NVarChar(100), alias)
      .execute('dbo.sp_vx_sonda_registrar_v2');
    return r.recordset[0] as Record<string, unknown>;
  });
}

export function asignarSonda(
  actorId: string,
  rom: string,
  cero: string,
  motivo: string,
  confirmarTraslado: boolean,
  ip: string | null,
  funcion: string | null = null,
) {
  return ejecutar(async () => {
    const r = await escritura(actorId, ip)
      .input('rom', sql.VarChar(16), rom)
      .input('equipo_codigo', sql.VarChar(30), cero)
      .input('motivo', sql.NVarChar(300), motivo)
      .input('confirmar_traslado', sql.Bit, confirmarTraslado)
      .input('funcion_codigo', sql.VarChar(20), funcion)
      .execute('dbo.sp_vx_sonda_asignar_v2');
    return r.recordset[0] as Record<string, unknown>;
  });
}

export function desasignarSonda(actorId: string, rom: string, motivo: string, ip: string | null) {
  return ejecutar(async () => {
    const r = await escritura(actorId, ip)
      .input('rom', sql.VarChar(16), rom)
      .input('motivo', sql.NVarChar(300), motivo)
      .execute('dbo.sp_vx_sonda_desasignar_v2');
    return r.recordset[0] as Record<string, unknown>;
  });
}

export function bajaSonda(actorId: string, rom: string, motivo: string, ip: string | null) {
  return ejecutar(async () => {
    const r = await escritura(actorId, ip)
      .input('rom', sql.VarChar(16), rom)
      .input('motivo', sql.NVarChar(300), motivo)
      .execute('dbo.sp_vx_sonda_baja_v2');
    return r.recordset[0] as Record<string, unknown>;
  });
}

export function historialSonda(actorId: string, rom: string): Promise<Record<string, unknown>[]> {
  return ejecutar(async () => {
    const r = await new sql.Request()
      .input('actor_id', sql.UniqueIdentifier, actorId)
      .input('rom', sql.VarChar(16), rom).execute('dbo.sp_vx_sonda_historial_v2');
    return r.recordset as Record<string, unknown>[];
  });
}
