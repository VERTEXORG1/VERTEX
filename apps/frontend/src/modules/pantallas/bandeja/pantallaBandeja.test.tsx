import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { ArbolData } from '../../../contracts/arbol';
import { PantallaBandeja } from '../PantallaBandeja';
import { FranjaProvider, RanuraFranja } from '../franja';
import { SIN_SELECCION, SeleccionProvider } from '../seleccion';
import type { Seleccion } from '../seleccion';
import { fetchBandeja } from './bandeja.service';

vi.mock('./bandeja.service', () => ({ fetchBandeja: vi.fn(), fetchSerieCaso: vi.fn(), gestionarCaso: vi.fn() }));
vi.mock('../dashboard/equipos.service', () => ({ fetchEquipos: vi.fn().mockResolvedValue([]) }));
vi.mock('../consola/planta.service', () => ({ leerPlanta: vi.fn().mockResolvedValue([]) }));
afterEach(() => { cleanup(); vi.clearAllMocks(); });

const cz = (n: number) => ({ codigo: `CERO-0${n}`, caja_codigo: null, nodo_mac: null, estado: null, lote: null, rssi: null, rssi_ts: null });
const ARBOL: ArbolData = {
  actualizado: '2026-07-31T15:00:00Z',
  lineas: [{ numero: 2, nombre: 'Línea 2', ceros: [cz(15), cz(17)], tramos: [
    { numero: 3, activo: true, caja_codigo: null, nodo_mac: null, equipo_codigo: 'MT-103' },
    { numero: 4, activo: true, caja_codigo: null, nodo_mac: null },
  ] }],
  fuera: [],
};
const VACIA = { periodo: { desde: null, hasta: null }, causas: [], casos: [], pareto: [], verCostos: true };
const pidio = (cero: string) => vi.mocked(fetchBandeja).mock.calls.some((a) => a[0] === 2 && a[3] === cero);
const montar = (inicial: Seleccion) => {
  vi.mocked(fetchBandeja).mockResolvedValue(VACIA);
  return render(<FranjaProvider><RanuraFranja /><SeleccionProvider inicial={inicial}><PantallaBandeja arbol={ARBOL} /></SeleccionProvider></FranjaProvider>);
};

describe('Bandeja con el contenedor de fechas › línea › equipo', () => {
  it('está en la franja, sin el letrero de anomalías, y no elige equipo solo', async () => {
    montar({ ...SIN_SELECCION, linea: 2 });
    const fr = screen.getByTestId('franja-ranura');
    expect(fr.querySelector('[data-testid="caja-equipo"]')).toBeTruthy();
    expect(fr.querySelector('.bjAnom')).toBeNull();
    expect(fr.textContent).toContain('Línea 2');
    expect(fr.querySelector('[data-abrir]')?.textContent).toContain('Elige equipo');
    await waitFor(() => expect(fetchBandeja).toHaveBeenCalled());
    expect(vi.mocked(fetchBandeja).mock.calls.every((c) => c[3] == null)).toBe(true);
  });
  it('con un CERO elegido pide sus anomalías; clic en el fondo lo quita y en una tarjeta no', async () => {
    const { container } = montar({ ...SIN_SELECCION, linea: 2, cero: 'CERO-015' });
    await waitFor(() => expect(pidio('CERO-015')).toBe(true));
    expect(screen.getByTestId('franja-ranura').querySelector('[data-abrir]')?.textContent).toContain('CERO 015');
    fireEvent.click(container.querySelector('.bjCuerpo') as HTMLElement);
    await waitFor(() => expect(screen.getByTestId('franja-ranura').querySelector('[data-abrir]')?.textContent).toContain('Elige equipo'));
  });
  it('un tramo pide con su código MT; sin código, no pide la lista de toda la línea', async () => {
    montar({ ...SIN_SELECCION, linea: 2, tramo: 3 });
    await waitFor(() => expect(pidio('MT-103')).toBe(true));
    cleanup();
    vi.clearAllMocks();
    montar({ ...SIN_SELECCION, linea: 2, tramo: 4 });
    await waitFor(() => expect(fetchBandeja).toHaveBeenCalled());
    const cero = vi.mocked(fetchBandeja).mock.calls[0][3];
    expect(cero).toBeTruthy();
    expect(cero).not.toMatch(/^(MT|CERO)-\d+$/);
  });
});
