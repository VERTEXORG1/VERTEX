import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, fireEvent, render, screen } from '@testing-library/react';
import { construirPermisos, ContextoPermisos, SIN_PERMISO } from '../auth/permisos';
import { PantallasPage } from './PantallasPage';
import { bloquearAnotaciones, crearPuente } from './gasPuente';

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
  it('entra en la estación: el árbol completo, solo «Insumos de gas» activo, sin volver ni «Cisterna y consumo»', async () => {
    const { container } = montar();
    await pasar(100);
    expect(screen.queryByText('Tu usuario no tiene pestañas asignadas.')).toBeNull();
    const arbol = screen.getByRole('complementary', { name: 'Árbol de la planta' });
    const nodos = [...arbol.querySelectorAll('button[aria-pressed]')].map((b) => b.textContent!.replace('▶', ''));
    expect(nodos).toEqual(['Insumos de gas', 'Tanque 1', 'Tanque 2', 'Tanque 3', 'Tanque 4', 'Tanque 5', 'Bombas', 'Regulación', 'Descargue', 'Cámaras']);
    const grises = [...arbol.querySelectorAll('button[aria-disabled="true"]')] as HTMLButtonElement[];
    expect(grises.map((b) => b.textContent)).toEqual(['Preparación de pasta', 'Preparación de esmalte', 'Prensas', 'Líneas de esmaltado', 'Hornos', 'Selección y empaque', 'Mantenimiento']);
    expect(grises.every((b) => b.title === SIN_PERMISO)).toBe(true);
    expect(container.querySelector('button[title^="Volver a"]')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Cisterna y consumo' })).toBeNull();
    const barra = screen.getByRole('navigation', { name: 'Estación de gas' });
    expect([...barra.querySelectorAll('button')].map((b) => b.textContent)).toEqual(['Alarmas', 'Resumen', 'Datos generales', 'Todos los tanques', 'Por dentro', 'Aislar', 'Recircular', 'Opciones']);
    expect(screen.queryByRole('navigation', { name: 'Pestañas' })).toBeNull();
    fireEvent.keyDown(window, { key: 'Escape' });
    fireEvent.keyDown(window, { key: '1' });
    expect(screen.getByRole('navigation', { name: 'Estación de gas' })).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Menú de usuario' }));
    expect(screen.getAllByRole('menuitem').map((m) => m.textContent)).toEqual(['Modo oscuro', 'Cerrar sesión']);
  });

  it('con gas en EDITAR, los nueve botones en orden', async () => {
    montar('EDITAR');
    await pasar(100);
    const barra = screen.getByRole('navigation', { name: 'Estación de gas' });
    expect([...barra.querySelectorAll('button')].map((b) => b.textContent)).toEqual(['Alarmas', 'Resumen', 'Datos generales', 'Todos los tanques', 'Por dentro', 'Aislar', 'Recircular', 'Cisterna y consumo', 'Opciones']);
  });

  it('solo pide el pase y la versión de la estación', async () => {
    montar();
    await pasar(100);
    await pasar(65_000);
    expect(new Set(pedidas)).toEqual(new Set(['/api/gas/pase', '/api/gas/version']));
  });

  it('con gas en EDITAR tiene «Cisterna y consumo»', async () => {
    montar('EDITAR');
    await pasar(100);
    expect(screen.getByRole('button', { name: 'Cisterna y consumo' })).toBeTruthy();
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

describe('puente con la maqueta: guías y botones de tanque', () => {
  /** Maqueta mínima en ventana ancha: el menú de guías se llena al pulsar «Aislar», sin T1 */
  const maqueta = () => {
    const d = document.implementation.createHTMLDocument('maqueta');
    d.body.innerHTML = '<div id="arriba"></div><div id="panel" hidden></div><div id="n-mandos"></div><nav id="vistas"><button>General</button><button>T1</button><button>T3</button></nav>'
      + '<nav id="guias"><button data-menu="aislar">Aislar</button><div id="g-menu"></div></nav>';
    Object.defineProperty(d, 'defaultView', { value: { matchMedia: () => ({ matches: true, addEventListener: () => {}, removeEventListener: () => {} }) } });
    const guias: string[] = [];
    d.querySelector<HTMLElement>('[data-menu]')!.onclick = () => {
      d.getElementById('g-menu')!.innerHTML = '<button data-t="T3">T3</button>';
      d.querySelector<HTMLElement>('#g-menu button')!.onclick = () => guias.push('T3');
    };
    const avisos = { alUsar: () => {}, alPulsar: () => {}, alNueva: () => {}, alCambiar: () => {} };
    return { d, guias, puente: crearPuente({ contentDocument: d } as unknown as HTMLIFrameElement, true, avisos) };
  };

  it('«Aislar» y un tanque del árbol pulsa la guía de ese tanque; T1 no empieza nada', () => {
    const { guias, puente } = maqueta();
    puente.accion({ guia: 'aislar' });
    puente.accion({ tanque: 'T1' });
    expect(guias).toEqual([]);
    puente.accion({ tanque: 'T3' });
    expect(guias).toEqual(['T3']);
  });

  it('T1 a T5 van al contenedor de la dona y soltar() devuelve #vistas a su sitio', () => {
    const { d, puente } = maqueta();
    const vistas = d.getElementById('vistas')!;
    expect(vistas.parentElement!.id).toBe('n-mandos');
    puente.soltar();
    expect(vistas.parentElement).toBe(d.body);
    expect(vistas.nextElementSibling!.id).toBe('guias');
    expect(d.querySelector('[data-vertex-oculto]')).toBeNull();
  });
});


describe('conexión de la estación', () => {
  it('está puesta mientras gas está abierto, con el permiso, y se quita al salir', async () => {
    const vista = montar('VER');
    await pasar(100);
    expect(window.VERTEX_GLP).toMatchObject({ puedeEditar: false });
    vista.unmount();
    expect(window.VERTEX_GLP).toBeUndefined();
  });
});
