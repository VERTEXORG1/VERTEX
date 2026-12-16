import { cabeceraAuth } from '../auth/auth.service';
import { API_URL, ErrorTemporal, errorDeRespuesta } from '../../shared/api';
import type { Momento, PeriodoUtc } from '../../contracts/momento';
import type { PeriodoCero } from '../../contracts/periodoCero';

const NETWORK_ERROR = 'Sin conexión con el servidor';
const GENERIC_ERROR = 'No se pudo consultar el período de la línea';

/** GET /api/periodo/momento?linea=…[&desde=…&hasta=…]; sin período = «ahora» (últimos 15 min) */
export async function fetchMomento(linea: number | string, periodo: PeriodoUtc | null, signal?: AbortSignal): Promise<Momento> {
  const q = new URLSearchParams({ linea: String(linea) });
  if (periodo) {
    q.set('desde', periodo.desde);
    q.set('hasta', periodo.hasta);
  }
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/periodo/momento?${q.toString()}`, { signal, headers: cabeceraAuth() });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const body = (await res.json().catch(() => null)) as (Partial<Momento> & { mensaje?: string; error?: string }) | null;
  if (!res.ok || !body) throw errorDeRespuesta(res.status, body?.mensaje || body?.error || GENERIC_ERROR);
  if (!body.linea || !Array.isArray(body.ceros) || !Array.isArray(body.cajas)) throw new Error(GENERIC_ERROR);
  return { periodo: body.periodo as Momento['periodo'], linea: body.linea, lote: body.lote ?? null, lotes: body.lotes ?? [], ceros: body.ceros, cajas: body.cajas };
}

/** Las líneas pedidas a la vez (Planta dibuja todas); una que falle queda fuera, y si fallan todas se propaga el error */
export async function fetchMomentos(lineas: number[], periodo: PeriodoUtc | null, signal?: AbortSignal): Promise<Record<number, Momento>> {
  const r = await Promise.allSettled(lineas.map((n) => fetchMomento(n, periodo, signal)));
  const out: Record<number, Momento> = {};
  r.forEach((x, i) => { if (x.status === 'fulfilled') out[lineas[i]] = x.value; });
  const fallo = r.find((x) => x.status === 'rejected') as PromiseRejectedResult | undefined;
  if (fallo && !Object.keys(out).length) throw fallo.reason;
  return out;
}

/** GET /api/periodo/cero?cero=…[&desde=…&hasta=…]: último día y línea donde trabajó el CERO, y su lugar en el período; null si el CERO no existe (404) */
export async function fetchPeriodoCero(cero: string, periodo: PeriodoUtc | null, signal?: AbortSignal): Promise<PeriodoCero | null> {
  const q = new URLSearchParams({ cero });
  if (periodo) {
    q.set('desde', periodo.desde);
    q.set('hasta', periodo.hasta);
  }
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/periodo/cero?${q.toString()}`, { signal, headers: cabeceraAuth() });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  if (res.status === 404) return null;
  const body = (await res.json().catch(() => null)) as (Partial<PeriodoCero> & { mensaje?: string; error?: string }) | null;
  if (!res.ok || !body) throw errorDeRespuesta(res.status, body?.mensaje || body?.error || 'No se pudo consultar el CERO');
  if (typeof body.cero !== 'string' || !('ultimo' in body) || !('enPeriodo' in body)) throw new Error('No se pudo consultar el CERO');
  return { cero: body.cero, ultimo: body.ultimo ?? null, enPeriodo: body.enPeriodo ?? null };
}
