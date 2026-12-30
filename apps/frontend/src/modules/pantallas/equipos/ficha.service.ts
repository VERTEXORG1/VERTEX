import { cabeceraAuth } from '../../auth/auth.service';
import { API_URL, ErrorTemporal, errorDeRespuesta } from '../../../shared/api';
import type { PeriodoUtc } from '../../../contracts/momento';
import type { FichaEquipo } from '../../../contracts/fichaEquipo';

const NETWORK_ERROR = 'Sin conexión con el servidor';
const GENERIC_ERROR = 'No se pudo consultar la ficha del equipo';

/** GET /api/equipos/:cero/ficha[?desde=…&hasta=…]; sin período, sin parámetros */
export async function fetchFicha(cero: string, periodo: PeriodoUtc | null, signal?: AbortSignal): Promise<FichaEquipo> {
  const q = new URLSearchParams();
  if (periodo) {
    q.set('desde', periodo.desde);
    q.set('hasta', periodo.hasta);
  }
  const qs = q.toString();
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/equipos/${encodeURIComponent(cero)}/ficha${qs ? `?${qs}` : ''}`, { signal, headers: cabeceraAuth() });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const body = (await res.json().catch(() => null)) as (Partial<FichaEquipo> & { mensaje?: string; error?: string }) | null;
  if (!res.ok || !body) throw errorDeRespuesta(res.status, body?.mensaje || body?.error || GENERIC_ERROR);
  if (!body.cero) throw new Error(GENERIC_ERROR);
  const vacia = { frecuenciaHz: null, corrienteA: null, potenciaKw: null, temperaturaC: null, busDcV: null, energiaKwh: null, horasMarcha: null, ultimaLectura: null };
  return {
    cero: body.cero,
    motores: body.motores ?? [],
    baliza: body.baliza ?? null,
    lugar: { vigente: body.lugar?.vigente ?? null, historial: body.lugar?.historial ?? [] },
    puntoHistorial: body.puntoHistorial ?? [],
    senales: { ...vacia, ...(body.senales ?? {}) },
    ...(body.sondaHistorial ? { sondaHistorial: body.sondaHistorial } : {}),
    ...(body.ultimas ? { ultimas: body.ultimas } : {}),
    ...(body.seriesMotor ? { seriesMotor: body.seriesMotor } : {}),
    serie: body.serie ?? [],
    mantenimiento: { plan: body.mantenimiento?.plan ?? null, ultimaOrden: body.mantenimiento?.ultimaOrden ?? null, horasDesdeMant: body.mantenimiento?.horasDesdeMant ?? null, diasCiclo: body.mantenimiento?.diasCiclo ?? null },
    ultimaMarcha: body.ultimaMarcha ?? null,
    componentes: body.componentes ?? [],
  };
}
