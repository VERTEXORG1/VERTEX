import { cabeceraAuth } from '../../auth/auth.service';
import { API_URL, ErrorTemporal, errorDeRespuesta } from '../../../shared/api';
import type { PeriodoUtc } from '../../../contracts/momento';
import type { GestionarCaso, RespuestaBandeja, RespuestaGestionar, SerieCaso } from '../../../contracts/bandeja';

const NETWORK_ERROR = 'Sin conexión con el servidor';

async function pedir<T>(url: string, generico: string, signal?: AbortSignal, cuerpo?: object): Promise<T> {
  let res: Response;
  try {
    res = await fetch(url, cuerpo
      ? { method: 'POST', signal, headers: { ...cabeceraAuth(), 'Content-Type': 'application/json' }, body: JSON.stringify(cuerpo) }
      : { signal, headers: cabeceraAuth() });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const body = (await res.json().catch(() => null)) as (T & { mensaje?: string; error?: string }) | null;
  if (!res.ok || !body) throw errorDeRespuesta(res.status, body?.mensaje || body?.error || generico);
  return body;
}

/** GET /api/bandeja?linea&cero&desde&hasta; sin período, sin desde/hasta (últimos 15 min) */
export async function fetchBandeja(linea: number | null, periodo: PeriodoUtc | null, signal?: AbortSignal, cero?: string | null): Promise<RespuestaBandeja> {
  const q = new URLSearchParams();
  if (linea) q.set('linea', String(linea));
  if (cero) q.set('cero', cero); // el backend hoy lo ignora; la vista filtra también en cliente
  if (periodo) {
    q.set('desde', periodo.desde);
    q.set('hasta', periodo.hasta);
  }
  const qs = q.toString();
  const b = await pedir<Partial<RespuestaBandeja>>(`${API_URL}/api/bandeja${qs ? `?${qs}` : ''}`, 'No se pudo consultar la bandeja', signal);
  return {
    periodo: b.periodo ?? { desde: null, hasta: null },
    causas: b.causas ?? [],
    casos: (b.casos ?? []).map((c) => ({ ...c, costo: c.costo ?? { m2Perdidos: null, precioM2: null, total: null } })),
    pareto: b.pareto ?? [],
    verCostos: b.verCostos === true,
  };
}

/** GET /api/bandeja/caso/:id/serie */
export async function fetchSerieCaso(id: string, signal?: AbortSignal): Promise<SerieCaso> {
  const s = await pedir<SerieCaso>(`${API_URL}/api/bandeja/caso/${encodeURIComponent(id)}/serie`, 'No se pudo consultar la gráfica del caso', signal);
  return { ...s, puntos: s.puntos ?? [], umbral: s.umbral ?? null, marca: s.marca ?? null };
}

/** POST /api/bandeja/caso/:id/gestionar: anota causa, descarta, crea revisión o mueve el caso */
export function gestionarCaso(id: string, cuerpo: GestionarCaso): Promise<RespuestaGestionar> {
  return pedir<RespuestaGestionar>(`${API_URL}/api/bandeja/caso/${encodeURIComponent(id)}/gestionar`, 'No se pudo guardar el caso', undefined, cuerpo);
}
