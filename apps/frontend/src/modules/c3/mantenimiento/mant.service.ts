import { cabeceraAuth } from '../../auth/auth.service';
import { API_URL, ErrorTemporal, errorDeRespuesta } from '../../../shared/api';
import type { PeriodoUtc } from '../../../contracts/momento';
import type { RespuestaKpi, RespuestaMantenimiento } from '../../../contracts/mantenimiento';

const NETWORK_ERROR = 'Sin conexión con el servidor';

async function pedir<T>(url: string, generico: string, signal?: AbortSignal): Promise<T> {
  let res: Response;
  try {
    res = await fetch(url, { signal, headers: cabeceraAuth() });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const body = (await res.json().catch(() => null)) as (T & { mensaje?: string; error?: string }) | null;
  if (!res.ok || !body) throw errorDeRespuesta(res.status, body?.mensaje || body?.error || generico);
  return body;
}

/** GET /api/mantenimiento?desde&hasta; sin período, sin parámetros (corte = ahora) */
export async function fetchMantenimiento(periodo: PeriodoUtc | null, signal?: AbortSignal): Promise<RespuestaMantenimiento> {
  const q = new URLSearchParams();
  if (periodo) {
    q.set('desde', periodo.desde);
    q.set('hasta', periodo.hasta);
  }
  const qs = q.toString();
  const m = await pedir<Partial<RespuestaMantenimiento>>(`${API_URL}/api/mantenimiento${qs ? `?${qs}` : ''}`, 'No se pudo consultar el mantenimiento', signal);
  return {
    corte: m.corte ?? new Date().toISOString(),
    mesCerrado: !!m.mesCerrado,
    ceros: m.ceros ?? [],
    ordenes: (m.ordenes ?? []).map((o) => ({ ...o, hitos: o.hitos ?? { retiradoEn: null, llegadaLugarEn: null, lugar: null, esperaRepuestoMin: null, trabajoMin: null, regresoEn: null, prioridad: null } })),
    repuestos: m.repuestos ?? [],
    personal: m.personal ?? [],
  };
}

/** GET /api/mantenimiento/kpi?mes=AAAA-MM */
export async function fetchKpi(mes: string, signal?: AbortSignal): Promise<RespuestaKpi> {
  const k = await pedir<Partial<RespuestaKpi>>(`${API_URL}/api/mantenimiento/kpi?mes=${encodeURIComponent(mes)}`, 'No se pudo consultar la fiabilidad', signal);
  return { mes: k.mes ?? mes, planta: k.planta ?? { etiqueta: 'Planta', horasMarcha: null, fallas: null, mtbf: null, mttr: null, preventivoATiempo: null }, porLinea: k.porLinea ?? [], porCero: k.porCero ?? [] };
}
