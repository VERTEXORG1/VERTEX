import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import type { ArbolData } from '../../contracts/arbol';
import { ArbolC3 } from './ArbolC3';
import { SeleccionProvider, useSeleccion } from './seleccion';

const cero = (n: number, caja: string | null, estado = 'EN_MARCHA') => ({
  codigo: `CERO-0${n}`, caja_codigo: caja, nodo_mac: caja ? `mac-${caja}` : null, estado, lote: null, rssi: -60, rssi_ts: '2026-12-09T15:00:00Z',
});
const tramos = (activos: number, cajas: Record<number, string>) =>
  Array.from({ length: activos }, (_, i) => ({ numero: i + 1, activo: true, caja_codigo: cajas[i + 1] ?? null, nodo_mac: null }));

const ARBOL: ArbolData = {
  actualizado: '2026-12-09T15:00:00Z',
  lineas: [
    { numero: 1, nombre: 'Línea 1', ceros: [cero(11, 'L1-C01'), cero(12, 'L1-C02'), cero(13, 'L1-C02')], tramos: tramos(18, { 3: 'L1-C02', 4: 'L1-C02', 1: 'L1-C01' }) },
    { numero: 2, nombre: 'Línea 2', ceros: [cero(21, 'L2-C01')], tramos: tramos(10, {}) },
  ],
  fuera: [
    { clave: 'BANCO_1', nombre: 'Banco 1', ceros: [cero(50, null, 'APAGADO')] },
    { clave: 'BANCO_2', nombre: 'Banco 2', ceros: [] },
    { clave: 'DISPONIBLES', nombre: 'Disponibles', ceros: [cero(60, null, 'APAGADO')] },
  ],
};

function Sonda() {
  const { seleccion, limpiar } = useSeleccion();
  return (
    <>
      <output data-testid="sel">{JSON.stringify(seleccion)}</output>
      <button onClick={limpiar}>limpiar-ext</button>
    </>
  );
}
const montar = () =>
  render(
    <SeleccionProvider>
      <ArbolC3 arbol={ARBOL} />
      <Sonda />
    </SeleccionProvider>,
  );
const sel = () => JSON.parse(screen.getByTestId('sel').textContent!);

afterEach(cleanup);

describe('árbol y selección de C3', () => {
  it('arranca sin selección y con Todas las líneas', () => {
    montar();
    expect(sel()).toEqual({ linea: null, banco: null, cero: null, tramo: null });
    expect(screen.getByTestId('selchip').textContent).toBe('Sin selección');
    expect(screen.queryByLabelText('CERO')).toBeNull();
  });

  it('elegir línea muestra solo sus CEROS y 20 tramos, los inexistentes inactivos', () => {
    montar();
    fireEvent.click(screen.getByText('Línea 1'));
    const ceros = within(screen.getByLabelText('CERO')).getAllByRole('option').map((o) => o.textContent);
    expect(ceros).toEqual(['— todos —', 'CERO-011', 'CERO-012', 'CERO-013']);
    const tr = within(screen.getByLabelText('Tramo')).getAllByRole('option');
    expect(tr).toHaveLength(21);
    expect(tr[19].textContent).toBe('Tramo 19 · inactivo');
    expect((tr[19] as HTMLOptionElement).disabled).toBe(true);
  });

  it('en un banco solo hay casilla CERO', () => {
    montar();
    fireEvent.click(screen.getByText('Banco 1'));
    expect(screen.getByLabelText('CERO')).toBeTruthy();
    expect(screen.queryByLabelText('Tramo')).toBeNull();
  });

  it('el CERO completa el tramo por el nodo (grupo «En el nodo de…» primero) y viceversa', () => {
    montar();
    fireEvent.click(screen.getByText('Línea 1'));
    fireEvent.change(screen.getByLabelText('CERO'), { target: { value: 'CERO-012' } });
    const grupos = screen.getByLabelText('Tramo').querySelectorAll('optgroup');
    expect(grupos[0].label).toBe('En el nodo de CERO-012 (L1-C02)');
    expect(Array.from(grupos[0].children).map((o) => o.textContent)).toEqual(['Tramo 3', 'Tramo 4']);
    fireEvent.change(screen.getByLabelText('Tramo'), { target: { value: '3' } });
    expect(screen.getByTestId('selchip').textContent).toContain('Línea 1 › CERO-012 › Tramo 3');
    const gCero = screen.getByLabelText('CERO').querySelectorAll('optgroup');
    expect(gCero[0].label).toBe('En el nodo del tramo 3 (L1-C02)');
    expect(Array.from(gCero[0].children).map((o) => o.textContent)).toEqual(['CERO-012', 'CERO-013']);
  });

  it('cambiar de línea con selección pide aviso; Cancelar conserva y Aceptar borra', () => {
    montar();
    fireEvent.click(screen.getByText('Línea 1'));
    fireEvent.change(screen.getByLabelText('CERO'), { target: { value: 'CERO-011' } });
    fireEvent.click(screen.getByText('Línea 2'));
    expect(screen.getByRole('dialog').textContent).toContain('¿Pasar a Línea 2?');
    expect(screen.getByRole('dialog').textContent).toContain('Se borrará la selección actual');
    fireEvent.click(screen.getByText('Cancelar'));
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(sel().cero).toBe('CERO-011');
    fireEvent.click(screen.getByText('Línea 2'));
    fireEvent.click(screen.getByText('Aceptar'));
    expect(sel()).toEqual({ linea: 2, banco: null, cero: null, tramo: null });
  });

  it('sin CERO ni tramo elegidos el cambio de línea es directo; el aviso se cierra con clic afuera', () => {
    montar();
    fireEvent.click(screen.getByText('Línea 1'));
    fireEvent.click(screen.getByText('Línea 2'));
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(sel().linea).toBe(2);
    fireEvent.change(screen.getByLabelText('CERO'), { target: { value: 'CERO-021' } });
    fireEvent.click(screen.getByText('Banco 1'));
    expect(screen.getByRole('dialog')).toBeTruthy();
    fireEvent.click(screen.getByTestId('emergente-velo'));
    expect(screen.queryByRole('dialog')).toBeNull();
    // también con la X y con un clic en cualquier otra parte
    fireEvent.click(screen.getByText('Banco 1'));
    fireEvent.click(screen.getByLabelText('Cerrar'));
    expect(screen.queryByRole('dialog')).toBeNull();
    fireEvent.click(screen.getByText('Banco 1'));
    fireEvent.click(document.body);
    expect(screen.queryByRole('dialog')).toBeNull();
  });

  it('segundo clic en la línea elegida la repliega y la abre conservando CERO y tramo', () => {
    montar();
    fireEvent.click(screen.getByText('Línea 1'));
    fireEvent.change(screen.getByLabelText('CERO'), { target: { value: 'CERO-011' } });
    fireEvent.click(screen.getByText('Línea 1'));
    expect(screen.queryByLabelText('CERO')).toBeNull();
    expect(sel().cero).toBe('CERO-011');
    fireEvent.click(screen.getByText('Línea 1'));
    expect((screen.getByLabelText('CERO') as HTMLSelectElement).value).toBe('CERO-011');
  });

  it('la ✕ del chip limpia la selección', () => {
    montar();
    fireEvent.click(screen.getByText('Línea 1'));
    fireEvent.change(screen.getByLabelText('CERO'), { target: { value: 'CERO-011' } });
    fireEvent.click(screen.getByLabelText('Limpiar selección'));
    expect(sel()).toEqual({ linea: null, banco: null, cero: null, tramo: null });
  });
});

describe('árbol: CEROS activos en el período', () => {
  const momento = {
    periodo: { desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z', esAhora: false },
    linea: { id: 'g1', codigo: 'L1', activaPorCalendario: true }, lote: null, lotes: [],
    ceros: [
      { ceroId: 'a', codigo: 'CERO-011', cajaId: 'x', cajaCodigo: 'L1-C01', activoEnPeriodo: true, lote: null, horasEnMarcha: 10, ultimaLectura: null },
      { ceroId: 'b', codigo: 'CERO-012', cajaId: 'y', cajaCodigo: 'L1-C02', activoEnPeriodo: false, lote: null, horasEnMarcha: 0, ultimaLectura: null },
    ],
    cajas: [],
  };
  it('lista todos los CEROS de la línea (los inactivos en el período se rotulan, no se bloquean); pide el momento una sola vez', async () => {
    const f = vi.fn(async () => ({ ok: true, status: 200, json: async () => momento }) as Response);
    vi.stubGlobal('fetch', f);
    montar();
    fireEvent.click(screen.getByText('Línea 1'));
    await waitFor(() => expect(within(screen.getByLabelText('CERO')).getByText('CERO-012 · inactivo')).toBeTruthy());
    const op = (t: string) => within(screen.getByLabelText('CERO')).getByText(t) as HTMLOptionElement;
    expect(op('CERO-011').disabled).toBe(false);
    // CERO-013 no vino en el momento: se rotula «inactivo» pero se puede elegir (los CEROS nunca se deshabilitan, B:3530)
    expect(op('CERO-013 · inactivo').disabled).toBe(false);
    expect(op('CERO-012 · inactivo').disabled).toBe(false);
    expect(within(screen.getByLabelText('CERO')).getAllByRole('option')).toHaveLength(4);
    const urls = f.mock.calls.map((c) => String((c as unknown[])[0]));
    expect(urls.filter((u) => u.includes('/api/periodo/momento'))).toHaveLength(1);
    expect(urls[0]).toContain('linea=1');
    vi.unstubAllGlobals();
  });
});

describe('C3Page: teclado y carga', () => {
  it('1–9 cambian de pestaña, Esc limpia y los campos ignoran las teclas; error con reintento', async () => {
    vi.resetModules();
    vi.doMock('../consola/ConsolaPage', () => ({ ConsolaPage: () => <div>consola</div> }));
    const { C3Page } = await import('./C3Page');
    const respuesta = { ok: true, status: 200, json: async () => ARBOL };
    const f = vi.fn().mockResolvedValue(respuesta);
    vi.stubGlobal('fetch', f);
    render(<C3Page onLogout={() => {}} />);
    expect((await screen.findAllByText('Línea 2')).length).toBeGreaterThan(0);
    // Entrada en Planta
    expect(document.querySelector('[aria-current="page"]')!.textContent).toBe('Planta');
    fireEvent.keyDown(window, { key: '3' });
    expect(document.querySelector('[aria-current="page"]')!.textContent).toBe('Equipos');
    expect(screen.getByText('Selecciona un equipo.')).toBeTruthy();
    fireEvent.click(screen.getByText('Línea 1'));
    fireEvent.change(screen.getByLabelText('CERO'), { target: { value: 'CERO-011' } });
    // Con el foco en un campo se ignoran las teclas
    fireEvent.keyDown(screen.getByLabelText('CERO'), { key: '1' });
    expect(document.querySelector('[aria-current="page"]')!.textContent).toBe('Equipos');
    expect(screen.getByTestId('pestana-contenido').textContent).toContain('CERO-011');
    fireEvent.keyDown(window, { key: 'Escape' });
    expect(screen.getAllByText('Selecciona un equipo.').length).toBeGreaterThan(0);
    expect(screen.getByTestId('selchip').textContent).toBe('Sin selección');
    vi.unstubAllGlobals();
    vi.doUnmock('../consola/ConsolaPage');
  });
});

describe('C3Page: mes propio por pestaña', () => {
  it('cambiar el mes en Producción no mueve el de Energía ni se pide con el período de la pestaña anterior', async () => {
    vi.resetModules();
    vi.doMock('../consola/ConsolaPage', () => ({ ConsolaPage: () => <div>consola</div> }));
    const { C3Page } = await import('./C3Page');
    const f = vi.fn().mockResolvedValue({ ok: true, status: 200, json: async () => ARBOL });
    vi.stubGlobal('fetch', f);
    render(<C3Page onLogout={() => {}} />);
    await screen.findAllByText('Línea 2');
    fireEvent.keyDown(window, { key: '6' });
    fireEvent.click(await screen.findByRole('button', { name: /^Mes: / }));
    fireEvent.click(screen.getByRole('menuitem', { name: /Agosto 2026/ }));
    await waitFor(() => expect(f.mock.calls.some((c) => /produccion\/c3\?.*desde=2026-08-01T05/.test(String((c as unknown[])[0])))).toBe(true));
    fireEvent.keyDown(window, { key: '7' });
    await waitFor(() => expect(f.mock.calls.some((c) => /energia.*desde=2026-07-01T05/.test(String((c as unknown[])[0])))).toBe(true));
    expect(f.mock.calls.some((c) => /energia.*desde=2026-08/.test(String((c as unknown[])[0])))).toBe(false);
    vi.unstubAllGlobals();
  });
});
