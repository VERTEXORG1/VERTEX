import { afterEach, describe, expect, it, vi } from 'vitest';
import { ponerConexionGas } from './gasConexion';

let quitar = () => {};
const responder = (status: number, json: () => Promise<unknown> = async () => ({ ok: 1 })) =>
  vi.fn(async (_url: string, _init?: RequestInit) => ({ status, json }) as Response);
const conectar = (puedeEditar = true) => {
  quitar = ponerConexionGas(7, puedeEditar);
  return window.VERTEX_GLP!;
};
afterEach(() => { quitar(); vi.useRealTimers(); vi.unstubAllGlobals(); });

describe('conexión de la estación de GLP', () => {
  it('pide las rutas permitidas, con la sesión y el cuerpo', async () => {
    const f = responder(201);
    vi.stubGlobal('fetch', f);
    const c = conectar();
    expect(await c.pedir('GET', '/api/gas/situacion?vista=1&conocido=2027-01-10T03:00:00.000Z')).toEqual({ estado: 201, cuerpo: { ok: 1 } });
    for (const r of ['lecturas', 'estados/corregir', 'descargues/anular']) await c.pedir('POST', `/api/gas/${r}`, { a: 1 });
    expect(f).toHaveBeenCalledTimes(4);
    const init = f.mock.calls[3][1]!;
    expect(init.body).toBe('{"a":1}');
    expect((init.headers as Record<string, string>).Authorization).toMatch(/^Bearer /);
    expect(c).toMatchObject({ usuarioId: 7, puedeEditar: true });
    expect(Object.keys(c).sort()).toEqual(['pedir', 'puedeEditar', 'usuarioId']);
  });

  it('rechaza lo que no está en la lista, sin llegar a la red', async () => {
    const f = responder(200);
    vi.stubGlobal('fetch', f);
    const c = conectar();
    const malas: [string, string][] = [
      ['GET', '/api/gas/pase'], ['POST', '/api/gas/situacion'], ['GET', '/api/gas/lecturas/corregir'], ['DELETE', '/api/gas/lecturas'],
      ['GET', '/api/gas/../auth/me'], ['GET', '/api/gas/lecturas?x=..'], ['GET', '//otro.test/api/gas/lecturas'],
      ['GET', 'https://otro.test/api/gas/lecturas'], ['GET', '/api/gas/lecturas/'], ['toString', '/api/gas/lecturas'],
    ];
    for (const [m, r] of malas) await expect(c.pedir(m as 'GET', r)).rejects.toThrow('Ruta no permitida');
    expect(f).not.toHaveBeenCalled();
  });

  it('un 4xx o 5xx resuelve, con cuerpo null si no es JSON', async () => {
    vi.stubGlobal('fetch', responder(409));
    expect(await conectar().pedir('POST', '/api/gas/lecturas', {})).toEqual({ estado: 409, cuerpo: { ok: 1 } });
    vi.stubGlobal('fetch', responder(502, async () => { throw new SyntaxError('html'); }));
    expect(await window.VERTEX_GLP!.pedir('GET', '/api/gas/estados')).toEqual({ estado: 502, cuerpo: null });
  });

  it('sin red rechaza sin repetir lo que dijo la red', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => { throw new TypeError('Bearer secreto'); }));
    await expect(conectar().pedir('GET', '/api/gas/estados')).rejects.toThrow(/^Sin conexión con VERTEX$/);
  });

  it('a los 20 s rechaza', async () => {
    vi.useFakeTimers();
    vi.stubGlobal('fetch', vi.fn((_u: string, init: RequestInit) => new Promise((_r, no) => init.signal!.addEventListener('abort', () => no(new Error('abort'))))));
    let fin = '';
    void conectar().pedir('GET', '/api/gas/estados').catch((e: Error) => { fin = e.message; });
    await vi.advanceTimersByTimeAsync(19_999);
    expect(fin).toBe('');
    await vi.advanceTimersByTimeAsync(1);
    expect(fin).toBe('Sin conexión con VERTEX');
  });

  it('sin permiso no anota, y al quitarla ya no pide', async () => {
    const f = responder(200);
    vi.stubGlobal('fetch', f);
    const c = conectar(false);
    await expect(c.pedir('POST', '/api/gas/lecturas', {})).rejects.toThrow('Sin permiso');
    await c.pedir('GET', '/api/gas/lecturas');
    quitar();
    expect(window.VERTEX_GLP).toBeUndefined();
    await expect(c.pedir('GET', '/api/gas/lecturas')).rejects.toThrow();
    expect(f).toHaveBeenCalledTimes(1);
  });
});
