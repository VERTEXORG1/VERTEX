import { cabeceraAuth } from '../../auth/auth.service';
import { API_URL, ErrorTemporal, errorDeRespuesta } from '../../../shared/api';
import type { Ambito, Agregacion, ObjetosGraficas, SeriesGraficas, VariableId, VistaGuardada, VistaNueva } from '../../../contracts/graficas';

const NETWORK_ERROR = 'Sin conexión con el servidor';

async function pedir<T>(ruta: string, metodo: 'GET' | 'POST' | 'DELETE', cuerpo: object | null, signal: AbortSignal | undefined, falla: string): Promise<T> {
  let res: Response;
  try {
    res = await fetch(`${API_URL}${ruta}`, {
      method: metodo,
      signal,
      headers: { ...cabeceraAuth(), ...(cuerpo ? { 'Content-Type': 'application/json' } : {}) },
      body: cuerpo ? JSON.stringify(cuerpo) : undefined,
    });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const b = (await res.json().catch(() => null)) as (T & { mensaje?: string; error?: string }) | null;
  if (!res.ok || (b === null && res.status !== 204)) throw errorDeRespuesta(res.status, b?.mensaje || b?.error || falla);
  return b as T;
}

/** GET /api/graficas/objetos */
export async function fetchObjetos(signal?: AbortSignal): Promise<ObjetosGraficas> {
  const b = await pedir<Partial<ObjetosGraficas>>('/api/graficas/objetos', 'GET', null, signal, 'No se pudo consultar los objetos de las gráficas');
  const o = b.objetos ?? ({} as ObjetosGraficas['objetos']);
  return {
    mes: { desde: b.mes?.desde ?? '', hasta: b.mes?.hasta ?? '' },
    objetos: { C: o.C ?? [], K: o.K ?? [], L: o.L ?? [], P: o.P ?? [], T: o.T ?? [] },
  };
}

/** GET /api/graficas/series?amb&obj&vars&desde&hasta&agr */
export async function fetchSeries(p: { amb: Ambito; obj: string; vars: VariableId[]; desde: string; hasta: string; agr: Agregacion }, signal?: AbortSignal): Promise<SeriesGraficas> {
  const q = new URLSearchParams({ amb: p.amb, obj: p.obj, vars: p.vars.join(','), desde: p.desde, hasta: p.hasta, agr: p.agr });
  const b = await pedir<Partial<SeriesGraficas>>(`/api/graficas/series?${q.toString()}`, 'GET', null, signal, 'No se pudo consultar las series');
  return {
    amb: b.amb ?? p.amb,
    obj: b.obj ?? p.obj,
    agr: b.agr ?? p.agr,
    desde: b.desde ?? '',
    hasta: b.hasta ?? '',
    nota: b.nota ?? null,
    noAplican: b.noAplican ?? [],
    puntos: b.puntos ?? [],
    bandas: { lotes: b.bandas?.lotes ?? [], paros: b.bandas?.paros ?? [], cortes: b.bandas?.cortes ?? [] },
  };
}

/** GET /api/graficas/vistas */
export async function fetchVistas(signal?: AbortSignal): Promise<VistaGuardada[]> {
  const b = await pedir<VistaGuardada[]>('/api/graficas/vistas', 'GET', null, signal, 'No se pudo consultar las vistas guardadas');
  return Array.isArray(b) ? b : [];
}

/** POST /api/graficas/vistas (mismo nombre del usuario = reemplaza) */
export function guardarVista(v: VistaNueva): Promise<VistaGuardada> {
  return pedir<VistaGuardada>('/api/graficas/vistas', 'POST', v, undefined, 'No se pudo guardar la vista');
}

/** DELETE /api/graficas/vistas/:id */
export async function borrarVista(id: number): Promise<void> {
  await pedir<void>(`/api/graficas/vistas/${id}`, 'DELETE', null, undefined, 'No se pudo borrar la vista');
}
