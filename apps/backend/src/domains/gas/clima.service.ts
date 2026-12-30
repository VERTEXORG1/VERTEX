/*
 * Clima por hora de Cúcuta (Open-Meteo), con la misma petición que la página. No se envía ningún dato propio.
 * Columnas de gas.ClimaHoras ↔ serie del motor: { traido, horas: { ms: [aire, rocío, viento, sol, lluvia, presión] } }.
 */
import type { Clima } from './calculo.motor';
import * as repo from './calculo.repository';
import type { Fila } from './calculo.traductor';

const CAMPOS = ['temperature_2m', 'dew_point_2m', 'wind_speed_10m', 'shortwave_radiation', 'precipitation', 'surface_pressure'];
const COLUMNAS = ['aire_c', 'rocio_c', 'viento_ms', 'sol_wm2', 'lluvia_mm', 'presion_hpa'];
const DECIMALES = [1, 1, 2, 1, 2, 1];
export const FUENTE = `https://api.open-meteo.com/v1/forecast?latitude=7.89&longitude=-72.5&hourly=${CAMPOS.join(',')}&wind_speed_unit=ms&timeformat=unixtime&timezone=GMT&past_days=7&forecast_days=3`;

/** De la respuesta del servicio a filas; las horas incompletas no se guardan */
export function horasDeServicio(j: unknown): Fila[] {
  const h = (j as { hourly?: Record<string, unknown[]> }).hourly;
  const filas: Fila[] = [];
  (h?.time ?? []).forEach((t, i) => {
    const v = CAMPOS.map((c) => h![c]?.[i]);
    if (!v.every((x) => typeof x === 'number' && Number.isFinite(x))) return;
    filas.push({
      instante: new Date((t as number) * 1000).toISOString(),
      ...Object.fromEntries(COLUMNAS.map((c, k) => [c, Number((v[k] as number).toFixed(DECIMALES[k]))])),
    });
  });
  if (!filas.length) throw new Error('El servicio de clima no trajo datos');
  return filas;
}

export function serieDe(filas: Fila[]): Clima | null {
  const horas: Clima['horas'] = {};
  for (const f of filas) {
    if (COLUMNAS.some((c) => f[c] == null)) continue;
    horas[new Date(f.instante as string | Date).getTime()] = COLUMNAS.map((c) => Number(f[c]));
  }
  return Object.keys(horas).length ? { traido: Date.now(), horas } : null;
}

/** Trae y guarda. Si falla, se registra y el cálculo sigue con lo guardado. */
export async function traerClima(): Promise<void> {
  try {
    const r = await fetch(FUENTE, { signal: AbortSignal.timeout(15000) });
    if (!r.ok) throw new Error(`respuesta ${r.status}`);
    await repo.guardarClima(horasDeServicio(await r.json()));
  } catch (err) {
    console.error('Clima de GLP:', err instanceof Error ? err.message : err);
  }
}
