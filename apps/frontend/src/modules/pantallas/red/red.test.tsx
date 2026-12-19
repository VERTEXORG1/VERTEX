import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, waitFor } from '@testing-library/react';
import type { NodoRed, RespuestaRed } from '../../../contracts/red';
import { PantallaRed, RedVista } from '../PantallaRed';
import { FranjaProvider, RanuraFranja } from '../franja';
import { ArbolPlanta } from '../ArbolPlanta';
import { SeleccionProvider } from '../seleccion';
import { nodosAtencion, nodosEncendidos } from './datosRed';

vi.mock('./red.service', () => ({ fetchRed: vi.fn() }));
import { fetchRed } from './red.service';

afterEach(() => { cleanup(); vi.clearAllMocks(); });

const nodo = (n: number, linea: number, pos: number, o: Partial<NodoRed> = {}): NodoRed => ({
  nodoNum: n, nombre: `ND-${n}`, tipo: 'CAJA', linea, caja: `L${linea}-C0${pos}`, cajaPosicion: pos, ap: 'AP-1', rssiAhora: -60, ultimaLectura: '2026-12-04T14:55:00Z',
  estado: 'ok', cola: null, rssiProm: -62, rssiMin: -70, ventanasBajo: 0, ventanasRecibidas: 280, ventanasEsperadas: 288, reconexiones: 0, reinicios: 0, ...o,
});
const BASE: RespuestaRed = {
  desde: '2026-12-01T05:00:00Z', hasta: '2026-12-04T15:00:00Z',
  resumen: { nodos: 4, conSenal: 3, debiles: 1, sinSenal: 1, ventanasHoyPct: 97.5 },
  aps: [{ nombre: 'AP-1', bssid: 'aa', lado: 'banco <1>', lineas: [] }, { nombre: 'AP-2', bssid: 'bb', lado: null, lineas: [] }],
  nodos: [
    nodo(1, 1, 1),
    nodo(2, 1, 2, { rssiAhora: -80, estado: 'debil', rssiProm: -78 }),
    nodo(3, 3, 1, { ap: 'AP-2', estado: 'sin', rssiAhora: null, cola: 288, rssiProm: -84 }),
    nodo(4, 3, 2, { ap: 'AP-2', rssiProm: null }),
  ],
  receptores: [],
  interrupciones: [],
  dias7: ['2026-11-28', '2026-11-29', '2026-11-30', '2026-12-01', '2026-12-02', '2026-12-03', '2026-12-04'],
};
const conFranja = (el: React.ReactNode) => <FranjaProvider><RanuraFranja />{el}</FranjaProvider>;
const vista = (o: Partial<React.ComponentProps<typeof RedVista>> = {}, d: RespuestaRed = BASE) => render(conFranja(<RedVista datos={d} {...o} />));

describe('Red y nodos (boceto con datos reales)', () => {
  it('nodos ok/débil/sin con sus colores, textos y barra «en memoria»; paquetes solo en los que hay señal', () => {
    const { container } = vista();
    const t = container.querySelector('svg[aria-label="Topología de la red"]')!;
    const g = (n: number) => t.querySelector(`g.tm[data-red="${n}"]`)!;
    expect(g(1).querySelector('rect')!.getAttribute('stroke')).toBe('#5FE29A');
    expect(g(1).textContent).toContain('-60 dBm');
    expect(g(2).querySelector('rect')!.getAttribute('stroke')).toBe('#F6B83C');
    expect(g(3).querySelector('rect')!.getAttribute('stroke')).toBe('#FF5468');
    expect(g(3).textContent).toContain('sin señal');
    expect(t.textContent).toContain('288 en memoria');
    // 2 por AP + 3 nodos con señal
    expect(t.querySelectorAll('animateMotion')).toHaveLength(4 + 3);
    expect(t.textContent).toContain('AP-1 · banco <1>');
    expect(t.querySelector('b')).toBeNull();
    expect(container.querySelector('.strip')).toBeNull();
  });

  it('las 5 cajas van en la franja, en su orden, con «—» si falta el dato', () => {
    const { container, rerender } = vista();
    const c = container.querySelector('.rdCajas')!;
    expect(Array.from(c.querySelectorAll('small')).map((x) => x.textContent)).toEqual(['Nodos', 'Con señal', 'Señal débil (< −75 dBm)', 'Ventanas recibidas hoy', 'Meta de señal']);
    expect(Array.from(c.querySelectorAll('b')).map((x) => x.textContent)).toEqual(['4', '2', '1', '97,5 %', '−67']);
    expect(container.querySelector('.vxRed .rdCajas')).toBeNull();
    rerender(conFranja(<RedVista datos={{ ...BASE, resumen: { ...BASE.resumen, ventanasHoyPct: null } }} />));
    expect(container.querySelectorAll('.rdCajas b')[3].textContent).toBe('—');
  });

  it('tabla RSSI ordenada por promedio ascendente con «Repotenciar»; sin dato → «—»', () => {
    const { container } = vista();
    const filas = Array.from(container.querySelectorAll('tbody tr'));
    expect(filas.map((f) => f.getAttribute('data-red'))).toEqual(['3', '2', '1', '4']);
    expect(filas[0].textContent).toContain('Repotenciar: repetidor o mover el AP');
    expect(filas[2].querySelector('td.f')!.textContent).toBe('ok');
    expect(filas[3].querySelector('td.f')!.textContent).toBe('—');
  });

  it('sin interrupciones → texto; con interrupciones → barras en el eje de 7 días', () => {
    const { container, rerender } = vista();
    expect(container.textContent).toContain('Sin interrupciones registradas en los últimos 7 días');
    const vacio = container.querySelector('svg[aria-label="Interrupciones de 7 días"]')!;
    expect(vacio.querySelectorAll('rect')).toHaveLength(0);
    expect(vacio.textContent).toContain('28/11');
    expect(vacio.textContent).toContain('ENERGÍA (PLANTA / CAJA)');
    expect(vacio.textContent).toContain('NODO (FALLA / SIN DATOS)');
    const d = { ...BASE, interrupciones: [{ clase: 'ENERGIA_PLANTA', inicio: '2026-12-01T10:00:00Z', fin: null, duracionMin: 30, linea: null, cajasAfectadas: 4 }] };
    rerender(conFranja(<RedVista datos={d} />));
    const s = container.querySelector('svg[aria-label="Interrupciones de 7 días"]')!;
    expect(s.querySelectorAll('rect')).toHaveLength(1);
    expect(s.textContent).toContain('01/12');
    expect(container.textContent).not.toContain('Sin interrupciones registradas');
  });

  it('sin receptores: plano con el texto y sin CEROS; con receptor, lo dibuja', () => {
    const { container, rerender } = vista();
    expect(container.querySelector('svg[aria-label="Receptor de banco"]')).toBeNull();
    expect(container.textContent).toContain('Sin receptores');
    rerender(conFranja(<RedVista datos={{ ...BASE, receptores: [{ nodo: 'ND-RXB1', lugar: 'BANCO 1', balizaReferencia: null }] }} />));
    const t = container.querySelector('svg[aria-label="Receptor de banco"]')!.textContent!;
    expect(t).toContain('ND-RXB1');
    expect(t).toContain('referencia —');
  });

  it('tabla «Señal Wi-Fi por nodo»: título corto, caja con scroll propio que conserva su posición y encabezado que no quita el nodo', () => {
    const { container } = vista();
    const tab = () => container.querySelector('.rdTab') as HTMLElement;
    expect(container.textContent).toContain('Señal Wi-Fi por nodo');
    expect(container.textContent).not.toContain('LecturasNodo5min.rssi_prom_dbm');
    expect(tab().querySelector('thead')!.textContent).not.toContain('(mes)');
    tab().scrollTop = 46;
    fireEvent.scroll(tab());
    fireEvent.click(tab().querySelector('tbody tr')!);
    expect(tab().scrollTop).toBe(46);
    expect(container.querySelectorAll('rect[data-foco]')).toHaveLength(1);
    fireEvent.click(tab().querySelector('th')!);
    expect(container.querySelectorAll('rect[data-foco]')).toHaveLength(1);
  });

  it('línea elegida: sus nodos al 100 % y los demás al 30 %', () => {
    const { container } = vista({ linea: 1 });
    expect(container.querySelector('[data-linea-red="1"]')!.getAttribute('opacity')).toBe('1');
    expect(container.querySelector('[data-linea-red="3"]')!.getAttribute('opacity')).toBe('0.3');
  });

  it('CERO elegido resalta el nodo de su caja; clic en nodo o fila lo resalta', () => {
    const { container } = vista({ cajaCero: 'L3-C02' });
    expect(container.querySelectorAll('rect[data-foco]')).toHaveLength(1);
    expect(container.querySelector('rect[data-foco]')!.getAttribute('data-foco')).toBe('4');
    cleanup();
    const r = vista();
    expect(r.container.querySelector('rect[data-foco]')).toBeNull();
    fireEvent.click(r.container.querySelector('g.tm[data-red="2"]')!);
    expect(r.container.querySelector('rect[data-foco]')!.getAttribute('data-foco')).toBe('2');
    expect((r.container.querySelector('.rdFranja input') as HTMLInputElement).value).toBe('L1-C02');
    // otro clic en el mismo nodo no lo quita
    fireEvent.click(r.container.querySelector('g.tm[data-red="2"]')!);
    expect(r.container.querySelector('rect[data-foco]')!.getAttribute('data-foco')).toBe('2');
    fireEvent.click(r.container.querySelector('tbody tr[data-red="1"]')!);
    expect(r.container.querySelector('rect[data-foco]')!.getAttribute('data-foco')).toBe('1');
    fireEvent.click(r.container.querySelector('button[aria-label="Quitar nodo"]')!);
    expect(r.container.querySelector('rect[data-foco]')).toBeNull();
    expect(r.container.querySelector('.rdRes')).toBeNull();
  });

  it('ficha del nodo al clic en el nodo: datos de la base y «—» donde el contrato no trae; botones pendientes deshabilitados', () => {
    const r = vista();
    expect(r.container.querySelector('.rdDrawer')).toBeNull();
    fireEvent.click(r.container.querySelector('g.tm[data-red="2"]')!);
    const f = r.container.querySelector('.rdDrawer')!;
    expect(f.textContent).toContain('Ficha · nodo ESP32');
    expect(f.textContent).toContain('ND-2');
    expect(f.textContent).toContain('-80 dBm');
    expect(f.textContent).toContain('L1-C02');
    const dd = (t: string) => Array.from(f.querySelectorAll('dt')).find((x) => x.textContent === t)!.nextElementSibling!.textContent;
    expect(dd('Firmware')).toBe('—');
    expect(dd('Errores Modbus')).toBe('—');
    expect(dd('Reinicios')).toBe('0 · último: —');
    expect((f.querySelector('button.btn') as HTMLButtonElement).disabled).toBe(true);
    expect(Array.from(f.querySelectorAll('button.btn')).every((b) => (b as HTMLButtonElement).disabled)).toBe(true);
    // una fila de la tabla resalta pero no abre la ficha: la cierra (clic fuera)
    fireEvent.click(r.container.querySelector('tbody tr[data-red="1"]')!);
    expect(r.container.querySelector('.rdDrawer')).toBeNull();
    fireEvent.click(r.container.querySelector('g.tm[data-red="1"]')!);
    fireEvent.click(r.container.querySelector('.rdDrawer .fx')!);
    expect(r.container.querySelector('.rdDrawer')).toBeNull();
  });

  it('atención: sin señal, débil o con 4+ reinicios; el resto no', () => {
    const ns = [...BASE.nodos, nodo(5, 2, 1, { reinicios: 4 }), nodo(6, 2, 2, { reinicios: 3 })];
    expect(nodosAtencion(ns).map((x) => [x.nodo.nodoNum, x.motivo])).toEqual([[2, 'debil'], [3, 'sin'], [5, 'reinicios']]);
  });

  it('escapa textos de la base', () => {
    const { container } = vista({}, { ...BASE, nodos: [nodo(9, 1, 1, { nombre: '<i>X</i>' })] });
    expect(container.querySelector('svg i')).toBeNull();
    expect(container.textContent).toContain('<i>X</i>');
  });
});

describe('PantallaRed (con servicio simulado)', () => {
  it('pide el servicio y dibuja la red', async () => {
    vi.mocked(fetchRed).mockResolvedValue(BASE);
    render(<SeleccionProvider><PantallaRed /></SeleccionProvider>);
    await waitFor(() => expect(document.body.textContent).toContain('Servidor VERTEX'));
    expect(vi.mocked(fetchRed)).toHaveBeenCalled();
    expect(document.body.textContent).toContain('ND-3');
  });
});

describe('Panel «Atención» del árbol con la pestaña Red', () => {
  it('lista los nodos que piden atención; el clic los resalta en Red; sin la pestaña Red no aparece', async () => {
    vi.mocked(fetchRed).mockResolvedValue(BASE);
    const arbol = { actualizado: '2026-12-04T15:00:00Z', lineas: [], fuera: [] };
    const sinRed = render(<SeleccionProvider><ArbolPlanta arbol={arbol} /></SeleccionProvider>);
    expect(sinRed.queryByTestId('atencion-red')).toBeNull();
    cleanup();
    const { container, findByTestId } = render(<SeleccionProvider><ArbolPlanta arbol={arbol} /><PantallaRed /></SeleccionProvider>);
    const p = await findByTestId('atencion-red');
    await waitFor(() => expect(p.textContent).toContain('Sin señal · ND-3'));
    expect(p.textContent).toContain('Señal débil · ND-2');
    expect(p.textContent).toContain('-80 dBm');
    expect(p.textContent).not.toContain('ND-1');
    expect((p.querySelector('button[disabled]') as HTMLButtonElement).title).toBe('Pendiente: sin ruta en el backend');
    fireEvent.click(p.querySelector('[data-atencion="3"]')!);
    expect(container.querySelector('rect[data-foco]')!.getAttribute('data-foco')).toBe('3');
  });
});

describe('Topología con 6 líneas (3 filas por lado, 10 nodos por fila)', () => {
  const seis: NodoRed[] = [1, 2, 3, 4, 5, 6].flatMap((l) => Array.from({ length: 10 }, (_, p) => nodo(l * 100 + p + 1, l, p + 1, { caja: `L${l}-C${String(p + 1).padStart(2, '0')}`, ap: null })));
  // L1 y L4 no están en la base de ningún AP: igual se dibujan en el lado que les toca
  const R6: RespuestaRed = { ...BASE, aps: [{ nombre: 'AP-1', bssid: 'aa', lado: null, lineas: [2, 6] }, { nombre: 'AP-2', bssid: 'bb', lado: null, lineas: [3, 5] }], nodos: seis };
  const topo = (R: RespuestaRed, o = {}) => vista(o, R).container.querySelector('svg[aria-label="Topología de la red"]')!;

  it('lienzo de 2040, sin solapes ni salidas del lienzo, filas de 170, cada línea en su lado', () => {
    const t = topo(R6);
    expect(t.getAttribute('viewBox')).toBe('0 0 2040 740');
    const cajas = [...t.querySelectorAll('g.tm > rect')].map((r) => ({ x: Number(r.getAttribute('x')), y: Number(r.getAttribute('y')), w: Number(r.getAttribute('width')), h: Number(r.getAttribute('height')) }));
    expect(cajas).toHaveLength(60);
    cajas.forEach((a, i) => {
      expect(a.w).toBe(86); expect(a.h).toBe(58);
      expect(a.x).toBeGreaterThanOrEqual(0); expect(a.x + a.w).toBeLessThanOrEqual(2040);
      cajas.slice(i + 1).forEach((b) => expect(a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h).toBe(false));
    });
    const lado = (l: number) => [...t.querySelectorAll(`g[data-linea-red="${l}"] g.tm > rect`)].map((r) => Number(r.getAttribute('x')) + 43);
    expect(lado(1)[0]).toBe(112); expect(lado(1)[9]).toBe(112 + 9 * 94);
    expect(lado(6)[0]).toBe(112); expect(lado(4)[0]).toBe(1020 + 112); expect(lado(3)[0]).toBe(1020 + 112);
    const ys = [1, 2, 6].map((l) => Number(t.querySelector(`g[data-linea-red="${l}"] g.tm > rect`)!.getAttribute('y')) + 29);
    expect(ys).toEqual([310, 480, 650]);
    expect(t.querySelector('g[data-linea-red="1"] g.tm text')!.textContent).toBe('L1-C01');
  });

  it('línea apagada: 10 nodos en gris con «apagada», sin «sin señal», sin parpadeo, sin memoria ni paquetes; fuera de «Atención»', () => {
    const R = { ...R6, lineasApagadas: [2], nodos: R6.nodos.map((k) => (k.linea === 2 ? { ...k, estado: 'sin' as const, rssiAhora: null, cola: 100 } : k)) };
    const t = topo(R);
    const g = t.querySelector('g[data-linea-red="2"]')!;
    expect(g.querySelectorAll('g.tm')).toHaveLength(10);
    expect(g.textContent).toContain('apagada');
    expect(g.textContent).not.toContain('sin señal');
    expect(g.textContent).not.toContain('en memoria');
    expect(g.querySelector('.blink')).toBeNull();
    expect(g.querySelectorAll('animateMotion')).toHaveLength(0);
    expect(g.querySelector('g.tm rect')!.getAttribute('stroke')).toBe('#5B6B70');
    expect(nodosEncendidos(R).some((k) => k.linea === 2)).toBe(false);
  });

  it('el nodo de la caja del tramo elegido queda resaltado', () => {
    const t = topo(R6, { cajaTramo: 'L4-C03' });
    expect(t.querySelectorAll('rect[data-foco]')).toHaveLength(1);
  });
});

describe('fetchRed', () => {
  it('conserva lineasApagadas de la respuesta', async () => {
    const { fetchRed } = await vi.importActual<typeof import('./red.service')>('./red.service');
    const original = globalThis.fetch;
    globalThis.fetch = (async () => new Response(JSON.stringify({ lineasApagadas: [1, 4] }), { status: 200 })) as typeof fetch;
    try {
      expect((await fetchRed(null)).lineasApagadas).toEqual([1, 4]);
    } finally {
      globalThis.fetch = original;
    }
  });
});
