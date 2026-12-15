import { cabeceraAuth } from '../../auth/auth.service';
import { API_URL, ErrorTemporal, errorDeRespuesta } from '../../../shared/api';
import type { PeriodoUtc } from '../../../contracts/momento';
import type { RespuestaEnergiaC3 } from '../../../contracts/energia';

const NETWORK_ERROR = 'Sin conexión con el servidor';

/** GET /api/energia/c3?desde&hasta[&lote] (con lote lleva también desde/hasta: el backend recorta el lote al período); sin período, sin fechas (el backend usa el mes del último lote) */
export async function fetchEnergia(periodo: PeriodoUtc | null, lote: number | null, signal?: AbortSignal): Promise<RespuestaEnergiaC3> {
  const q = new URLSearchParams();
  if (periodo) {
    q.set('desde', periodo.desde);
    q.set('hasta', periodo.hasta);
  }
  if (lote != null) q.set('lote', String(lote));
  const qs = q.toString();
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/energia/c3${qs ? `?${qs}` : ''}`, { signal, headers: cabeceraAuth() });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const b = (await res.json().catch(() => null)) as (Partial<RespuestaEnergiaC3> & { mensaje?: string; error?: string }) | null;
  if (!res.ok || !b) throw errorDeRespuesta(res.status, b?.mensaje || b?.error || 'No se pudo consultar la energía');
  return {
    desde: b.desde ?? '',
    hasta: b.hasta ?? '',
    modo: b.modo ?? 'mes',
    loteId: b.loteId ?? null,
    soloLinea: b.soloLinea ?? null,
    verCostos: !!b.verCostos,
    tarifaVigente: b.tarifaVigente ?? null,
    flujo: { totalKwh: b.flujo?.totalKwh ?? null, horasPeriodo: b.flujo?.horasPeriodo ?? null, lineas: b.flujo?.lineas ?? [], ceros: b.flujo?.ceros ?? [] },
    lotes: (b.lotes ?? []).map((l) => ({ ...l, kwhPeriodo: l.kwhPeriodo ?? null })),
    sinLote: (b.sinLote ?? []).map((x) => ({ linea: x.linea, kwh: x.kwh ?? null })),
    medidores: (b.medidores ?? []).map((m) => ({ ...m, lecturas: m.lecturas ?? [] })),
    precios: { tarifas: b.precios?.tarifas ?? [], productos: b.precios?.productos ?? [] },
    oportunidad: b.oportunidad ?? [],
    informe: b.informe ?? [],
    equipos: (b.equipos ?? []).map((q) => ({ ...q, horas: q.horas ?? null, porLinea: q.porLinea ?? [] })),
  };
}
