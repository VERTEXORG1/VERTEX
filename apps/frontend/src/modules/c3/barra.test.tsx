import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';

const admin = vi.hoisted(() => ({ valor: false }));
vi.mock('../consola/puedeVerConsola', async (orig) => ({ ...(await orig<typeof import('../consola/puedeVerConsola')>()), puedeVerConsola: () => admin.valor }));
vi.mock('../auth/auth.service', async (orig) => ({ ...(await orig<typeof import('../auth/auth.service')>()), leerSesion: () => ({ username: 'ana', rol: admin.valor ? ['ADMINISTRADOR'] : ['OPERADOR'] }) }));

import { C3Page } from './C3Page';
import { CLAVE_TEMA } from '../consola/tema';

const ARBOL = { actualizado: '2026-12-09T15:00:00Z', lineas: [], fuera: [] };
const ESPACIO = { datosUsadosMb: 1, datosArchivoMb: 1, logUsadosMb: 1, logArchivoMb: 1, discoTotalMb: null, discoLibreMb: null, reservaMb: 0, capacidadMb: 10240, porcentaje: 26, limite: 'LIMITE_10GB', umbralPct: 80, ultimaCompilacion: null, ultimaPurgaUtc: null };

beforeEach(() => {
  localStorage.clear();
  vi.stubGlobal('fetch', vi.fn(async (url: string) => ({ ok: true, status: 200, json: async () => (String(url).includes('/api/admin/espacio') ? ESPACIO : ARBOL) }) as Response));
});
afterEach(() => { cleanup(); vi.unstubAllGlobals(); });

const montar = () => render(<C3Page onLogout={() => {}} />);
const pestanaDash = () => fireEvent.click(screen.getByRole('button', { name: /Dashboard/ }));

describe('barra superior de C3', () => {
  it('los anillos de Batería y Disco no existen para un usuario que no es administrador', async () => {
    admin.valor = false;
    montar();
    pestanaDash();
    await screen.findByTestId('dashboard-c3');
    expect(screen.queryByTestId('anillo-bateria')).toBeNull();
    expect(screen.queryByTestId('anillo-disco')).toBeNull();
    expect(screen.queryByText(/BATERÍA/)).toBeNull();
  });

  it('el administrador ve Disco (26 % usado) y Batería «pendiente» sin CERO', async () => {
    admin.valor = true;
    montar();
    pestanaDash();
    await waitFor(() => expect(screen.getByTestId('anillo-disco').textContent).toContain('74 % libre'));
    expect(screen.getByTestId('anillo-bateria').textContent).toContain('pendiente');
  });

  it('el botón de tema alterna claro/oscuro en todo el C3 y lo recuerda', () => {
    admin.valor = false;
    const { container } = montar();
    const raiz = container.firstElementChild as HTMLElement;
    expect(raiz.dataset.tema).toBe('claro');
    fireEvent.click(screen.getByRole('button', { name: /Claro/ }));
    expect(raiz.dataset.tema).toBe('oscuro');
    expect(localStorage.getItem(CLAVE_TEMA)).toBe('oscuro');
    expect(screen.getByRole('button', { name: /Oscuro/ })).toBeTruthy();
    act(() => { fireEvent.click(screen.getByRole('button', { name: /Oscuro/ })); });
    expect(raiz.dataset.tema).toBe('claro');
  });

  it('Movimiento apaga y enciende las animaciones', () => {
    admin.valor = false;
    const { container } = montar();
    const raiz = container.firstElementChild as HTMLElement;
    const antes = raiz.dataset.movimiento;
    fireEvent.click(screen.getByRole('button', { name: 'Movimiento' }));
    expect(raiz.dataset.movimiento).not.toBe(antes);
    fireEvent.click(screen.getByRole('button', { name: 'Movimiento' }));
    expect(raiz.dataset.movimiento).toBe(antes);
  });
});
