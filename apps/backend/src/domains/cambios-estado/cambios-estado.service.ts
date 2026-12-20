import sql from 'mssql';
import { ejecutarSp } from '../admin-planta/admin-planta.db';

/*
 * "Cambió de estado" por punto y cortes de energía (F04, punto 2, V013).
 * Las reglas viven en los procedimientos; aquí solo se llaman.
 */

type Fila = Record<string, unknown>;

export const MOTIVOS = ['RETIRADO', 'SONDA_DANADA', 'MANTENIMIENTO', 'APAGADO', 'OTRO'] as const;
export type Motivo = (typeof MOTIVOS)[number];

/** Revisa todos los puntos (bandeja.detectar_cambios_estado): avisos nuevos, cierres, reemplazos y cortes */
export async function detectar(): Promise<Fila | undefined> {
  return (await ejecutarSp('bandeja.detectar_cambios_estado', [])).recordset[0];
}

/** Resumen, pendientes, historial y cortes */
export async function listar() {
  const { recordsets } = await ejecutarSp('bandeja.listar_consola_bandeja', []);
  const [resumen, pendientes, historial, cortes, interrupciones] = recordsets;
  const r = resumen?.[0] ?? {};
  return {
    pendientes_total: Number(r.pendientes ?? 0),
    referencia: r.referencia ?? null,
    clave_min: Number(r.clave_min ?? 30),
    pendientes: pendientes ?? [],
    historial: historial ?? [],
    cortes: cortes ?? [],
    interrupciones: interrupciones ?? [],
  };
}

export async function clasificar(actorId: string, cambioNum: number, motivo: Motivo, nota: string | null, ip: string | null) {
  const r = await ejecutarSp('bandeja.clasificar_cambio_estado', [
    ['actor_id', sql.UniqueIdentifier, actorId],
    ['cambio_num', sql.Int, cambioNum],
    ['motivo', sql.VarChar(15), motivo],
    ['nota', sql.NVarChar(500), nota],
    ['ip_origen', sql.VarChar(45), ip],
  ]);
  return r.recordset[0];
}

/**
 * Vuelta periódica (F07 · S2): sesiones de marcha → cambios de estado (que ya llama a
 * red.detectar_interrupciones, V022) → paros propuestos. Cada paso sigue aunque el
 * anterior falle; los fallos se devuelven para anotarlos.
 */
export async function revisarTodo() {
  const pasos: [string, () => Promise<Fila | undefined>][] = [
    ['sesiones', async () => (await ejecutarSp('bandeja.actualizar_sesiones_marcha', [])).recordset[0]],
    ['cambios', detectar],
    ['paros', async () => (await ejecutarSp('bandeja.detectar_paros_y_advertencias', [])).recordset[0]],
  ];
  const salida: Record<string, Fila | undefined> = {};
  const fallos: string[] = [];
  for (const [nombre, paso] of pasos) {
    try {
      salida[nombre] = await paso();
    } catch (err) {
      fallos.push(`${nombre}: ${err instanceof Error ? err.message : String(err)}`);
    }
  }
  return { sesiones: salida.sesiones, cambios: salida.cambios, paros: salida.paros, fallos };
}

const CINCO_MIN = 5 * 60 * 1000;

/**
 * Temporizador del backend: revisa los puntos cada 5 min. Un fallo (sin base,
 * otra revisión en curso) solo se anota: la siguiente vuelta lo reintenta.
 */
export function iniciarDetector(intervaloMs = CINCO_MIN): NodeJS.Timeout {
  const vuelta = async () => {
    try {
      const { cambios: r, sesiones, paros, fallos } = await revisarTodo();
      const nuevos = Number(r?.nuevos ?? 0) + Number(r?.reemplazos ?? 0) + Number(r?.cortes_nuevos ?? 0);
      if (nuevos > 0) console.log(`Cambios de estado: ${JSON.stringify(r)}`);
      if (Number(sesiones?.huerfanas_nuevas ?? 0) > 0 || Number(paros?.paros_nuevos ?? 0) > 0)
        console.log(`Sesiones y paros: ${JSON.stringify({ sesiones, paros })}`);
      for (const f of fallos) console.warn(`Revisión periódica: ${f}`);
    } catch (err) {
      console.warn(`Cambios de estado: revisión fallida (${err instanceof Error ? err.message : String(err)})`);
    }
  };
  const t = setInterval(vuelta, intervaloMs);
  t.unref();
  return t;
}
