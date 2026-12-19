import { afterEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, fireEvent, render, waitFor } from '@testing-library/react';
import { useLayoutEffect } from 'react';
import type { NodoRed, RespuestaRed } from '../../../contracts/red';
import { PantallaRed } from '../PantallaRed';
import { leerNodo } from '../CajaNodo';
import { FranjaProvider, RanuraFranja } from '../franja';
import { SeleccionProvider, useSeleccion } from '../seleccion';
import type { Seleccion } from '../seleccion';

vi.mock('./red.service', () => ({ fetchRed: vi.fn() }));
import { fetchRed } from './red.service';

afterEach(() => { cleanup(); vi.clearAllMocks(); });

const nodo = (linea: number, pos: number): NodoRed => ({
  nodoNum: (linea - 1) * 10 + pos, nombre: `ND-${(linea - 1) * 10 + pos}`, tipo: 'CAJA', linea, caja: `L${linea}-C${String(pos).padStart(2, '0')}`, cajaPosicion: pos, ap: 'AP-1',
  rssiAhora: -60, ultimaLectura: '2026-12-04T14:55:00Z', estado: 'ok', cola: null, rssiProm: -62, rssiMin: -70, ventanasBajo: 0, ventanasRecibidas: 280, ventanasEsperadas: 288, reconexiones: 0, reinicios: 0,
});
const NODOS = [1, 2, 3, 4, 5, 6].flatMap((l) => Array.from({ length: 10 }, (_, i) => nodo(l, i + 1)));
const DATOS: RespuestaRed = {
  desde: '2026-12-01T05:00:00Z', hasta: '2026-12-04T15:00:00Z',
  resumen: { nodos: 60, conSenal: 60, debiles: 0, sinSenal: 0, ventanasHoyPct: 97.5 },
  aps: [{ nombre: 'AP-1', bssid: 'aa', lado: null, lineas: [1, 2, 6] }, { nombre: 'AP-2', bssid: 'bb', lado: null, lineas: [3, 4, 5] }],
  nodos: NODOS, receptores: [], interrupciones: [], dias7: ['2026-11-28', '2026-11-29', '2026-11-30', '2026-12-01', '2026-12-02', '2026-12-03', '2026-12-04'],
};

let ctx: ReturnType<typeof useSeleccion>;
function Prep() {
  const c = useSeleccion();
  ctx = c;
  useLayoutEffect(() => c.cambiarPestana(false), []); // eslint-disable-line react-hooks/exhaustive-deps
  return null;
}
async function montar(inicial: Seleccion = { linea: null, banco: null, cero: null, tramo: null }) {
  vi.mocked(fetchRed).mockResolvedValue(DATOS);
  const r = render(<FranjaProvider><RanuraFranja /><SeleccionProvider inicial={inicial}><Prep /><PantallaRed /></SeleccionProvider></FranjaProvider>);
  await waitFor(() => expect(r.container.querySelector('g.tm')).not.toBeNull());
  const input = () => r.container.querySelector('.rdNodo input') as HTMLInputElement;
  const escribir = (v: string) => fireEvent.change(input(), { target: { value: v } });
  const foco = () => r.container.querySelector('rect[data-foco]')?.getAttribute('data-foco') ?? null;
  return { ...r, input, escribir, foco };
}
const L = (n: number): Seleccion => ({ linea: n, banco: null, cero: null, tramo: null });

describe('leerNodo', () => {
  it('reglas de escritura', () => {
    expect(leerNodo('0', 6).tipo).toBe('espera');
    expect(leerNodo('1', 6)).toMatchObject({ tipo: 'ok', pos: 1 });
    expect(leerNodo('10', 6)).toMatchObject({ tipo: 'ok', pos: 10 });
    expect(leerNodo('60', null).tipo).toBe('espera');
    expect(leerNodo('l6c08', null)).toMatchObject({ tipo: 'ok', linea: 6, pos: 8 });
  });
});

describe('Cajetilla del nodo en la franja de Red', () => {
  it('los 60 códigos, uno por uno, desde su línea', async () => {
    for (let l = 1; l <= 6; l++) {
      const m = await montar(L(l));
      expect(m.container.querySelector('.rdPre')!.textContent).toBe(`L${l}-C`);
      for (let p = 1; p <= 10; p++) {
        m.escribir('');
        if (p === 10) { m.escribir('1'); m.escribir('10'); } else m.escribir(String(p));
        expect(m.foco(), `L${l}-C${p}`).toBe(String((l - 1) * 10 + p));
      }
      m.escribir('08');
      expect(m.foco()).toBe(String((l - 1) * 10 + 8));
      cleanup();
    }
  }, 60000);

  it('desde «Todas las líneas»: 608, 61 → 610, 60 espera', async () => {
    const m = await montar();
    expect(m.container.querySelector('.rdPre')).toBeNull();
    m.escribir('608');
    expect(m.foco()).toBe('58');
    expect(m.input().value).toBe('08');
    expect(m.container.querySelector('.rdPre')!.textContent).toBe('L6-C');
    expect(ctx.seleccion.linea).toBe(6);
    cleanup();
    const n = await montar();
    n.escribir('61');
    expect(n.foco()).toBe('51');
    n.escribir('010');
    expect(n.foco()).toBe('60');
    cleanup();
    const o = await montar();
    o.escribir('60');
    expect(o.foco()).toBeNull();
    expect(o.container.querySelector('[role="alert"]')).toBeNull();
  });

  it('salta de línea al escribir 3 cifras estando en otra línea, y acepta el código entero', async () => {
    const m = await montar(L(2));
    m.escribir('608');
    await waitFor(() => expect(m.foco()).toBe('58'));
    expect(ctx.seleccion.linea).toBe(6);
    m.escribir('L3-C02');
    expect(m.foco()).toBe('22');
    expect(ctx.seleccion.linea).toBe(3);
    expect(m.input().value).toBe('02');
  });

  it('inexistente: aviso en el sitio y sin nodo seleccionado', async () => {
    const m = await montar(L(6));
    m.escribir('8');
    expect(m.foco()).toBe('58');
    m.escribir('11');
    expect(m.foco()).toBeNull();
    const a = m.container.querySelector('[role="alert"]')!;
    expect(a.textContent).toContain('L6-C11');
    expect(m.container.querySelector('.rdNodo')!.className).toContain('err');
    cleanup();
    const n = await montar();
    n.escribir('711');
    expect(n.container.querySelector('[role="alert"]')).not.toBeNull();
    expect(n.foco()).toBeNull();
  });

  it('× quita el nodo y el texto; clic en vacío quita el nodo y deja la línea; la ficha no lo dispara', async () => {
    const m = await montar(L(6));
    m.escribir('8');
    fireEvent.click(m.container.querySelector('button[aria-label="Quitar nodo"]')!);
    expect(m.foco()).toBeNull();
    expect(m.input().value).toBe('');
    m.escribir('8');
    fireEvent.click(m.container.querySelector('g.tm[data-red="58"]')!);
    expect(m.container.querySelector('[data-testid="ficha-nodo"]')).not.toBeNull();
    fireEvent.click(m.container.querySelector('[data-testid="ficha-nodo"] h2')!);
    expect(m.foco()).toBe('58');
    fireEvent.click(m.container.querySelector('.vxRed .sec')!);
    expect(m.foco()).toBeNull();
    expect(m.input().value).toBe('');
    expect(ctx.seleccion.linea).toBe(6);
  });

  it('clic en un nodo del dibujo llena la cajetilla', async () => {
    const m = await montar(L(6));
    fireEvent.click(m.container.querySelector('g.tm[data-red="53"]')!);
    expect(m.input().value).toBe('03');
    fireEvent.click(m.container.querySelector('g.tm[data-red="13"]')!);
    expect(m.input().value).toBe('L2-C03');
  });

  it('llegada con un CERO: la cajetilla muestra la caja; × la quita solo aquí', async () => {
    vi.mocked(fetchRed).mockResolvedValue(DATOS);
    const { container } = render(<FranjaProvider><RanuraFranja /><SeleccionProvider inicial={L(6)}><Prep /><PantallaRed /></SeleccionProvider></FranjaProvider>);
    await waitFor(() => expect(container.querySelector('g.tm')).not.toBeNull());
    act(() => ctx.setCajaTramo('L6-C04'));
    await waitFor(() => expect((container.querySelector('.rdNodo input') as HTMLInputElement).value).toBe('04'));
    expect(container.querySelector('rect[data-foco]')!.getAttribute('data-foco')).toBe('54');
    const antes = ctx.seleccionCompartida;
    fireEvent.click(container.querySelector('button[aria-label="Quitar nodo"]')!);
    expect(container.querySelector('rect[data-foco]')).toBeNull();
    expect((container.querySelector('.rdNodo input') as HTMLInputElement).value).toBe('');
    expect(ctx.seleccionCompartida).toBe(antes);
    expect(ctx.cajaTramo).toBe('L6-C04');
  });

  it('elegir en el nodo no cambia la selección del árbol ni la compartida', async () => {
    const m = await montar();
    const arbol = ctx.seleccionArbol;
    const comp = ctx.seleccionCompartida;
    m.escribir('608');
    expect(ctx.seleccionArbol).toBe(arbol);
    expect(ctx.seleccionCompartida).toBe(comp);
  });

  it('elegir otra línea en la lista suelta el nodo anterior', async () => {
    const m = await montar(L(6));
    m.escribir('8');
    expect(ctx.redSel).toBe(58);
    fireEvent.click(m.container.querySelector('[data-lineanodo] button')!);
    fireEvent.click([...m.container.querySelectorAll('[role="option"]')].find((o) => o.textContent === 'Línea 2')!);
    await waitFor(() => expect(ctx.seleccion.linea).toBe(2));
    expect(ctx.redSel).toBeNull();
    expect(m.foco()).toBeNull();
    expect(m.input().value).toBe('');
    m.escribir('3');
    expect(ctx.redSel).toBe(13);
  });

  it('«61» y seguir con «0» muestra L6-C10, sin cero de más', async () => {
    const m = await montar();
    m.escribir('61');
    await waitFor(() => expect(m.input().value).toBe('01'));
    m.escribir('010');
    expect(ctx.redSel).toBe(60);
    expect(m.input().value).toBe('10');
  });

  it('la lista de líneas elige con irA y muestra «Todas las líneas»', async () => {
    const m = await montar();
    const b = m.container.querySelector('button[aria-label="Línea elegida: Todas las líneas"]')!;
    fireEvent.click(b);
    const ops = Array.from(document.querySelectorAll('[role="option"]')).map((x) => x.textContent);
    expect(ops).toEqual(['Todas las líneas', 'Línea 1', 'Línea 2', 'Línea 3', 'Línea 4', 'Línea 5', 'Línea 6']);
    fireEvent.click(document.querySelectorAll('[role="option"]')[5]);
    expect(ctx.seleccion.linea).toBe(5);
    expect(m.container.querySelector('button[aria-label="Línea elegida: Línea 5"]')).not.toBeNull();
  });
});
