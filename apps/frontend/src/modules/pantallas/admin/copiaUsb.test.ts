import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

const bajar = vi.hoisted(() => vi.fn());
const registrar = vi.hoisted(() => vi.fn());
vi.mock('./pantallaAdmin.service', () => ({ bajarArchivoCierre: bajar, registrarCopia: registrar }));

import { copiarAUsb } from './copiaUsb';
import type { ArchivoCierre } from './pantallaAdmin.service';

const bytes = (t: string) => new TextEncoder().encode(t).buffer as ArrayBuffer;
const sha = async (t: string) =>
  [...new Uint8Array(await crypto.subtle.digest('SHA-256', new Uint8Array(bytes(t))))].map((b) => b.toString(16).padStart(2, '0')).join('');
const texto = (b: ArrayBuffer) => new TextDecoder().decode(new Uint8Array(b));
const conHuella = (id: number, huellaHex: string | null) => ({ archivoId: id, nombreArchivo: `linea${id}`, huellaHex }) as ArchivoCierre;
const arch = async (id: number, contenido: string) => conHuella(id, (await sha(contenido)).toUpperCase());

interface Simulada {
  name: string;
  archivos: Map<string, string>;
  hijas: Map<string, Simulada>;
  escrituras: string[];
  getDirectoryHandle(n: string): Promise<Simulada>;
  getFileHandle(n: string, o?: { create?: boolean }): Promise<unknown>;
}
/** Carpeta simulada en memoria; `alGuardar` permite dañar lo escrito */
function carpeta(name: string, alGuardar: (t: string) => string = (t) => t): Simulada {
  const archivos = new Map<string, string>();
  const hijas = new Map<string, Simulada>();
  const escrituras: string[] = [];
  const manejar = (n: string) => ({
    getFile: async () => ({ arrayBuffer: async () => bytes(archivos.get(n) ?? '') }),
    createWritable: async () => {
      let nuevo = '';
      return {
        write: async (d: ArrayBuffer) => { nuevo = texto(d); },
        close: async () => { escrituras.push(n); archivos.set(n, alGuardar(nuevo)); },
        abort: async () => {},
      };
    },
  });
  return {
    name, archivos, hijas, escrituras,
    getDirectoryHandle: async (n: string) => {
      if (!hijas.has(n)) hijas.set(n, carpeta(n, alGuardar));
      return hijas.get(n)!;
    },
    getFileHandle: async (n: string, o?: { create?: boolean }) => {
      if (!archivos.has(n) && !o?.create) throw new DOMException('no está', 'NotFoundError');
      return manejar(n);
    },
  };
}
const elegir = (dir: unknown) => vi.stubGlobal('showDirectoryPicker', vi.fn(async () => dir));
const contenidos: Record<number, string> = { 1: 'uno', 2: 'dos' };

beforeEach(() => {
  bajar.mockImplementation(async (_mes: string, id: number) => ({ arrayBuffer: async () => bytes(contenidos[id]) }));
  registrar.mockResolvedValue({});
});
afterEach(() => {
  vi.unstubAllGlobals();
  bajar.mockReset();
  registrar.mockReset();
});

describe('copiarAUsb', () => {
  it('éxito: crea VERTEX_cierres/AAAA-MM, avisa el avance y registra', async () => {
    const usb = carpeta('USB');
    elegir(usb);
    const avance = vi.fn();
    await expect(copiarAUsb('2026-07', [await arch(1, 'uno'), await arch(2, 'dos')], avance)).resolves.toBe(true);
    const mes = usb.hijas.get('VERTEX_cierres')!.hijas.get('2026-07')!;
    expect([...mes.archivos]).toEqual([['linea1', 'uno'], ['linea2', 'dos']]);
    expect(avance.mock.calls).toEqual([[1, 2], [2, 2]]);
    expect(registrar).toHaveBeenCalledWith('2026-07', 'USB');
  });

  it('si se elige VERTEX_cierres no anida otra', async () => {
    const usb = carpeta('VERTEX_cierres');
    elegir(usb);
    await copiarAUsb('2026-07', [await arch(1, 'uno')]);
    expect([...usb.hijas.keys()]).toEqual(['2026-07']);
  });

  it('huella descargada distinta: no escribe ni registra', async () => {
    const usb = carpeta('VERTEX_cierres');
    elegir(usb);
    await expect(copiarAUsb('2026-07', [conHuella(1, await sha('otra'))])).rejects.toThrow('descargado no coincide');
    expect(usb.hijas.get('2026-07')!.archivos.size).toBe(0);
    expect(registrar).not.toHaveBeenCalled();
  });

  it('huella releída distinta: no registra', async () => {
    elegir(carpeta('USB', (t) => `${t}!`));
    await expect(copiarAUsb('2026-07', [await arch(1, 'uno')])).rejects.toThrow('en la USB no coincide');
    expect(registrar).not.toHaveBeenCalled();
  });

  it('existente correcto no se descarga; existente distinto se reemplaza', async () => {
    const usb = carpeta('VERTEX_cierres');
    const mes = await usb.getDirectoryHandle('2026-07');
    mes.archivos.set('linea1', 'uno').set('linea2', 'viejo').set('ajeno', 'x');
    elegir(usb);
    await copiarAUsb('2026-07', [await arch(1, 'uno'), await arch(2, 'dos')]);
    expect(bajar).toHaveBeenCalledTimes(1);
    expect(mes.escrituras).toEqual(['linea2']);
    expect(mes.archivos.get('linea2')).toBe('dos');
    expect(mes.archivos.get('ajeno')).toBe('x');
    expect(registrar).toHaveBeenCalledTimes(1);
  });

  it('cancelación: devuelve false sin error ni registro', async () => {
    vi.stubGlobal('showDirectoryPicker', vi.fn(async () => { throw new DOMException('cancelado', 'AbortError'); }));
    await expect(copiarAUsb('2026-07', [await arch(1, 'uno')])).resolves.toBe(false);
    expect(registrar).not.toHaveBeenCalled();
  });

  it('navegador sin soporte', async () => {
    await expect(copiarAUsb('2026-07', [await arch(1, 'uno')])).rejects.toThrow('Chrome o Edge');
    expect(registrar).not.toHaveBeenCalled();
  });

  it('lista vacía o archivo sin huella: error y no registra', async () => {
    elegir(carpeta('USB'));
    await expect(copiarAUsb('2026-07', [])).rejects.toThrow('no tiene archivos');
    await expect(copiarAUsb('2026-07', [conHuella(1, null)])).rejects.toThrow('no tiene huella');
    expect(registrar).not.toHaveBeenCalled();
  });
});
