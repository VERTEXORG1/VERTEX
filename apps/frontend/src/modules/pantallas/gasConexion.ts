/**
 * Conexión de la estación de GLP (iframe) con el servidor: la página pide y VERTEX pone la sesión.
 * El token no sale de aquí: ni en el objeto, ni en los errores, ni en la consola.
 */
import { cabeceraAuth } from '../auth/auth.service';
import { API_URL } from '../../shared/api';

const TOPE_MS = 20_000;
const ANOTABLES = ['lecturas', 'estados', 'descargues'];
/** Lista cerrada: método y ruta exacta, sin la consulta */
const RUTAS: Record<string, string[]> = {
  GET: ['situacion', ...ANOTABLES].map((r) => `/api/gas/${r}`),
  POST: ANOTABLES.flatMap((r) => [r, `${r}/corregir`, `${r}/anular`]).map((r) => `/api/gas/${r}`),
};

export interface ConexionGas {
  usuarioId: number;
  puedeEditar: boolean;
  pedir: (metodo: 'GET' | 'POST', ruta: string, cuerpo?: object) => Promise<{ estado: number; cuerpo: unknown }>;
}

declare global {
  interface Window {
    VERTEX_GLP?: ConexionGas;
  }
}

/** Pone `window.VERTEX_GLP`; devuelve cómo quitarla. La quitada deja de pedir aunque la página la conserve */
export function ponerConexionGas(usuarioId: number, puedeEditar: boolean): () => void {
  let cerrada = false;
  const conexion: ConexionGas = Object.freeze({
    usuarioId,
    puedeEditar,
    async pedir(metodo: 'GET' | 'POST', ruta: string, cuerpo?: object) {
      if (cerrada) throw new Error('La conexión ya se cerró');
      if (typeof ruta !== 'string' || /\.\.|\/\//.test(ruta) || !Object.hasOwn(RUTAS, metodo) || !RUTAS[metodo].includes(ruta.split('?')[0])) {
        throw new Error('Ruta no permitida');
      }
      if (metodo === 'POST' && !puedeEditar) throw new Error('Sin permiso para anotar');
      const control = new AbortController();
      const plazo = window.setTimeout(() => control.abort(), TOPE_MS);
      try {
        const res = await fetch(`${API_URL}${ruta}`, {
          method: metodo,
          signal: control.signal,
          headers: { 'Content-Type': 'application/json', ...cabeceraAuth() },
          body: metodo === 'POST' && cuerpo ? JSON.stringify(cuerpo) : undefined,
        });
        const datos: unknown = await res.json().catch(() => null);
        if (control.signal.aborted) throw new Error();
        return { estado: res.status, cuerpo: datos };
      } catch {
        throw new Error('Sin conexión con VERTEX');
      } finally {
        clearTimeout(plazo);
      }
    },
  });
  window.VERTEX_GLP = conexion;
  return () => {
    cerrada = true;
    if (window.VERTEX_GLP === conexion) delete window.VERTEX_GLP;
  };
}
