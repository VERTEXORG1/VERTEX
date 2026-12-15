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
  const abrirMenu = () => fireEvent.click(screen.getByRole('button', { name: 'Menú de usuario' }));

  it('sin anillos ni Movimiento en la barra, ni Usuarios; el nombre está en el menú, no suelto', async () => {
    admin.valor = true;
    montar();
    pestanaDash();
    await screen.findByTestId('dashboard-c3');
    expect(screen.queryByTestId('anillo-bateria')).toBeNull();
    expect(screen.queryByTestId('anillo-disco')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Movimiento' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Usuarios' })).toBeNull();
    expect(screen.queryByTestId('usuario-sesion')).toBeNull();
    abrirMenu();
    expect(screen.getByTestId('usuario-sesion').textContent).toBe('ana');
  });

  it('las pestañas son botones parejos: misma clase y rejilla de columnas iguales', () => {
    admin.valor = true;
    montar();
    const nav = screen.getByRole('navigation', { name: 'Pestañas' });
    const botones = Array.from(nav.querySelectorAll('button'));
    expect(botones.length).toBe(10);
    expect(new Set(botones.map((b) => b.className.split(' ')[0])).size).toBe(1);
    expect(nav.style.gridTemplateColumns).toBe('repeat(10, minmax(0, 1fr))');
  });

  it('«Actualizado» y su fecha van dentro del menú de usuario, no sueltos en la cabecera', async () => {
    admin.valor = false;
    montar();
    await waitFor(() => expect(screen.queryByText(/Cargando/)).toBeNull());
    expect(screen.queryByTestId('actualizado')).toBeNull();
    abrirMenu();
    expect((await screen.findByTestId('actualizado')).textContent).toMatch(/^Actualizado \S/);
  });

  it('el menú abre, se cierra con clic afuera y con Esc, con roles accesibles', () => {
    admin.valor = false;
    montar();
    const btn = screen.getByRole('button', { name: 'Menú de usuario' });
    expect(btn.getAttribute('aria-haspopup')).toBe('menu');
    expect(btn.getAttribute('aria-expanded')).toBe('false');
    expect(screen.queryByRole('menu')).toBeNull();
    fireEvent.click(btn);
    expect(btn.getAttribute('aria-expanded')).toBe('true');
    expect(screen.getByRole('menu')).toBeTruthy();
    expect(screen.getAllByRole('menuitem').map((m) => m.textContent)).toEqual(['Modo oscuro', 'Cerrar sesión']);
    fireEvent.mouseDown(document.body);
    expect(screen.queryByRole('menu')).toBeNull();
    fireEvent.click(btn);
    fireEvent.keyDown(window, { key: 'Escape' });
    expect(screen.queryByRole('menu')).toBeNull();
  });

  it('el menú indica el modo al que se cambia, alterna todo el C3 y lo recuerda', () => {
    admin.valor = false;
    const { container } = montar();
    const raiz = container.firstElementChild as HTMLElement;
    expect(raiz.dataset.tema).toBe('claro');
    abrirMenu();
    fireEvent.click(screen.getByRole('menuitem', { name: 'Modo oscuro' }));
    expect(raiz.dataset.tema).toBe('oscuro');
    expect(localStorage.getItem(CLAVE_TEMA)).toBe('oscuro');
    expect(screen.queryByRole('menu')).toBeNull();
    abrirMenu();
    act(() => { fireEvent.click(screen.getByRole('menuitem', { name: 'Modo claro' })); });
    expect(raiz.dataset.tema).toBe('claro');
  });

  it('Cerrar sesión, desde el menú, llama a la salida', () => {
    admin.valor = false;
    const salir = vi.fn();
    render(<C3Page onLogout={salir} />);
    abrirMenu();
    fireEvent.click(screen.getByRole('menuitem', { name: 'Cerrar sesión' }));
    expect(salir).toHaveBeenCalled();
  });

  it('Señales: el administrador ve «Espacio de la base» en vez de «CERO en marcha»', async () => {
    admin.valor = true;
    montar();
    await waitFor(() => expect(screen.getByTestId('fila-espacio').textContent).toContain('26 % · 74 % libre'));
    expect(screen.queryByText('CERO en marcha')).toBeNull();
  });

  it('Señales: los demás roles siguen viendo «CERO en marcha»', async () => {
    admin.valor = false;
    montar();
    await screen.findByText('CERO en marcha');
    expect(screen.queryByTestId('fila-espacio')).toBeNull();
  });
});
