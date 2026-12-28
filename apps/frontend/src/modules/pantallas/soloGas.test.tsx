import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, fireEvent, render, screen } from '@testing-library/react';
import { construirPermisos, ContextoPermisos, SIN_PERMISO } from '../auth/permisos';
import { PantallasPage } from './PantallasPage';
import { bloquearAnotaciones } from './gasPuente';

let pedidas: string[] = [];
beforeEach(() => {
  localStorage.clear();
  pedidas = [];
  vi.useFakeTimers();
  vi.stubGlobal('fetch', vi.fn(async (url: string) => {
    pedidas.push(new URL(String(url), 'http://x').pathname);
    return { ok: true, status: 200, json: async () => ({ url: 'about:blank', version: 1 }) } as Response;
  }));
});
afterEach(() => { cleanup(); vi.useRealTimers(); vi.unstubAllGlobals(); });

const montar = (gas: 'NO' | 'VER' | 'EDITAR' = 'VER', otras: Record<string, 'NO' | 'VER' | 'EDITAR'> = {}) =>
  render(
    <ContextoPermisos.Provider value={construirPermisos({ esAdmin: false, verCostos: false, niveles: { DASHBOARD: 'NO' }, areas: { INSUMOS_GAS: gas, ...otras } })}>
      <PantallasPage onLogout={() => {}} />
    </ContextoPermisos.Provider>,
  );
const pasar = (ms: number) => act(async () => { await vi.advanceTimersByTimeAsync(ms); });

describe('usuario que solo puede ver la estación de GLP', () => {
  it('entra en la estación: el árbol completo, solo «Insumos de gas» activo, sin volver ni «Llegó cisterna»', async () => {
    const { container } = montar();
    await pasar(100);
    expect(screen.queryByText('Tu usuario no tiene pestañas asignadas.')).toBeNull();
    const arbol = screen.getByRole('complementary', { name: 'Árbol de la planta' });
    const nodos = [...arbol.querySelectorAll('button[aria-pressed]')].map((b) => b.textContent!.replace('▶', ''));
    expect(nodos).toEqual(['Insumos de gas', 'Toda la estación', 'Tanque 1', 'Tanque 2', 'Tanque 3', 'Tanque 4', 'Tanque 5', 'Bombas', 'Regulación', 'Descargue']);
    const grises = [...arbol.querySelectorAll('button[aria-disabled="true"]')] as HTMLButtonElement[];
    expect(grises.map((b) => b.textContent)).toEqual(['Preparación de pasta', 'Preparación de esmalte', 'Prensas', 'Líneas de esmaltado', 'Hornos', 'Selección y empaque', 'Semielaborados', 'Mantenimiento']);
    expect(grises.every((b) => b.title === SIN_PERMISO)).toBe(true);
    expect(container.querySelector('button[title^="Volver a"]')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Llegó cisterna' })).toBeNull();
    expect(screen.getByRole('button', { name: 'Simulador' })).toBeTruthy();
    expect(screen.queryByRole('navigation', { name: 'Pestañas' })).toBeNull();
    fireEvent.keyDown(window, { key: 'Escape' });
    fireEvent.keyDown(window, { key: '1' });
    expect(screen.getByRole('navigation', { name: 'Estación de gas' })).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Menú de usuario' }));
    expect(screen.getAllByRole('menuitem').map((m) => m.textContent)).toEqual(['Modo oscuro', 'Cerrar sesión']);
  });

  it('solo pide el pase y la versión de la estación', async () => {
    montar();
    await pasar(100);
    await pasar(65_000);
    expect(new Set(pedidas)).toEqual(new Set(['/api/gas/pase', '/api/gas/version']));
  });

  it('con gas en EDITAR tiene «Llegó cisterna»', async () => {
    montar('EDITAR');
    await pasar(100);
    expect(screen.getByRole('button', { name: 'Llegó cisterna' })).toBeTruthy();
  });

  it('con área de planta pero sin ninguna pestaña también abre la estación, sin pedir la planta', async () => {
    montar('VER', { LINEAS: 'EDITAR' });
    await pasar(100);
    expect(screen.getByRole('navigation', { name: 'Estación de gas' })).toBeTruthy();
    expect(pedidas).toEqual(['/api/gas/pase']);
  });

  it('sin área ni pestaña: el aviso, sin pedir nada', async () => {
    montar('NO');
    await pasar(100);
    expect(screen.getByText('Tu usuario no tiene pestañas asignadas.')).toBeTruthy();
    expect(pedidas).toEqual([]);
  });

  it('dentro de la maqueta, lo que anota queda oculto y sin efecto, también lo dibujado después', () => {
    const d = document.implementation.createHTMLDocument('maqueta');
    const marco = { contentDocument: d } as unknown as HTMLIFrameElement;
    bloquearAnotaciones(marco);
    bloquearAnotaciones(marco);
    expect(d.querySelectorAll('#vx-consulta').length).toBe(1);
    d.body.innerHTML = '<button class="c-anota"><b>Anotar lectura</b></button><button id="t-llego">Llegó cisterna</button><button id="b-interior">Vista</button>';
    const clics: string[] = [];
    d.querySelectorAll('button').forEach((b) => { b.onclick = () => clics.push(b.id || b.className); });
    d.querySelectorAll<HTMLElement>('.c-anota b, #t-llego, #b-interior').forEach((x) => x.click());
    expect(clics).toEqual(['b-interior']);
  });
});
