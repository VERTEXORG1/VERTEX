import { cabeceraAuth } from '../auth/auth.service';
import { API_URL, ErrorTemporal, errorDeRespuesta } from '../../shared/api';

export interface EquipoInfo {
  codigo: string;
  nombre: string;
  area: string;
}

const NETWORK_ERROR = 'Sin conexión con el servidor';
const GENERIC_ERROR = 'No se pudo consultar el equipo';

/**
 * GET /api/equipos/:codigo. Resolves with the equipment when the backend
 * finds it; rejects with the backend's `mensaje` (404 / 503 / 500) or a
 * network error message. An aborted request rejects with an AbortError.
 */
export async function fetchEquipo(codigo: string, signal?: AbortSignal): Promise<EquipoInfo> {
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/equipos/${encodeURIComponent(codigo)}`, { signal, headers: cabeceraAuth() });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }

  const body = (await res.json().catch(() => null)) as
    | ({ encontrado?: boolean; mensaje?: string; error?: string } & Partial<EquipoInfo>)
    | null;

  if (res.ok && body?.encontrado && body.codigo && body.nombre) {
    return { codigo: body.codigo, nombre: body.nombre, area: body.area ?? '' };
  }
  throw errorDeRespuesta(res.status, body?.mensaje || body?.error || GENERIC_ERROR);
}

/** A CERO of the dashboard tree and where it is connected today */
export interface EquipoArbol {
  codigo: string;
  nombre: string;
  /** Plant line 1..6 (null: in no outlet → "Disponibles") */
  /** v2: código del sistema (antes `linea` número); null = sin conectar */
  sistema: string | null;
  caja: string | null;
  punto: number | null;
  /** true: in no outlet ("Disponibles", the mechanics' bench) */
  disponible?: boolean;
  /**
   * Estado actual del motor (punto verde / gris / rojo del árbol). PENDIENTE en el backend
   * (02/12/2026): planta.listar_ceros aún no lo devuelve; se calcula con la sonda de temperatura
   * (la misma regla de estado_actual de planta.resumen_estados). Mientras no llegue, el punto queda hueco.
   */
  estado?: 'ENCENDIDO' | 'APAGADO' | 'EVENTO' | 'MANTENIMIENTO' | null;
}

/**
 * GET /api/equipos: the CEROS with readings and their current line, box and
 * outlet. Rejects like fetchEquipo (backend `mensaje` or network error).
 */
export async function fetchEquipos(signal?: AbortSignal): Promise<EquipoArbol[]> {
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/equipos`, { signal, headers: cabeceraAuth() });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const body = (await res.json().catch(() => null)) as { equipos?: EquipoArbol[]; mensaje?: string; error?: string } | null;
  if (res.ok && Array.isArray(body?.equipos)) return body.equipos;
  throw errorDeRespuesta(res.status, body?.mensaje || body?.error || 'No se pudo cargar la lista de equipos');
}
