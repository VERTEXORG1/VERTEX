import sql from 'mssql';
import { actualizarTramos } from './tramosEstado';

/*
 * Mantiene planta.ResumenDiarioEquipo y planta.ResumenDiarioCaja al día: Producción y Mantenimiento leen de ahí los días completos.
 * - Cada 5 min, antes del resumen, calcula los tramos de estado pendientes (tramosEstado.ts); VX_TRAMOS_ESTADO=0 apaga solo eso.
 * - Cada 5 min recalcula los últimos 3 días (hoy incluido) o, si el servidor estuvo parado, desde el último día calculado.
 * - A las 3 a. m. de Colombia compara los últimos 35 días con las lecturas y recalcula solo los que difieran (lecturas que llegaron
 *   días después: atraso_min admite hasta 22 días, o sesiones reasignadas a otro equipo).
 * Si falla, las pantallas leen esos días de las lecturas: el número no cambia, solo tarda más. VX_RESUMEN_DIARIO=0 apaga toda la tarea.
 */
const CADA_MS = 5 * 60_000;
const DIA_MS = 86_400_000;
const DIAS_RECIENTES = 3;
const DIAS_CONTROL = 35; // en tandas de 7: 35 de una vez pasan del límite de 30 s
const DIAS_TANDA = 7;
const DIAS_POR_LLAMADA = 3; // cada llamada queda muy por debajo del límite de 30 s
const HORA_CONTROL_UTC = 8;

const dia = (ms: number): string => new Date(ms).toISOString().slice(0, 10);
const msDia = (d: Date | string): number => Date.parse(`${(d instanceof Date ? d.toISOString() : d).slice(0, 10)}T00:00:00Z`);

async function recalcular(desde: number, hasta: number): Promise<void> {
  for (let d = desde; d <= hasta; d += DIAS_POR_LLAMADA * DIA_MS) {
    const rq = new sql.Request();
    rq.input('desde', sql.VarChar(10), dia(d));
    rq.input('hasta', sql.VarChar(10), dia(Math.min(hasta, d + (DIAS_POR_LLAMADA - 1) * DIA_MS)));
    rq.input('lote_dias', sql.Int, 1); // una transacción corta por día: no detiene a quien consulta
    await rq.execute('planta.recalcular_resumen_diario');
  }
}

/** Últimos días y, si hubo una parada, lo que falte desde el último día calculado */
export async function actualizarResumen(ahora: Date = new Date()): Promise<void> {
  const hoy = msDia(ahora);
  const r = await new sql.Request().query<{ ultimo: Date | null }>('SELECT MAX(fecha) AS ultimo FROM planta.ResumenDiarioEquipo');
  const recientes = hoy - (DIAS_RECIENTES - 1) * DIA_MS;
  const ultimo = r.recordset[0]?.ultimo;
  await recalcular(ultimo ? Math.min(msDia(ultimo), recientes) : recientes, hoy);
}

/** Compara los últimos 35 días con las lecturas y recalcula los distintos; devuelve los días corregidos */
export async function controlarResumen(ahora: Date = new Date()): Promise<string[]> {
  const ayer = msDia(ahora) - DIA_MS;
  const distintos = new Set<string>();
  for (let k = 0; k < DIAS_CONTROL; k += DIAS_TANDA) {
    const rq = new sql.Request();
    rq.input('dias', sql.Int, DIAS_TANDA);
    rq.input('hasta', sql.VarChar(10), dia(ayer - k * DIA_MS));
    const r = await rq.execute<{ fecha: Date }>('planta.controlar_resumen_diario');
    for (const f of r.recordset ?? []) distintos.add(dia(msDia(f.fecha)));
  }
  const dias = [...distintos].sort();
  for (const d of dias) await recalcular(msDia(d), msDia(d));
  return dias;
}

/** Tramos de estado antes del resumen; si fallan, el resumen se calcula igual */
async function ponerTramosAlDia(): Promise<void> {
  if (process.env.VX_TRAMOS_ESTADO === '0') return;
  try {
    const { fallos } = await actualizarTramos();
    if (fallos.length) console.warn(`Tramos de estado: ${fallos.length} equipos con fallo (${fallos.slice(0, 3).join('; ')})`);
  } catch (err) {
    console.warn(`Tramos de estado: actualización fallida (${err instanceof Error ? err.message : String(err)})`);
  }
}

export function iniciarResumenDiario(): NodeJS.Timeout | null {
  if (process.env.VX_RESUMEN_DIARIO === '0' || process.env.NODE_ENV === 'test' || process.env.VITEST) return null;
  let enMarcha = false;
  let controlado = '';
  const vuelta = async () => {
    if (enMarcha) return;
    enMarcha = true;
    try {
      await ponerTramosAlDia();
      const ahora = new Date();
      await actualizarResumen(ahora);
      if (ahora.getUTCHours() === HORA_CONTROL_UTC && controlado !== dia(ahora.getTime())) {
        const dias = await controlarResumen(ahora);
        controlado = dia(ahora.getTime());
        if (dias.length) console.log(`Resumen diario: días recalculados por el control: ${dias.join(', ')}`);
      }
    } catch (err) {
      console.warn(`Resumen diario: actualización fallida (${err instanceof Error ? err.message : String(err)})`);
    } finally {
      enMarcha = false;
    }
  };
  void vuelta();
  const t = setInterval(() => void vuelta(), CADA_MS);
  t.unref();
  return t;
}
