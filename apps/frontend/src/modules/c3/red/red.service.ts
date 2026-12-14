import { cabeceraAuth } from '../../auth/auth.service';
import { API_URL, ErrorTemporal, errorDeRespuesta } from '../../../shared/api';
import type { PeriodoUtc } from '../../../contracts/momento';
import type { RespuestaRedC3 } from '../../../contracts/red';

const NETWORK_ERROR = 'Sin conexión con el servidor';

/** GET /api/red/c3?desde&hasta; sin período, sin fechas (el backend usa el mes de la última lectura de nodos) */
export async function fetchRed(periodo: PeriodoUtc | null, signal?: AbortSignal): Promise<RespuestaRedC3> {
  const q = new URLSearchParams();
  if (periodo) {
    q.set('desde', periodo.desde);
    q.set('hasta', periodo.hasta);
  }
  const qs = q.toString();
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/red/c3${qs ? `?${qs}` : ''}`, { signal, headers: cabeceraAuth() });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const b = (await res.json().catch(() => null)) as (Partial<RespuestaRedC3> & { mensaje?: string; error?: string }) | null;
  if (!res.ok || !b) throw errorDeRespuesta(res.status, b?.mensaje || b?.error || 'No se pudo consultar la red');
  return {
    desde: b.desde ?? '',
    hasta: b.hasta ?? '',
    resumen: { nodos: b.resumen?.nodos ?? 0, conSenal: b.resumen?.conSenal ?? 0, debiles: b.resumen?.debiles ?? 0, sinSenal: b.resumen?.sinSenal ?? 0, ventanasHoyPct: b.resumen?.ventanasHoyPct ?? null },
    aps: (b.aps ?? []).map((a) => ({ ...a, lineas: a.lineas ?? [] })),
    nodos: b.nodos ?? [],
    receptores: b.receptores ?? [],
    interrupciones: b.interrupciones ?? [],
    dias7: b.dias7 ?? [],
    lineasApagadas: b.lineasApagadas ?? [],
  };
}
