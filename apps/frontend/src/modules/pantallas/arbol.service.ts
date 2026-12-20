import { cabeceraAuth } from '../auth/auth.service';
import { API_URL, ErrorTemporal, errorDeRespuesta } from '../../shared/api';
import { publicarMotores } from './motores';
import type { ArbolData } from '../../contracts/arbol';
import { MODO_PUNTOS } from './arbol.constantes';

const NETWORK_ERROR = 'Sin conexión con el servidor';
const GENERIC_ERROR = 'No se pudo consultar el árbol de la planta';

/** GET /api/arbol?desde&hasta&modo: el árbol único de la pantalla principal (líneas, tramos, CEROS y bancos). `modo=periodo` solo con `desde` */
export async function fetchArbol(signal?: AbortSignal, hasta?: string | null, desde?: string | null): Promise<ArbolData> {
  let res: Response;
  const q: string[] = [];
  if (desde) q.push(`desde=${encodeURIComponent(desde)}`);
  if (hasta) q.push(`hasta=${encodeURIComponent(hasta)}`);
  if (desde && MODO_PUNTOS === 'periodo') q.push('modo=periodo');
  try {
    res = await fetch(`${API_URL}/api/arbol${q.length ? `?${q.join('&')}` : ''}`, { signal, headers: cabeceraAuth() });
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') throw err;
    throw new ErrorTemporal(NETWORK_ERROR);
  }
  const body = (await res.json().catch(() => null)) as (Partial<ArbolData> & { mensaje?: string; error?: string }) | null;
  if (!res.ok || !body) throw errorDeRespuesta(res.status, body?.mensaje || body?.error || GENERIC_ERROR);
  if (!Array.isArray(body.lineas) || !Array.isArray(body.fuera)) throw new Error(GENERIC_ERROR);
  const arbol: ArbolData = { actualizado: typeof body.actualizado === 'string' ? body.actualizado : '', lineas: body.lineas, fuera: body.fuera, datosHasta: body.datosHasta ?? null };
  publicarMotores(arbol); // marca 1M / 2M de todas las pestañas
  return arbol;
}
