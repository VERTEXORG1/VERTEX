import { cabeceraAuth } from '../../auth/auth.service';
import { API_URL, ErrorTemporal, errorDeRespuesta } from '../../../shared/api';
import type { PeriodoUtc } from '../../../contracts/momento';
import type { DetalleLoteC3, RespuestaProduccionC3 } from '../../../contracts/produccion';

const NETWORK_ERROR = 'Sin conexión con el servidor';

/** GET /api/produccion/c3?desde&hasta[&lote]; sin período, sin fechas (mes del último lote); `lote` va junto con desde y hasta */
export async function fetchProduccionC3(periodo: PeriodoUtc | null, lote: number | null = null, signal?: AbortSignal): Promise<RespuestaProduccionC3> {
  const q = new URLSearchParams();
  if (periodo) {
    q.set('desde', periodo.desde);
    q.set('hasta', periodo.hasta);
  }
  if (lote != null) q.set('lote', String(lote));
  const qs = q.toString();
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/produccion/c3${qs ? `?${qs}` : ''}`, { signal, headers: cabeceraAuth() });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const b = (await res.json().catch(() => null)) as (Partial<RespuestaProduccionC3> & { mensaje?: string; error?: string }) | null;
  if (!res.ok || !b) throw errorDeRespuesta(res.status, b?.mensaje || b?.error || 'No se pudo consultar la producción');
  return {
    desde: b.desde ?? '',
    hasta: b.hasta ?? '',
    meses: b.meses ?? [],
    flujo: b.flujo ?? { filas: [], m2Total: null, kwhTotal: null, kwhPorM2Prom: null, mesCerrado: false },
    calendario: b.calendario ?? { mes: '', diasMes: 0, tramos: [] },
    lotes: b.lotes ?? [],
    programa: b.programa ?? null,
    modificaciones: b.modificaciones ?? [],
  };
}

/** GET /api/produccion/c3/lote/:id?desde&hasta */
export async function fetchLoteC3(id: number, periodo: PeriodoUtc | null, signal?: AbortSignal): Promise<DetalleLoteC3> {
  const q = new URLSearchParams();
  if (periodo) {
    q.set('desde', periodo.desde);
    q.set('hasta', periodo.hasta);
  }
  const qs = q.toString();
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/produccion/c3/lote/${encodeURIComponent(String(id))}${qs ? `?${qs}` : ''}`, { signal, headers: cabeceraAuth() });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const b = (await res.json().catch(() => null)) as (Partial<DetalleLoteC3> & { mensaje?: string; error?: string }) | null;
  if (!res.ok || !b || !b.lote) throw errorDeRespuesta(res.status, b?.mensaje || b?.error || 'No se pudo consultar el lote');
  return { lote: { ...b.lote, ceros: b.lote.ceros ?? [] }, tramos: b.tramos ?? [], ceros: b.ceros ?? [], dias: b.dias ?? [] };
}
