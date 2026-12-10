import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, waitFor } from '@testing-library/react';
import type { NodoRed, RespuestaRedC3 } from '../../../contracts/red';
import { RedC3, RedVista } from '../RedC3';
import { SeleccionProvider } from '../seleccion';

vi.mock('./red.service', () => ({ fetchRed: vi.fn() }));
import { fetchRed } from './red.service';

afterEach(() => { cleanup(); vi.clearAllMocks(); });

const nodo = (n: number, linea: number, pos: number, o: Partial<NodoRed> = {}): NodoRed => ({
  nodoNum: n, nombre: `ND-${n}`, tipo: 'CAJA', linea, caja: `L${linea}-C0${pos}`, cajaPosicion: pos, ap: 'AP-1', rssiAhora: -60, ultimaLectura: '2026-12-04T14:55:00Z',
  estado: 'ok', cola: null, rssiProm: -62, rssiMin: -70, ventanasBajo: 0, ventanasRecibidas: 280, ventanasEsperadas: 288, reconexiones: 0, reinicios: 0, ...o,
});
const BASE: RespuestaRedC3 = {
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
const vista = (o: Partial<React.ComponentProps<typeof RedVista>> = {}, d: RespuestaRedC3 = BASE) => render(<RedVista datos={d} {...o} />);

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
    expect(container.querySelector('.strip')!.textContent).toContain('97,5 %');
    expect(container.querySelector('.strip')!.textContent).toContain('−67');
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
    const d = { ...BASE, interrupciones: [{ clase: 'CORTE_ENERGIA', inicio: '2026-12-01T10:00:00Z', fin: null, duracionMin: 30, linea: null, nodosAfectados: 4 }] };
    rerender(<RedVista datos={d} />);
    const s = container.querySelector('svg[aria-label="Interrupciones de 7 días"]')!;
    expect(s.querySelectorAll('rect')).toHaveLength(1);
    expect(s.textContent).toContain('01/12');
    expect(container.textContent).not.toContain('Sin interrupciones registradas');
  });

  it('sin receptores: plano con el texto y sin CEROS; con receptor, lo dibuja', () => {
    const { container, rerender } = vista();
    expect(container.querySelector('svg[aria-label="Receptor de banco"]')!.textContent).toContain('Sin receptores de banco en la base');
    expect(container.querySelector('svg[aria-label="Receptor de banco"] circle')).toBeNull();
    rerender(<RedVista datos={{ ...BASE, receptores: [{ nodo: 'ND-RXB1', lugar: 'BANCO 1', balizaReferencia: null }] }} />);
    const t = container.querySelector('svg[aria-label="Receptor de banco"]')!.textContent!;
    expect(t).toContain('ND-RXB1');
    expect(t).toContain('referencia —');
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
    expect(r.container.textContent).toContain('resaltado: ND-2');
    fireEvent.click(r.container.querySelector('tbody tr[data-red="1"]')!);
    expect(r.container.querySelector('rect[data-foco]')!.getAttribute('data-foco')).toBe('1');
  });

  it('escapa textos de la base', () => {
    const { container } = vista({}, { ...BASE, nodos: [nodo(9, 1, 1, { nombre: '<i>X</i>' })] });
    expect(container.querySelector('svg i')).toBeNull();
    expect(container.textContent).toContain('<i>X</i>');
  });
});

describe('RedC3 (con servicio simulado)', () => {
  it('pide el servicio y dibuja la red', async () => {
    vi.mocked(fetchRed).mockResolvedValue(BASE);
    render(<SeleccionProvider><RedC3 /></SeleccionProvider>);
    await waitFor(() => expect(document.body.textContent).toContain('Servidor VERTEX'));
    expect(vi.mocked(fetchRed)).toHaveBeenCalled();
    expect(document.body.textContent).toContain('ND-3');
  });
});
