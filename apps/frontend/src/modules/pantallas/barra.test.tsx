import { construirPermisos, ContextoPermisos, SIN_PERMISO } from '../auth/permisos';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';

const admin = vi.hoisted(() => ({ valor: false }));
vi.mock('../consola/puedeVerConsola', async (orig) => ({ ...(await orig<typeof import('../consola/puedeVerConsola')>()), puedeVerConsola: () => admin.valor }));
vi.mock('../auth/auth.service', async (orig) => ({ ...(await orig<typeof import('../auth/auth.service')>()), leerSesion: () => ({ username: 'ana', rol: admin.valor ? ['ADMINISTRADOR'] : ['OPERADOR'] }) }));

import { PantallasPage } from './PantallasPage';
import { CLAVE_TEMA } from '../consola/tema';

const ARBOL = { actualizado: '2026-12-09T15:00:00Z', lineas: [], fuera: [] };
const ESPACIO = { datosUsadosMb: 1, datosArchivoMb: 1, logUsadosMb: 1, logArchivoMb: 1, discoTotalMb: null, discoLibreMb: null, reservaMb: 0, capacidadMb: 10240, porcentaje: 26, limite: 'LIMITE_10GB', umbralPct: 80, ultimaCompilacion: null, ultimaPurgaUtc: null };

beforeEach(() => {
  localStorage.clear();
  vi.stubGlobal('fetch', vi.fn(async (url: string) => ({ ok: true, status: 200, json: async () => (String(url).includes('/api/admin/espacio') ? ESPACIO : ARBOL) }) as Response));
});
afterEach(() => { cleanup(); vi.unstubAllGlobals(); });

const AREAS = { LINEAS: 'VER', MANTENIMIENTO: 'VER', INSUMOS_GAS: 'VER' } as const;
const PEST = ['DASHBOARD', 'PLANTA', 'EQUIPOS', 'BANDEJA', 'MANTENIMIENTO', 'PRODUCCION', 'ENERGIA', 'RED', 'GRAFICAS', 'ADMINISTRACION'];
const conPermisos = (ui: React.ReactElement) => {
  const r = construirPermisos({ esAdmin: admin.valor, verCostos: admin.valor, areas: AREAS, niveles: Object.fromEntries(PEST.map((p) => [p, admin.valor || (p !== 'GRAFICAS' && p !== 'ADMINISTRACION') ? 'EDITAR' : 'NO'])) as never });
  return <ContextoPermisos.Provider value={r}>{ui}</ContextoPermisos.Provider>;
};
const montar = () => render(conPermisos(<PantallasPage onLogout={() => {}} />));
const pestanaDash = () => fireEvent.click(screen.getByRole('button', { name: /Dashboard/ }));

describe('barra superior de las pantallas', () => {
  const abrirMenu = () => fireEvent.click(screen.getByRole('button', { name: 'Menú de usuario' }));

  it('sin anillos ni Movimiento en la barra, ni Usuarios; el nombre está en el menú, no suelto', async () => {
    admin.valor = true;
    montar();
    pestanaDash();
    await screen.findByTestId('dashboard-pantallas');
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

  it('el menú indica el modo al que se cambia, alterna toda la pantalla y lo recuerda', () => {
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
    render(conPermisos(<PantallasPage onLogout={salir} />));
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

describe('pestañas según permisos (contrato por perfil)', () => {
  const OP = ['DASHBOARD', 'PLANTA', 'EQUIPOS', 'PRODUCCION', 'ENERGIA', 'RED'];
  const TODO = ['DASHBOARD', 'PLANTA', 'EQUIPOS', 'BANDEJA', 'MANTENIMIENTO', 'PRODUCCION', 'ENERGIA', 'RED', 'GRAFICAS'];
  const PERFILES: { perfil: string; ver: string[]; editar: string[]; texto: string[] }[] = [
    { perfil: 'TECNICO_OPERATIVO', ver: OP, editar: [], texto: ['Dashboard', 'Equipos', 'Planta', 'Producción', 'Energía y costos', 'Red y nodos'] },
    { perfil: 'TECNICO', ver: [...OP, 'MANTENIMIENTO', 'BANDEJA'], editar: ['BANDEJA'], texto: ['Dashboard', 'Equipos', 'Bandeja', 'Mantenimiento', 'Planta', 'Producción', 'Energía y costos', 'Red y nodos'] },
    { perfil: 'ING_MANTENIMIENTO', ver: TODO, editar: [], texto: ['Dashboard', 'Equipos', 'Bandeja', 'Mantenimiento', 'Planta', 'Producción', 'Energía y costos', 'Red y nodos', 'Gráficas'] },
    { perfil: 'DIRECTOR_PRODUCCION', ver: ['DASHBOARD', 'PLANTA', 'EQUIPOS', 'ENERGIA', 'RED', 'GRAFICAS', 'BANDEJA', 'PRODUCCION'], editar: ['PRODUCCION'], texto: ['Dashboard', 'Equipos', 'Bandeja', 'Planta', 'Producción', 'Energía y costos', 'Red y nodos', 'Gráficas'] },
    { perfil: 'GERENTE', ver: TODO, editar: [], texto: ['Dashboard', 'Equipos', 'Bandeja', 'Mantenimiento', 'Planta', 'Producción', 'Energía y costos', 'Red y nodos', 'Gráficas'] },
  ];
  const con = (ver: string[], editar: string[] = [], areas: Record<string, 'NO' | 'VER' | 'EDITAR'> = AREAS) => {
    const niveles = Object.fromEntries(PEST.map((p) => [p, editar.includes(p) ? 'EDITAR' : ver.includes(p) ? 'VER' : 'NO'])) as never;
    return render(<ContextoPermisos.Provider value={construirPermisos({ esAdmin: false, verCostos: false, niveles, areas })}><PantallasPage onLogout={() => {}} /></ContextoPermisos.Provider>);
  };
  const botones = () => Array.from(screen.getByRole('navigation', { name: 'Pestañas' }).querySelectorAll('button'));
  const nombres = () => botones().filter((b) => b.getAttribute('aria-disabled') !== 'true').map((b) => b.textContent);
  const arbol = () => screen.getByRole('complementary', { name: 'Árbol de la planta' });
  const actual = () => screen.getByRole('navigation', { name: 'Pestañas' }).querySelector('[aria-current="page"]')?.textContent;

  for (const { perfil, ver, editar, texto } of PERFILES) {
    it(`${perfil}: solo abre sus pestañas; las demás van en gris en su lugar (sin Administración)`, () => {
      con(ver, editar);
      expect(nombres()).toEqual(texto);
      expect(botones().map((b) => b.textContent)).toEqual(['Dashboard', 'Equipos', 'Bandeja', 'Mantenimiento', 'Planta', 'Producción', 'Energía y costos', 'Red y nodos', 'Gráficas']);
    });
  }

  it('una pestaña prohibida no se abre con el teclado ni con el ratón; la tecla es el lugar en la barra', () => {
    con(PERFILES[3].ver, PERFILES[3].editar);
    fireEvent.keyDown(window, { key: '6' });
    expect(actual()).toBe('Producción');
    fireEvent.keyDown(window, { key: '4' });
    expect(actual()).toBe('Producción');
    const mant = screen.getByRole('button', { name: 'Mantenimiento' });
    expect(mant.title).toBe(SIN_PERMISO);
    fireEvent.click(mant);
    expect(actual()).toBe('Producción');
  });

  it('árbol sin LINEAS ni gas: en gris, sin conteos ni líneas ni señales; Mantenimiento sigue', async () => {
    con(['MANTENIMIENTO'], [], { MANTENIMIENTO: 'VER' });
    await waitFor(() => expect(arbol().textContent).toContain('Líneas de esmaltado'));
    const gris = (n: string) => [...arbol().querySelectorAll('button')].find((b) => b.textContent!.replace('▶', '').startsWith(n))!;
    expect(gris('Líneas de esmaltado').getAttribute('aria-disabled')).toBe('true');
    expect(gris('Líneas de esmaltado').textContent).toBe('Líneas de esmaltado');
    expect(gris('Mantenimiento').getAttribute('aria-disabled')).toBeNull();
    expect(screen.queryByText('Todas las líneas')).toBeNull();
    expect(screen.queryByText('SEÑALES')).toBeNull();
    fireEvent.click(gris('Insumos de gas'));
    expect(screen.queryByRole('navigation', { name: 'Estación de gas' })).toBeNull();
  });

  it('usuario de planta con gas en VER: entra a la estación sin «Cisterna y consumo» y con salida', async () => {
    con(['DASHBOARD']);
    await waitFor(() => expect(arbol().textContent).toContain('Insumos de gas'));
    fireEvent.click(screen.getByRole('button', { name: 'Insumos de gas' }));
    expect(screen.getByRole('navigation', { name: 'Estación de gas' })).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Cisterna y consumo' })).toBeNull();
    expect(screen.getByTitle('Volver a Dashboard')).toBeTruthy();
  });

  it('si Dashboard no está permitido entra a la primera visible', () => {
    con(['EQUIPOS', 'RED']);
    expect(nombres()).toEqual(['Equipos', 'Red y nodos']);
    expect(actual()).toBe('Equipos');
  });

  it('sin ninguna pestaña: aviso y sin barra', () => {
    con([], [], {});
    expect(screen.getByText('Tu usuario no tiene pestañas asignadas.')).toBeTruthy();
    expect(screen.queryByRole('navigation', { name: 'Pestañas' })).toBeNull();
  });

  it('los botones de salto a una pestaña prohibida se ocultan por [data-sin]', () => {
    const { container } = con(['DASHBOARD', 'BANDEJA']);
    expect(container.querySelector('[data-sin]')?.getAttribute('data-sin')).toContain('equipos');
    expect(container.querySelector('[data-sin]')?.getAttribute('data-sin')).not.toContain('bandeja');
  });
});
