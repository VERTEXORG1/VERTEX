import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { FilaFlujo, LoteMesFlujo, RespuestaProduccionC3 } from '../../../contracts/produccion';

vi.mock('./prod.service', () => ({ fetchProduccionC3: vi.fn(), fetchLoteC3: vi.fn() }));
vi.mock('../../consola/produccion/produccion.service', () => ({ validarPrograma: vi.fn(), cargarPrograma: vi.fn(), accionLote: vi.fn() }));
import { fetchLoteC3, fetchProduccionC3 } from './prod.service';
import { ProduccionC3, ProduccionVista as Vista } from '../ProduccionC3';
import { FranjaProvider, RanuraFranja } from '../franja';
import { SeleccionProvider, useSeleccion } from '../seleccion';

afterEach(() => { cleanup(); vi.clearAllMocks(); });

const A: LoteMesFlujo = { loteId: 7, codigo: 'L2-2607-01', producto: 'Kalahari Beige', formato: '60×60', desde: '2026-07-01T05:00:00Z', hasta: '2026-07-15T05:00:00Z', m2: [100, 10, 1], m2Total: 111, kwh: 1200, kwhPorM2: 10.8, avance: 64 };
const B: LoteMesFlujo = { loteId: 8, codigo: 'L2-2607-02', producto: 'Travertino Avorio', formato: '45×90', desde: '2026-07-15T05:00:00Z', hasta: '2026-08-01T05:00:00Z', m2: [200, 20, 2], m2Total: 222, kwh: 800, kwhPorM2: 3.6, avance: 30 };
const lote = (l: LoteMesFlujo) => ({ loteId: l.loteId, codigo: l.codigo, producto: l.producto, formato: l.formato, estado: 'EN_PROCESO', avancePct: l.avance, ceros: [] });
const fila = (linea: number, o: Partial<FilaFlujo> = {}): FilaFlujo => ({
  linea, estadoCalendario: 'APAGADA_PROGRAMA', activa: false, ppm: null, formato: null, lote: null, m2: null, m2Total: null, kwh: null, kwhPorM2: null, ...o,
});
const L2 = (o: Partial<FilaFlujo> = {}): FilaFlujo => fila(2, {
  estadoCalendario: 'ACTIVA', activa: true, ppm: 42, formato: '60×60', lote: lote(A), m2: [100, 10, 1], m2Total: 333, kwh: 2000, kwhPorM2: 6, lotesMes: [A, B], sinLoteKwh: 35.4, loteElegidoId: null, ...o,
});
const D = (f2: FilaFlujo = L2()): RespuestaProduccionC3 => ({
  desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T04:59:59Z', meses: ['2026-07'],
  flujo: { filas: [fila(1), f2, fila(3), fila(4), fila(5), fila(6)], m2Total: 333, kwhTotal: 2000, kwhPorM2Prom: 6, mesCerrado: false },
  calendario: { mes: '2026-07', diasMes: 31, tramos: [] }, lotes: [], programa: null, modificaciones: [],
});
type PV = Parameters<typeof Vista>[0];
const V = (p: PV) => <FranjaProvider><RanuraFranja /><Vista {...p} /></FranjaProvider>;
const caja = (n = 2) => document.querySelector(`[data-lcaja="${n}"]`)!;

describe('Flujo: cajetín, botones y flecha', () => {
  it('queda solo «m² del mes»; las otras subpestañas conservan los suyos y sin botones', () => {
    render(<V datos={D()} />);
    const f = screen.getByTestId('franja-ranura');
    expect(f.textContent).toContain('m² del mes (líneas activas)');
    expect(f.textContent).not.toContain('kWh de CEROS');
    expect(f.querySelectorAll('.prdCajas > div')).toHaveLength(1);
    expect(screen.queryByRole('button', { name: 'Todas las líneas' })).toBeNull();
    expect(screen.getByRole('button', { name: /^Mes: / })).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Programa del mes' }));
    expect(f.textContent).toContain('Modificaciones');
    expect(screen.queryByRole('button', { name: 'Todas las líneas' })).toBeNull();
  });
  it('clic en una línea la elige como en el árbol; con una línea elegida, el fondo de las filas cuenta como vacío', () => {
    const onLinea = vi.fn();
    const { rerender } = render(<V datos={D()} onLinea={onLinea} />);
    expect(document.body.textContent).not.toContain('línea → lote');
    fireEvent.click(document.querySelector('[data-linea="2"] .prd-fondo')!);
    expect(onLinea).toHaveBeenLastCalledWith(2);
    rerender(<V datos={D()} linea={2} onLinea={onLinea} />);
    expect(document.querySelector('[data-linea="2"] .prd-fondo')!.getAttribute('stroke')).toBe('#2BE0F0');
    fireEvent.click(document.querySelector('[data-linea="3"] text')!);
    expect(onLinea).toHaveBeenLastCalledWith(3);
    fireEvent.click(document.querySelector('[data-linea="2"] .prd-fondo')!);
    expect(onLinea).toHaveBeenLastCalledWith(null);
  });
  it('mes: lista de meses, elige uno y sale del lote', () => {
    const onMes = vi.fn(), onLote = vi.fn();
    render(<V datos={D()} onMes={onMes} onLote={onLote} />);
    fireEvent.click(screen.getByRole('button', { name: /^Mes: en julio 2026/ }));
    fireEvent.click(screen.getByRole('menuitem', { name: /Agosto 2026/ }));
    expect(onMes).toHaveBeenCalledWith('2026-08');
    expect(onLote).toHaveBeenCalledWith(null);
    expect(screen.queryByRole('menu')).toBeNull();
  });
  it('la caja sigue igual (letras y dona) y suma la flecha y «· y N más»', () => {
    render(<V datos={D()} />);
    const c = caja();
    const txt = [...c.querySelectorAll('text')].filter((t) => !t.closest('[data-lflecha]'));
    expect(txt.map((t) => t.getAttribute('font-size'))).toEqual(['12', '16', '13.5']);
    expect(c.querySelector('text')!.textContent).toBe('64%');
    expect(c.querySelectorAll('circle')).toHaveLength(2);
    expect(c.querySelector('rect.prd-hb')!.getAttribute('width')).toBe('272');
    expect(c.textContent).toContain('L2-2607-01 · y 1 más');
    expect(c.textContent).toContain('Kalahari Beige 60×60');
    expect(c.querySelector('[data-lflecha="2"]')).not.toBeNull();
    expect(caja(1)).toBeNull();
  });
  it('un lote largo se recorta con «…» y el nombre completo va en el título, sin achicar la letra', () => {
    const largo = { ...A, codigo: 'L2-2607-0123456789', producto: 'Un producto con nombre larguísimo' };
    render(<V datos={D(L2({ lote: lote(largo), lotesMes: [largo, B] }))} />);
    const c = caja();
    const t = [...c.querySelectorAll('text')].filter((x) => !x.closest('[data-lflecha]'));
    expect(t[1].textContent).toContain('…');
    expect(t[2].textContent).toContain('…');
    expect(t.map((x) => x.getAttribute('font-size'))).toEqual(['12', '16', '13.5']);
    expect(c.querySelector('title')!.textContent).toContain('Un producto con nombre larguísimo');
  });
  it('con un lote elegido la caja nombra ese lote, sin «y N más»', () => {
    render(<V datos={D(L2({ lote: lote(B), loteElegidoId: 8 }))} loteSel={8} />);
    expect(caja().textContent).toContain('L2-2607-02');
    expect(caja().textContent).not.toContain('más');
    expect(caja().textContent).toContain('30%');
  });
  it('la flecha abre la lista: lotes con m² y kWh, ✓ en el elegido, «Sin lote» no elegible; sin «Todos»', () => {
    const onLote = vi.fn();
    render(<V datos={D(L2({ lote: lote(B), loteElegidoId: 8 }))} loteSel={8} base={D()} onLote={onLote} />);
    fireEvent.click(document.querySelector('[data-lflecha="2"]')!);
    const m = screen.getByRole('menu', { name: 'Lotes de la línea 2' });
    const its = screen.getAllByRole('menuitem');
    expect(its).toHaveLength(3);
    expect(its[0].textContent).toBe('L2-2607-01 · Kalahari Beige 60×60111 m² · 1.200 kWh');
    expect(its[1].textContent).toContain('✓ L2-2607-02');
    expect(its[1].textContent).toContain('222 m² · 800 kWh');
    expect(its[2].textContent).toBe('Sin lote · cambio de producto35 kWh');
    expect(its[2].getAttribute('aria-disabled')).toBe('true');
    expect(m.textContent).not.toContain('Todos');
    fireEvent.click(its[2]);
    expect(onLote).not.toHaveBeenCalled();
    fireEvent.click(its[0]);
    expect(onLote).toHaveBeenCalledWith(7);
    expect(screen.queryByRole('menu')).toBeNull();
  });
  it('la lista se cierra con Escape y con clic fuera; sin sinLoteKwh muestra «—»', () => {
    render(<V datos={D(L2({ sinLoteKwh: undefined }))} />);
    fireEvent.click(document.querySelector('[data-lflecha="2"]')!);
    expect(screen.getAllByRole('menuitem')[2].textContent).toContain('— kWh');
    fireEvent.keyDown(window, { key: 'Escape' });
    expect(screen.queryByRole('menu')).toBeNull();
    fireEvent.click(document.querySelector('[data-lflecha="2"]')!);
    fireEvent.click(document.body);
    expect(screen.queryByRole('menu')).toBeNull();
  });
  it('salir del lote: clic en la caja (no en la flecha) y clic en vacío (vuelve a todas las líneas)', () => {
    const onLote = vi.fn(), onLinea = vi.fn();
    render(<V datos={D(L2({ lote: lote(B), loteElegidoId: 8 }))} loteSel={8} linea={2} onLote={onLote} onLinea={onLinea} />);
    fireEvent.click(caja().querySelector('rect.prd-hb')!);
    expect(onLote).toHaveBeenCalledWith(null);
    expect(onLinea).not.toHaveBeenCalled();
    onLote.mockClear();
    fireEvent.click(document.querySelector('svg[aria-label="Flujo de producción"] > text')!);
    expect(onLote).toHaveBeenCalledWith(null);
    expect(onLinea).toHaveBeenCalledWith(null);
  });
  it('con la línea elegida se ve abajo el detalle de su lote; con lote elegido, el de ese lote', async () => {
    vi.mocked(fetchLoteC3).mockResolvedValue({ lote: { ...lote(A), linea: 2, inicio: null, fin: null, m2Programados: null }, tramos: [], ceros: [], dias: [] });
    const onLinea = vi.fn();
    const { rerender } = render(<V datos={D()} onLinea={onLinea} />);
    fireEvent.click(caja().querySelector('rect.prd-hb')!);
    expect(onLinea).toHaveBeenCalledWith(2);
    rerender(<V datos={D()} linea={2} />);
    await waitFor(() => expect(fetchLoteC3).toHaveBeenCalledWith(7, null, expect.anything()));
    rerender(<V datos={D(L2({ lote: lote(B), loteElegidoId: 8 }))} loteSel={8} linea={2} />);
    await waitFor(() => expect(fetchLoteC3).toHaveBeenCalledWith(8, null, expect.anything()));
  });
  it('barra: una sección verde por lote que suma 100 %; con un lote elegido las demás quedan tenues', () => {
    const { rerender } = render(<V datos={D()} />);
    const sec = () => [...document.querySelectorAll('[data-linea="2"] [data-sec]')];
    expect(sec().map((g) => g.querySelector('text')!.textContent)).toEqual(['33 %', '67 %']);
    const w = sec().map((g) => Number(g.querySelector('rect')!.getAttribute('width')));
    expect(w[0] + w[1]).toBeCloseTo(250, 0);
    expect(new Set(sec().map((g) => g.querySelector('rect')!.getAttribute('fill')))).toEqual(new Set(['#5FE29A']));
    expect(sec()[0].querySelector('title')!.textContent).toContain('33 % de la línea · primera');
    rerender(<V datos={D(L2({ lote: lote(B), loteElegidoId: 8, m2: B.m2, m2Total: 222 }))} loteSel={8} linea={2} />);
    expect(sec().map((g) => g.getAttribute('opacity'))).toEqual(['0.3', '1']);
    expect(document.body.textContent).toContain('222 m² · 67 % de la línea');
  });
  it('dona: lo de meses anteriores en azul y el resto en el color de la línea; sin previo, una sola parte', () => {
    const { rerender } = render(<V datos={D(L2({ lote: { ...lote(A), avancePct: 100, avancePrevioPct: 68 } }))} />);
    expect(caja().querySelector('.prd-previo')!.getAttribute('stroke')).toBe('#2BE0F0');
    expect(caja().querySelector('.prd-actual')!.getAttribute('stroke')).toBe('#FFEB3B');
    expect(caja().textContent).toContain('68 % en meses anteriores (azul) · 32 % en este período');
    rerender(<V datos={D()} />);
    expect(caja().querySelector('.prd-previo')).toBeNull();
  });
  it('teclado: Enter sobre la flecha abre la lista', () => {
    render(<V datos={D()} />);
    fireEvent.keyDown(document.querySelector('[data-lflecha="2"]')!, { key: 'Enter' });
    expect(screen.getByRole('menu', { name: 'Lotes de la línea 2' })).toBeTruthy();
  });
});

describe('ProduccionC3 (servicio simulado)', () => {
  const Linea = () => { const { seleccion, irA } = useSeleccion(); return <><output data-testid="lin">{String(seleccion.linea)}</output><button type="button" onClick={() => irA({ linea: 4 })}>ir a L4</button></>; };
  const montar = (onRango?: (d: string, h: string) => void) => {
    vi.mocked(fetchProduccionC3).mockImplementation(async (_p, id) => (id === 8 ? D(L2({ lote: lote(B), loteElegidoId: 8, m2Total: 222, kwh: 800 })) : D()));
    render(<FranjaProvider><RanuraFranja /><SeleccionProvider><ProduccionC3 onRango={onRango} /><Linea /></SeleccionProvider></FranjaProvider>);
  };
  const elegirB = async () => {
    await waitFor(() => expect(caja()).not.toBeNull());
    fireEvent.click(document.querySelector('[data-lflecha="2"]')!);
    fireEvent.click(await screen.findByRole('menuitem', { name: /L2-2607-02/ }));
    await waitFor(() => expect(caja().textContent).toContain('L2-2607-02'));
  };
  const lotesPedidos = () => vi.mocked(fetchProduccionC3).mock.calls.map((c) => c[1]);
  it('elegir un lote vuelve a pedir con ese lote y marca su línea; clic en vacío regresa al mes y a todas', async () => {
    montar();
    expect(vi.mocked(fetchProduccionC3).mock.calls[0][1]).toBeNull();
    await elegirB();
    expect(lotesPedidos()).toContain(8);
    expect(screen.getByTestId('lin').textContent).toBe('2');
    fireEvent.click(document.querySelector('svg[aria-label="Flujo de producción"] > text')!);
    await waitFor(() => expect(caja().textContent).toContain('L2-2607-01'));
    expect(screen.getByTestId('lin').textContent).toBe('null');
    expect(lotesPedidos().at(-1)).toBeNull();
  });
  it('clic en la caja, clic en vacío y cambio de línea en el árbol regresan al mes', async () => {
    montar();
    await elegirB();
    fireEvent.click(caja().querySelector('rect.prd-hb')!);
    await waitFor(() => expect(caja().textContent).toContain('L2-2607-01'));
    await elegirB();
    fireEvent.click(document.querySelector('svg[aria-label="Flujo de producción"] > text')!);
    await waitFor(() => expect(caja().textContent).toContain('L2-2607-01'));
    await elegirB();
    fireEvent.click(screen.getByText('ir a L4'));
    await waitFor(() => expect(caja().textContent).toContain('L2-2607-01'));
  });
  it('cambiar de mes sale del lote y cambia el período global', async () => {
    const onRango = vi.fn();
    montar(onRango);
    await elegirB();
    fireEvent.click(screen.getByRole('button', { name: /^Mes: / }));
    fireEvent.click(screen.getByRole('menuitem', { name: /Agosto 2026/ }));
    expect(onRango).toHaveBeenCalledWith('2026-08-01', '2026-08-31');
    await waitFor(() => expect(caja().textContent).toContain('L2-2607-01'));
  });
});

describe('fetchProduccionC3: petición', () => {
  it('con lote manda lote + desde + hasta; sin lote, no manda lote', async () => {
    const real = await vi.importActual<typeof import('./prod.service')>('./prod.service');
    const f = vi.fn(async () => new Response(JSON.stringify({}), { status: 200 }));
    vi.stubGlobal('fetch', f);
    await real.fetchProduccionC3({ desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z' }, 8);
    const u = new URL((f.mock.calls[0] as unknown as [string])[0], 'http://x');
    expect(u.searchParams.get('lote')).toBe('8');
    expect(u.searchParams.get('desde')).toBe('2026-07-01T05:00:00Z');
    expect(u.searchParams.get('hasta')).toBe('2026-08-01T05:00:00Z');
    await real.fetchProduccionC3({ desde: 'a', hasta: 'b' }, null);
    expect(new URL((f.mock.calls[1] as unknown as [string])[0], 'http://x').searchParams.has('lote')).toBe(false);
    vi.unstubAllGlobals();
  });
});

describe('Recuadro de m² del mes', () => {
  it('sin selección: total de líneas activas; con línea: los de esa línea y el título lo dice; el mes va dentro del recuadro', () => {
    const { rerender } = render(<V datos={D()} />);
    const f = screen.getByTestId('franja-ranura');
    expect(f.querySelector('.prdM2')?.textContent).toContain('m²');
    expect(f.querySelector('.prdM2 [aria-label^="Mes:"]')).toBeTruthy();
    rerender(<V datos={D()} linea={2} />);
    expect(f.querySelector('.prdM2 small')?.textContent).toBe('Línea 2');
    expect(f.querySelector('.prdM2 b')?.textContent).toContain('333 m²');
  });
});
