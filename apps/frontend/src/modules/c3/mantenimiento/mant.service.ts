import { cabeceraAuth } from '../../auth/auth.service';
import { API_URL, ErrorTemporal, errorDeRespuesta } from '../../../shared/api';
import type { PeriodoUtc } from '../../../contracts/momento';
import type { RespuestaCargaSap, RespuestaKpi, RespuestaMantenimiento, RespuestaTendencia } from '../../../contracts/mantenimiento';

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

const SIN_FILA = { etiqueta: '', horasMarcha: null, fallas: null, mtbf: null, mttr: null, preventivoATiempo: null };

/** GET /api/mantenimiento/kpi?desde&hasta[&causa] (hasta exclusivo) */
export async function fetchKpi(desde: string, hasta: string, causa: string | null, signal?: AbortSignal): Promise<RespuestaKpi> {
  const q = new URLSearchParams({ desde, hasta });
  if (causa) q.set('causa', causa);
  const k = await pedir<Partial<RespuestaKpi>>(`${API_URL}/api/mantenimiento/kpi?${q}`, 'No se pudo consultar la fiabilidad', signal);
  return { desde: k.desde ?? desde, hasta: k.hasta ?? hasta, causa: k.causa ?? null, planta: k.planta ?? { ...SIN_FILA, etiqueta: 'Planta' }, porLinea: k.porLinea ?? [], porCero: k.porCero ?? [], causas: k.causas ?? [] };
}

/** GET /api/mantenimiento/kpi/tendencia?hasta=AAAA-MM[&causa] */
export async function fetchTendencia(hasta: string, causa: string | null, signal?: AbortSignal): Promise<RespuestaTendencia> {
  const q = new URLSearchParams({ hasta });
  if (causa) q.set('causa', causa);
  const t = await pedir<Partial<RespuestaTendencia>>(`${API_URL}/api/mantenimiento/kpi/tendencia?${q}`, 'No se pudo consultar la tendencia', signal);
  return { meses: t.meses ?? [] };
}

const XLSX = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/** POST del Excel de SAP tal cual; confirmar 0 = vista previa, 1 = guardar */
export async function subirOrdenesSap(archivo: File, confirmar: 0 | 1): Promise<RespuestaCargaSap> {
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/mantenimiento/ordenes/sap?confirmar=${confirmar}`, { method: 'POST', headers: { ...cabeceraAuth(), 'Content-Type': XLSX }, body: archivo });
  } catch {
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const b = (await res.json().catch(() => null)) as (Partial<RespuestaCargaSap> & { mensaje?: string; error?: string }) | null;
  if (!res.ok || !b) throw errorDeRespuesta(res.status, b?.mensaje || b?.error || 'No se pudo leer el archivo');
  return { guardado: !!b.guardado, encontradas: b.encontradas ?? [], reconocidas: b.reconocidas ?? [], faltan: b.faltan ?? [], errores: b.errores ?? [], filas: b.filas ?? [], avisos: b.avisos ?? [] };
}

/** Descarga plantilla_ordenes_SAP.xlsx con la sesión (blob) */
export async function descargarPlantillaSap(): Promise<void> {
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/mantenimiento/ordenes/sap/plantilla`, { headers: cabeceraAuth() });
  } catch {
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  if (!res.ok) {
    const b = (await res.json().catch(() => null)) as { mensaje?: string; error?: string } | null;
    throw errorDeRespuesta(res.status, b?.mensaje || b?.error || 'No se pudo descargar la plantilla');
  }
  const url = URL.createObjectURL(await res.blob());
  const a = document.createElement('a');
  a.href = url;
  a.download = 'plantilla_ordenes_SAP.xlsx';
  a.click();
  URL.revokeObjectURL(url);
}

export interface RepNuevo { fila: number; codigo: string; nombre: string; precio: number; unidad?: string }
export interface RepCambiado { fila: number; codigo: string; nombre: string; precioActual: number; precioNuevo: number }
export interface RespuestaHojaRepuestos {
  nuevos: RepNuevo[];
  cambiados: RepCambiado[];
  iguales: number;
  errores: { fila: number; mensaje: string }[];
}

/** POST del Excel de repuestos tal cual: compara con el catálogo sin guardar nada */
export async function validarHojaRepuestos(archivo: File): Promise<RespuestaHojaRepuestos> {
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/mantenimiento/repuestos/hoja/validar`, { method: 'POST', headers: { ...cabeceraAuth(), 'Content-Type': XLSX }, body: archivo });
  } catch {
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const b = (await res.json().catch(() => null)) as (Partial<RespuestaHojaRepuestos> & { mensaje?: string; error?: string }) | null;
  if (!res.ok || !b) throw errorDeRespuesta(res.status, b?.mensaje || b?.error || 'No se pudo leer el archivo');
  return { nuevos: b.nuevos ?? [], cambiados: b.cambiados ?? [], iguales: b.iguales ?? 0, errores: b.errores ?? [] };
}

/** POST JSON con la clave del usuario; 401/403 = clave incorrecta (se puede reintentar) */
export async function guardarHojaRepuestos(password_actual: string, nuevos: RepNuevo[], cambiados: RepCambiado[]): Promise<{ creados: number; actualizados: number }> {
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/mantenimiento/repuestos/hoja`, {
      method: 'POST',
      headers: { ...cabeceraAuth(), 'Content-Type': 'application/json' },
      body: JSON.stringify({ password_actual, nuevos, cambiados }),
    });
  } catch {
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const b = (await res.json().catch(() => null)) as { creados?: number; actualizados?: number; mensaje?: string; error?: string } | null;
  if (res.status === 401 || res.status === 403) throw new Error(b?.mensaje || b?.error || 'Clave incorrecta');
  if (!res.ok || !b) throw errorDeRespuesta(res.status, b?.mensaje || b?.error || 'No se pudo guardar');
  return { creados: b.creados ?? 0, actualizados: b.actualizados ?? 0 };
}
