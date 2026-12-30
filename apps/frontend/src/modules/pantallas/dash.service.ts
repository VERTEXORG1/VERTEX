import { cabeceraAuth } from '../auth/auth.service';
import { API_URL, ErrorTemporal, errorDeRespuesta } from '../../shared/api';
import type { ResumenRespuesta, SeriesRespuesta, VariableSerie } from '../../contracts/series';

const NETWORK_ERROR = 'Sin conexión con el servidor';

/** Rango de respaldo de SeleccionProvider; la página entra con el último mes con datos (`ultimoMes`) */
export const DESDE_INICIAL = '2026-07-01';
export const HASTA_INICIAL = '2026-07-31';

const MS_DIA = 86_400_000;

/** Día de Colombia (AAAA-MM-DD) → inicio de ese día en UTC (UTC−5: las 05:00Z) */
export function inicioDiaUtc(dia: string): string {
  return `${dia}T05:00:00Z`;
}

/** «Hasta» del usuario (día inclusivo) → instante exclusivo: las 05:00Z del día siguiente */
export function finExclusivoUtc(dia: string): string {
  const [a, m, d] = dia.split('-').map(Number);
  const sig = new Date(Date.UTC(a, m - 1, d) + MS_DIA);
  return `${sig.toISOString().slice(0, 10)}T05:00:00Z`;
}

const fmtDia = new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Bogota', year: 'numeric', month: '2-digit', day: '2-digit' });
/** Día de Colombia (AAAA-MM-DD) de un instante UTC */
export function diaColombia(iso: string): string {
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? '' : fmtDia.format(d);
}

/** Último mes con datos, del día 1 al último día con lecturas. Una lectura justo a medianoche cierra el día anterior */
export function ultimoMes(ultimaLectura: string): { desde: string; hasta: string } {
  const hasta = diaColombia(new Date(new Date(ultimaLectura).getTime() - 60_000).toISOString());
  return { desde: `${hasta.slice(0, 7)}-01`, hasta };
}

/** Suma `n` días a un día AAAA-MM-DD */
export function sumarDias(dia: string, n: number): string {
  const [a, m, d] = dia.split('-').map(Number);
  return new Date(Date.UTC(a, m - 1, d) + n * MS_DIA).toISOString().slice(0, 10);
}

const fmtHM = new Intl.DateTimeFormat('es-CO', { timeZone: 'America/Bogota', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' });
/** HH:MM de Colombia de un instante */
export function horaColombia(d: Date | string): string {
  const x = typeof d === 'string' ? new Date(d) : d;
  return Number.isNaN(x.getTime()) ? '—' : fmtHM.format(x);
}

async function pedir<T>(ruta: string, params: Record<string, string | undefined>, signal?: AbortSignal): Promise<T> {
  const q = new URLSearchParams();
  Object.entries(params).forEach(([k, v]) => v !== undefined && q.set(k, v));
  let res: Response;
  try {
    res = await fetch(`${API_URL}${ruta}?${q.toString()}`, { signal, headers: cabeceraAuth() });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const body = (await res.json().catch(() => null)) as (T & { mensaje?: string; error?: string }) | null;
  if (!res.ok || !body) throw errorDeRespuesta(res.status, body?.mensaje || body?.error || 'No se pudo consultar el servidor');
  return body;
}

export function fetchSeries(
  p: { cero: string; desde: string; hasta: string; variable: VariableSerie; punto?: number | null /* = inversor_num */ },
  signal?: AbortSignal,
): Promise<SeriesRespuesta> {
  return pedir<SeriesRespuesta>(
    '/api/series',
    { cero: p.cero, desde: inicioDiaUtc(p.desde), hasta: finExclusivoUtc(p.hasta), var: p.variable, inversor_num: p.punto ? String(p.punto) : undefined },
    signal,
  );
}

export function fetchResumen(p: { cero: string; desde: string; hasta: string }, signal?: AbortSignal): Promise<ResumenRespuesta> {
  return pedir<ResumenRespuesta>('/api/dashboard/resumen', { cero: p.cero, desde: inicioDiaUtc(p.desde), hasta: finExclusivoUtc(p.hasta) }, signal);
}
