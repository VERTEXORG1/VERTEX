import sql from 'mssql';
import { ejecutarSp } from '../admin-planta/admin-planta.db';

/*
 * "Cambió de estado" por toma y cortes de energía (F04, punto 2, V013).
 * Las reglas viven en los procedimientos; aquí solo se llaman.
 */

type Fila = Record<string, unknown>;

export const MOTIVOS = ['RETIRADO', 'SONDA_DANADA', 'MANTENIMIENTO', 'APAGADO', 'OTRO'] as const;
export type Motivo = (typeof MOTIVOS)[number];

/** Revisa todas las tomas (sp_vx_cambios_estado_detectar): avisos nuevos, cierres, reemplazos y cortes */
export async function detectar(): Promise<Fila | undefined> {
  return (await ejecutarSp('dbo.sp_vx_cambios_estado_detectar', [])).recordset[0];
}

/** Resumen, pendientes, historial y cortes */
export async function listar() {
  const { recordsets } = await ejecutarSp('dbo.sp_vx_cambios_estado_listar', []);
  const [resumen, pendientes, historial, cortes] = recordsets;
  const r = resumen?.[0] ?? {};
  return {
    pendientes_total: Number(r.pendientes ?? 0),
    referencia: r.referencia ?? null,
    clave_min: Number(r.clave_min ?? 30),
    pendientes: pendientes ?? [],
    historial: historial ?? [],
    cortes: cortes ?? [],
  };
}

export async function clasificar(actorId: string, cambioId: string, motivo: Motivo, nota: string | null, ip: string | null) {
  const r = await ejecutarSp('dbo.sp_vx_cambio_estado_clasificar', [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['cambio_id', sql.UniqueIdentifier, cambioId],
    ['motivo', sql.VarChar(15), motivo],
    ['nota', sql.NVarChar(500), nota],
    ['ip_origen', sql.VarChar(45), ip],
  ]);
  return r.recordset[0];
}

const CINCO_MIN = 5 * 60 * 1000;

/**
 * Temporizador del backend: revisa las tomas cada 5 min. Un fallo (sin base,
 * otra revisión en curso) solo se anota: la siguiente vuelta lo reintenta.
 */
export function iniciarDetector(intervaloMs = CINCO_MIN): NodeJS.Timeout {
  const vuelta = async () => {
    try {
      const r = await detectar();
      const nuevos = Number(r?.nuevos ?? 0) + Number(r?.reemplazos ?? 0) + Number(r?.cortes_nuevos ?? 0);
      if (nuevos > 0) console.log(`Cambios de estado: ${JSON.stringify(r)}`);
    } catch (err) {
      console.warn(`Cambios de estado: revisión fallida (${err instanceof Error ? err.message : String(err)})`);
    }
  };
  const t = setInterval(vuelta, intervaloMs);
  t.unref();
  return t;
}
