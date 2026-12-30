import { useState } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import type { ArbolData } from '../../contracts/arbol';
import { ArbolPlanta } from './ArbolPlanta';
import { ultimoMes } from './dash.service';
import { SeleccionProvider, useSeleccion } from './seleccion';

const cero = (n: number, caja: string | null, estado = 'EN_MARCHA') => ({
  codigo: `CERO-0${n}`, caja_codigo: caja, nodo_mac: caja ? `mac-${caja}` : null, estado, lote: null, rssi: -60, rssi_ts: '2026-12-09T15:00:00Z',
});
const tramos = (activos: number, cajas: Record<number, string>) =>
  Array.from({ length: activos }, (_, i) => ({ numero: i + 1, activo: true, caja_codigo: cajas[i + 1] ?? null, nodo_mac: null }));

const ARBOL: ArbolData = {
  actualizado: '2026-12-09T15:00:00Z',
  datosHasta: '2026-08-01T05:00:00Z', // PantallasPage entra con julio
  lineas: [
    { numero: 1, nombre: 'Línea 1', ceros: [cero(11, 'L1-C01'), cero(12, 'L1-C02'), cero(13, 'L1-C02')], tramos: tramos(18, { 3: 'L1-C02', 4: 'L1-C02', 1: 'L1-C01' }) },
    { numero: 2, nombre: 'Línea 2', ceros: [cero(21, 'L2-C01')], tramos: tramos(10, {}) },
  ],
  fuera: [
    { clave: 'BANCO_1', nombre: 'Banco 1', ceros: [cero(50, null, 'INACTIVO')] },
    { clave: 'BANCO_2', nombre: 'Banco 2', ceros: [] },
    { clave: 'DISPONIBLES', nombre: 'Disponibles', ceros: [cero(60, null, 'INACTIVO')] },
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
      <ArbolPlanta arbol={ARBOL} />
      <Sonda />
    </SeleccionProvider>,
  );
const sel = () => JSON.parse(screen.getByTestId('sel').textContent!);

afterEach(cleanup);

const nodo = (n: string) => screen.getByRole('button', { name: new RegExp(`^${n}`) });
const pulsado = (n: string) => nodo(n).getAttribute('aria-pressed') === 'true';
const dia = (n: number, mes = 'julio') => screen.getByRole('button', { name: new RegExp(`^${n} de ${mes}`) });

describe('árbol y selección de las pantallas', () => {
  it('arranca sin selección, con el bloque «Áreas · Planta» y sin recuadro de ruta, ✕, periodo ni calendario', () => {
    montar();
    expect(sel()).toEqual({ linea: null, banco: null, cero: null, tramo: null });
    expect(screen.getByText('Áreas')).toBeTruthy();
    expect(screen.getAllByText('Planta').length).toBeGreaterThan(0);
    expect(screen.queryByTestId('selchip')).toBeNull();
    expect(screen.queryByLabelText('Limpiar selección')).toBeNull();
    expect(screen.queryByLabelText('CERO')).toBeNull();
    expect(screen.queryByText('Mes completo')).toBeNull();
    expect(screen.queryByRole('button', { name: /semestre/i })).toBeNull();
    expect(screen.queryByRole('button', { name: /^(Julio|Diciembre)/ })).toBeNull();
    expect(screen.queryByRole('dialog')).toBeNull();
  });

  it('solo «Líneas de esmaltado» y «Mantenimiento» se despliegan', () => {
    montar();
    const lin = nodo('Líneas de esmaltado');
    expect(lin.getAttribute('aria-expanded')).toBe('true');
    for (let i = 1; i <= 2; i++) expect(nodo(`Línea ${i}`)).toBeTruthy();
    expect(nodo('Todas las líneas')).toBeTruthy();
    fireEvent.click(lin);
    expect(lin.getAttribute('aria-expanded')).toBe('false');
    expect(screen.queryByRole('button', { name: /^Línea 1/ })).toBeNull();
    const mant = nodo('Mantenimiento');
    expect(mant.getAttribute('aria-expanded')).toBe('false');
    expect(screen.queryByRole('button', { name: /^Banco 1/ })).toBeNull();
    fireEvent.click(mant);
    expect(mant.getAttribute('aria-expanded')).toBe('true');
    for (const b of ['Banco 1', 'Banco 2', 'Disponibles']) expect(nodo(b)).toBeTruthy();
  });

  it('un clic elige la línea o el banco; no ofrece CEROS ni Tramos ni se despliega', () => {
    montar();
    const elige = (n: string) => {
      fireEvent.click(nodo(n));
      expect(pulsado(n)).toBe(true);
      expect(nodo(n).hasAttribute('aria-expanded')).toBe(false);
      expect(screen.queryByRole('button', { name: /^(CEROS?|Tramos?)$/ })).toBeNull();
    };
    elige('Línea 1');
    elige('Línea 1');
    // Elegir una línea recoge Mantenimiento; se abre con su clic y elegir un banco recoge las líneas (el árbol abre la rama elegida)
    expect(screen.queryByRole('button', { name: /^Banco 1/ })).toBeNull();
    fireEvent.click(nodo('Mantenimiento'));
    elige('Banco 1');
    elige('Banco 1');
    expect(sel()).toEqual({ linea: null, banco: 'BANCO_1', cero: null, tramo: null });
    expect(screen.queryByRole('button', { name: /^Línea 1/ })).toBeNull();
  });

  it('cambiar de línea es directo (sin aviso) y nunca aparece un número de CERO ni de tramo en el árbol', () => {
    montar();
    fireEvent.click(nodo('Línea 1'));
    fireEvent.click(nodo('Línea 2'));
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(sel()).toEqual({ linea: 2, banco: null, cero: null, tramo: null });
    expect(pulsado('Línea 2')).toBe(true);
    expect(pulsado('Línea 1')).toBe(false);
    expect(document.body.textContent).not.toMatch(/CERO-0\d\d/);
    expect(document.querySelector('select')).toBeNull();
  });

  it('limpiar quita la línea elegida y el árbol vuelve a pedir una línea', () => {
    montar();
    fireEvent.click(nodo('Línea 1'));
    expect(pulsado('Línea 1')).toBe(true);
    fireEvent.click(screen.getByText('limpiar-ext'));
    expect(sel()).toEqual({ linea: null, banco: null, cero: null, tramo: null });
    expect(pulsado('Línea 1')).toBe(false);
    expect(pulsado('Todas las líneas')).toBe(true);
  });
});

describe('árbol: sin letrero de guía', () => {
  it('nunca muestra «Ahora elige una línea»; elegir una línea o «Todas las líneas» la marca', () => {
    montar();
    expect(screen.queryByText(/Ahora elige/)).toBeNull();
    fireEvent.click(nodo('Línea 2'));
    expect(pulsado('Línea 2')).toBe(true);
    fireEvent.click(screen.getByText('limpiar-ext'));
    expect(screen.queryByText(/Ahora elige/)).toBeNull();
    fireEvent.click(nodo('Todas las líneas'));
    expect(screen.queryByText(/Ahora elige/)).toBeNull();
    expect(pulsado('Todas las líneas')).toBe(true);
  });

  it('cambiar de línea no vuelve a pedir nada', () => {
    montar();
    fireEvent.click(nodo('Línea 2'));
    fireEvent.click(nodo('Línea 1'));
    expect(screen.queryByText(/Ahora elige/)).toBeNull();
    expect(pulsado('Línea 1')).toBe(true);
  });
});

describe('fecha inicial y limpiar', () => {
  it('la fecha inicial es el último mes con datos; una lectura a medianoche cierra el día anterior', () => {
    expect(ultimoMes('2026-12-12T05:00:00Z')).toEqual({ desde: '2026-12-01', hasta: '2026-12-11' });
    expect(ultimoMes('2026-12-12T15:20:00Z')).toEqual({ desde: '2026-12-01', hasta: '2026-12-12' });
    expect(ultimoMes('2027-01-01T05:00:00Z')).toEqual({ desde: '2026-12-01', hasta: '2026-12-31' });
  });

  it('cambiar de línea conserva la fecha inicial del árbol; limpiar borra la línea', () => {
    function Rango() {
      const { rango } = useSeleccion();
      return <output data-testid="rg">{`${rango.desde}|${rango.hasta}`}</output>;
    }
    render(<SeleccionProvider rangoInicial={{ desde: '2026-12-01', hasta: '2026-12-11' }}><ArbolPlanta arbol={ARBOL} /><Sonda /><Rango /></SeleccionProvider>);
    expect(screen.getByTestId('rg').textContent).toBe('2026-12-01|2026-12-11');
    fireEvent.click(nodo('Línea 1'));
    fireEvent.click(nodo('Línea 2'));
    expect(screen.getByTestId('rg').textContent).toBe('2026-12-01|2026-12-11');
    expect(sel().linea).toBe(2);
    fireEvent.click(screen.getByText('limpiar-ext'));
    expect(sel().linea).toBeNull();
    expect(screen.getByTestId('rg').textContent).toBe('2026-12-01|2026-12-11');
    expect(screen.queryByText(/Ahora elige/)).toBeNull();
  });
});

describe('PantallasPage: teclado y carga', () => {
  it('1–9 cambian de pestaña, Esc limpia y los campos ignoran las teclas; error con reintento', async () => {
    vi.resetModules();
    vi.doMock('../consola/ConsolaPage', () => ({ ConsolaPage: () => <div>consola</div> }));
    const { PantallasPage } = await import('./PantallasPage');
    const respuesta = { ok: true, status: 200, json: async () => ARBOL };
    const f = vi.fn().mockResolvedValue(respuesta);
    vi.stubGlobal('fetch', f);
    render(<PantallasPage onLogout={() => {}} />);
    expect((await screen.findAllByText('Línea 2')).length).toBeGreaterThan(0);
    // Entrada en Dashboard
    expect(document.querySelector('[aria-current="page"]')!.textContent).toBe('Dashboard');
    fireEvent.keyDown(window, { key: '2' });
    expect(document.querySelector('[aria-current="page"]')!.textContent).toBe('Equipos');
    expect(screen.getByText('Selecciona un equipo')).toBeTruthy();
    fireEvent.click(nodo('Línea 1'));
    expect(pulsado('Línea 1')).toBe(true);
    // Con el foco en un campo se ignoran las teclas
    const campo = document.createElement('input');
    document.body.appendChild(campo);
    campo.focus();
    fireEvent.keyDown(campo, { key: '1' });
    expect(document.querySelector('[aria-current="page"]')!.textContent).toBe('Equipos');
    campo.remove();
    fireEvent.keyDown(window, { key: 'Escape' });
    expect(pulsado('Línea 1')).toBe(false);
    vi.unstubAllGlobals();
    vi.doUnmock('../consola/ConsolaPage');
  });
});

describe('PantallasPage: fecha del árbol y fecha local de la pestaña', () => {
  const arrancar = async () => {
    vi.resetModules();
    vi.doMock('../consola/ConsolaPage', () => ({ ConsolaPage: () => <div>consola</div> }));
    const { PantallasPage } = await import('./PantallasPage');
    const f = vi.fn(async (url: string) => ({
      ok: true,
      status: 200,
      json: async () => (String(url).includes('momento') ? { periodo: { desde: 'x', hasta: 'y', esAhora: false }, ceros: [], cajas: [], lotes: [], linea: null, lote: null } : ARBOL),
    }));
    vi.stubGlobal('fetch', f);
    render(<PantallasPage onLogout={() => {}} />);
    await screen.findAllByText('Línea 2');
    return f;
  };
  const pidio = (f: ReturnType<typeof vi.fn>, re: RegExp) => f.mock.calls.some((c) => re.test(String((c as unknown[])[0])));
  // La fecha local ya no lleva letrero: se reconoce por las fechas que muestra la pestaña (el árbol sigue en julio)
  const letrero = () => screen.queryByText(/solo en esta pestaña/);
  const mesProd = () => screen.getByRole('button', { name: /^Fechas: / }).textContent ?? '';
  const agostoEnProduccion = async () => {
    fireEvent.keyDown(window, { key: '6' });
    fireEvent.click(await screen.findByRole('button', { name: /^Fechas: / }));
    fireEvent.click(screen.getByRole('button', { name: 'Mes siguiente' }));
    // Sin día elegido, un clic en el nombre del mes confirma el mes completo
    fireEvent.click(screen.getByRole('button', { name: /^Agosto 2026$/ }));
  };
  afterEach(() => {
    vi.unstubAllGlobals();
    vi.doUnmock('../consola/ConsolaPage');
  });

  it('el mes elegido en una pestaña se ve en sus fechas y, al cambiar de pestaña, pasa a ser la fecha común', async () => {
    const f = await arrancar();
    await agostoEnProduccion();
    await waitFor(() => expect(pidio(f, /produccion\/vista\?.*desde=2026-08-01T05/)).toBe(true));
    expect(mesProd()).toMatch(/agosto/i);
    expect(letrero()).toBeNull();
    // Pulsar la pestaña ya abierta no la cambia
    fireEvent.click(screen.getByRole('button', { name: 'Producción' }));
    expect(mesProd()).toMatch(/agosto/i);
    // Otra pestaña: pide con la fecha elegida (ya es la común)
    fireEvent.keyDown(window, { key: '7' });
    await waitFor(() => expect(pidio(f, /energia.*desde=2026-08/)).toBe(true));
    expect(pidio(f, /energia.*desde=2026-07/)).toBe(false);
    fireEvent.keyDown(window, { key: '6' });
    await waitFor(() => expect(mesProd()).toMatch(/agosto/i));
  });

  it('ninguna pestaña muestra el letrero «solo en esta pestaña» con fecha local (el ✕ ya no existe)', async () => {
    await arrancar();
    await agostoEnProduccion();
    await waitFor(() => expect(mesProd()).toMatch(/agosto/i));
    expect(letrero()).toBeNull();
    expect(screen.queryByRole('button', { name: 'Volver a la fecha del árbol' })).toBeNull();
    // Al cambiar de pestaña la fecha elegida pasa a ser la común: el Dashboard la muestra
    fireEvent.keyDown(window, { key: '1' });
    await waitFor(() => expect(mesProd()).toMatch(/agosto/i));
    fireEvent.click(screen.getByRole('button', { name: /^Fechas: / }));
    fireEvent.click(dia(1, 'agosto'));
    fireEvent.click(dia(12, 'agosto'));
    expect(screen.getByRole('button', { name: /^Fechas: / }).textContent).toBe('Agosto 1 al 12');
    expect(letrero()).toBeNull();
  });

  it('cambiar de línea conserva la fecha elegida, y también al cambiar de pestaña', async () => {
    await arrancar();
    await agostoEnProduccion();
    await waitFor(() => expect(mesProd()).toMatch(/agosto/i));
    fireEvent.click(nodo('Línea 1'));
    expect(mesProd()).toMatch(/agosto/i);
    fireEvent.keyDown(window, { key: '7' });
    fireEvent.keyDown(window, { key: '6' });
    await waitFor(() => expect(mesProd()).toMatch(/agosto/i));
    expect(pulsado('Línea 1')).toBe(true);
  });

  it('en el Dashboard el calendario elige del 1 de julio a un día de agosto; Esc lo cierra sin limpiar la selección', async () => {
    await arrancar();
    fireEvent.keyDown(window, { key: '1' });
    fireEvent.click(nodo('Línea 1'));
    const abrir = () => fireEvent.click(screen.getByRole('button', { name: /^Fechas: / }));
    abrir();
    fireEvent.keyDown(document.activeElement ?? window, { key: 'Escape' });
    expect(screen.queryByRole('dialog', { name: /^Calendario/ })).toBeNull();
    expect(pulsado('Línea 1')).toBe(true);
    abrir();
    expect(screen.getByRole('dialog', { name: /Julio 2026/ })).toBeTruthy();
    fireEvent.click(dia(1));
    fireEvent.click(screen.getByRole('button', { name: 'Mes siguiente' }));
    expect(screen.getByRole('dialog', { name: /Agosto 2026/ }).textContent).toContain('1 de julio');
    fireEvent.click(dia(12, 'agosto'));
    expect(screen.queryByRole('dialog', { name: /^Calendario/ })).toBeNull();
    expect(screen.getByRole('button', { name: /^Fechas: / }).textContent).toBe('01/07 al 12/08/2026');
    expect(letrero()).toBeNull();
    expect(pulsado('Línea 1')).toBe(true);
  });

  it('el calendario de la pestaña no deja ir antes de julio de 2026', async () => {
    await arrancar();
    fireEvent.keyDown(window, { key: '1' });
    fireEvent.click(screen.getByRole('button', { name: /^Fechas: / }));
    expect((screen.getByRole('button', { name: 'Mes anterior' }) as HTMLButtonElement).disabled).toBe(true);
    expect((screen.getByRole('button', { name: 'Mes siguiente' }) as HTMLButtonElement).disabled).toBe(false);
  });
});

describe('PantallasPage: pestaña Equipos con el contenedor de fechas › línea › equipo', () => {
  const arrancarEq = async () => {
    vi.resetModules();
    vi.doMock('../consola/ConsolaPage', () => ({ ConsolaPage: () => <div>consola</div> }));
    const { PantallasPage } = await import('./PantallasPage');
    vi.stubGlobal('fetch', vi.fn(async (url: string) => {
      const u = String(url);
      let cuerpo: unknown = ARBOL;
      if (u.includes('periodo/momento')) {
        const q = new URL(u, 'http://x').searchParams;
        cuerpo = {
          periodo: { desde: q.get('desde') ?? 'x', hasta: q.get('hasta') ?? 'y', esAhora: false },
          linea: { sistema_id: 1, codigo: 'L1', activaPorCalendario: true },
          lote: null,
          lotes: [],
          ceros: [{ equipo_num: 11, codigo: 'CERO-011', caja_num: 1, cajaCodigo: 'L1-C01', activoEnPeriodo: true, lote: null, horasEnMarcha: 1, ultimaLectura: null }],
          cajas: [{ caja_num: 1, codigo: 'L1-C01', orden: 1, esSensorPiezas: false, activaEnPeriodo: true, cerosActivos: 1 }],
        };
      } else if (u.includes('/ficha')) return { ok: false, status: 404, json: async () => ({}) };
      else if (u.includes('/api/equipos')) cuerpo = [];
      return { ok: true, status: 200, json: async () => cuerpo };
    }));
    render(<PantallasPage onLogout={() => {}} />);
    await screen.findAllByText('Línea 2');
  };
  const fechasBtn = () => screen.getByRole('button', { name: /^Fechas: / });
  const equipoBtn = () => screen.findByRole('button', { name: /elegido: / });
  afterEach(() => {
    vi.unstubAllGlobals();
    vi.doUnmock('../consola/ConsolaPage');
  });

  it('Equipos entra con la fecha y la línea del árbol, y con el primer CERO que trabajó ya elegido', async () => {
    await arrancarEq();
    fireEvent.click(nodo('Línea 1'));
    fireEvent.keyDown(window, { key: '2' });
    const caja = await screen.findByTestId('caja-equipo');
    expect(fechasBtn().textContent).toBe('Julio 1 al 31');
    expect(caja.textContent).toContain('Línea 1');
    expect((await equipoBtn()).getAttribute('aria-label')).toMatch(/elegido: CERO 011/);
  });

  it('con el primer día marcado, el nombre del mes queda inactivo y el texto muestra «→ …»; Esc cancela y deja el periodo anterior; el segundo día aplica el rango', async () => {
    await arrancarEq();
    fireEvent.keyDown(window, { key: '1' });
    fireEvent.click(nodo('Línea 1'));
    const fechas = () => screen.getByRole('button', { name: /^Fechas: / });
    const antes = fechas().textContent;
    fireEvent.click(fechas());
    fireEvent.click(dia(1));
    expect(fechas().textContent).toBe('01/07 → …');
    const nom = screen.getByRole('button', { name: /^Julio 2026$/ }) as HTMLButtonElement;
    expect(nom.disabled).toBe(true);
    fireEvent.click(nom);
    expect(screen.getByRole('dialog', { name: /^Calendario/ })).toBeTruthy();
    fireEvent.keyDown(document.activeElement ?? window, { key: 'Escape' });
    expect(screen.queryByRole('dialog', { name: /^Calendario/ })).toBeNull();
    expect(fechas().textContent).toBe(antes);
    fireEvent.click(fechas());
    fireEvent.click(dia(1));
    fireEvent.click(dia(18));
    expect(screen.queryByRole('dialog', { name: /^Calendario/ })).toBeNull();
    expect(fechas().textContent).toBe('Julio 1 al 18');
  });
  it('el calendario de Equipos elige un rango de varios meses y, al cambiar de pestaña, pasa a ser la fecha común', async () => {
    await arrancarEq();
    fireEvent.click(nodo('Línea 1'));
    fireEvent.keyDown(window, { key: '2' });
    await equipoBtn();
    fireEvent.click(fechasBtn());
    fireEvent.click(dia(1));
    fireEvent.click(screen.getByRole('button', { name: 'Mes siguiente' }));
    fireEvent.click(dia(12, 'agosto'));
    await waitFor(() => expect(fechasBtn().textContent).toBe('01/07 al 12/08/2026'));
    expect(pulsado('Línea 1')).toBe(true);
    expect(screen.queryByText(/solo en esta pestaña/)).toBeNull();
    fireEvent.keyDown(window, { key: '7' });
    await waitFor(() => expect(screen.queryByTestId('caja-equipo')).toBeNull());
    fireEvent.keyDown(window, { key: '2' });
    await waitFor(() => expect(fechasBtn().textContent).toBe('01/07 al 12/08/2026'));
  });

  it('en Equipos se puede pasar de CERO a Tramo (sin ficha) y volver a CERO', async () => {
    await arrancarEq();
    fireEvent.click(nodo('Línea 1'));
    fireEvent.keyDown(window, { key: '2' });
    fireEvent.click(await equipoBtn());
    fireEvent.click(within(screen.getByRole('group', { name: 'Tipo de equipo' })).getByRole('button', { name: /Tramo/ }));
    await waitFor(() => expect(screen.getByRole('button', { name: /elegido: Tramo 1/ })).toBeTruthy());
    await waitFor(() => expect(document.body.textContent).toContain('No hay ficha para tramos'));
    // el desplegable sigue abierto tras cambiar de tipo
    fireEvent.click(within(screen.getByRole('group', { name: 'Tipo de equipo' })).getByRole('button', { name: /CERO/ }));
    await waitFor(() => expect(screen.getByRole('button', { name: /elegido: CERO 011/ })).toBeTruthy());
    expect(document.body.textContent).not.toContain('No hay ficha para tramos');
  });
});

describe('periodo largo (más de 62 días): solo Dashboard, Bandeja y Mantenimiento', () => {
  const arrancar = async () => {
    vi.resetModules();
    vi.doMock('../consola/ConsolaPage', () => ({ ConsolaPage: () => <div>consola</div> }));
    const { PantallasPage } = await import('./PantallasPage');
    // Solo el árbol y el momento responden; los datos de cada pantalla fallan (aquí solo importan barra, fechas y selección)
    vi.stubGlobal('fetch', vi.fn(async (url: string) => {
      const u = String(url);
      const ok = u.includes('momento') || u.includes('/arbol');
      return { ok, status: ok ? 200 : 500, json: async () => (u.includes('momento') ? { periodo: { desde: 'x', hasta: 'y', esAhora: false }, ceros: [], cajas: [], lotes: [], linea: null, lote: null } : ARBOL) };
    }));
    render(<PantallasPage onLogout={() => {}} />);
    await screen.findAllByText('Línea 2');
  };
  afterEach(() => {
    vi.unstubAllGlobals();
    vi.doUnmock('../consola/ConsolaPage');
  });
  const pestana = (n: string) => screen.getByRole('button', { name: n }) as HTMLButtonElement;
  const OTRAS = ['Planta', 'Equipos', 'Producción', 'Energía y costos', 'Red y nodos']; // Gráficas no sale en la barra de estas pruebas (permisos)
  const SI = ['Dashboard', 'Bandeja', 'Mantenimiento'];
  /** Abre el calendario de fechas de la pestaña, elige el 1 de julio y avanza `meses` meses */
  const abrirDesdeJulio = async (meses: number) => {
    fireEvent.click(await screen.findByRole('button', { name: /^Fechas: / }));
    fireEvent.click(screen.getByRole('button', { name: /^1 de julio/ }));
    for (let i = 0; i < meses; i++) fireEvent.click(screen.getByRole('button', { name: 'Mes siguiente' }));
  };

  it('en Dashboard, de julio a septiembre: Bandeja y Mantenimiento quedan habilitadas, las demás no, y se elige la primera línea activa y su primer CERO', async () => {
    await arrancar();
    await abrirDesdeJulio(2);
    fireEvent.click(screen.getByRole('button', { name: /^30 de septiembre/ }));
    await waitFor(() => expect(pestana('Planta').disabled).toBe(true));
    for (const n of OTRAS) expect(pestana(n).disabled, n).toBe(true);
    for (const n of SI) expect(pestana(n).disabled, n).toBe(false);
    expect(pestana('Planta').title).toBe('Solo con periodos de hasta 62 días');
    // Sin línea elegida antes: la primera activa y su primer CERO (por caja)
    await waitFor(() => expect(pulsado('Línea 1')).toBe(true));
    // Las pestañas bloqueadas no se abren (ni con el teclado) y las permitidas comparten el periodo
    fireEvent.keyDown(window, { key: '2' });
    expect(document.querySelector('[aria-current="page"]')!.textContent).toBe('Dashboard');
    fireEvent.click(pestana('Bandeja'));
    expect(document.querySelector('[aria-current="page"]')!.textContent).toBe('Bandeja');
    expect(screen.getByRole('button', { name: /^Fechas: / }).textContent).toMatch(/30\/09/);
    for (const n of OTRAS) expect(pestana(n).disabled, n).toBe(true);
  });

  it('un periodo de hasta 62 días en Dashboard deja todas las pestañas habilitadas y vale para todas', async () => {
    await arrancar();
    await abrirDesdeJulio(1);
    fireEvent.click(screen.getByRole('button', { name: /^31 de agosto/ })); // 62 días justos
    await waitFor(() => expect(screen.getByRole('button', { name: /^Fechas: / }).textContent).toMatch(/31\/08/));
    for (const n of [...SI, ...OTRAS]) expect(pestana(n).disabled, n).toBe(false);
    fireEvent.click(pestana('Producción'));
    await waitFor(() => expect(screen.getByRole('button', { name: /^Fechas: / }).textContent).toMatch(/31\/08/));
  });

  it('el calendario con tope de 365 días (Dashboard, Bandeja, Mantenimiento) bloquea el día 366 y deja el 365', async () => {
    const { MAX_DIAS_LARGO } = await import('./seleccion');
    const { CalendarioArbol } = await import('./CalendarioArbol');
    expect(MAX_DIAS_LARGO).toBe(365);
    function Cal() {
      const [m, setM] = useState({ anio: 2026, mes: 6 });
      return <CalendarioArbol anio={m.anio} mes={m.mes} rango={{ desde: '2026-07-01', hasta: '2026-07-31' }} hoy="2028-01-01" tope="2028-03-31" maxDias={MAX_DIAS_LARGO} onMes={(anio, mes) => setM({ anio, mes })} onElegir={() => {}} onCerrar={() => {}} />;
    }
    render(<Cal />);
    fireEvent.click(screen.getByRole('button', { name: /^1 de julio/ }));
    for (let i = 0; i < 12; i++) fireEvent.click(screen.getByRole('button', { name: 'Mes siguiente' }));
    // 1/07/2026 + 364 días = 30/06/2027 (día 365); el 1/07/2027 es el 366
    fireEvent.click(screen.getByRole('button', { name: 'Mes anterior' }));
    expect((screen.getByRole('button', { name: /^30 de junio/ }) as HTMLButtonElement).disabled).toBe(false);
    fireEvent.click(screen.getByRole('button', { name: 'Mes siguiente' }));
    expect((screen.getByRole('button', { name: /^1 de julio/ }) as HTMLButtonElement).disabled).toBe(true);
  });

  it('el calendario de otra pestaña (Producción) no deja pasar de 62 días', async () => {
    await arrancar();
    fireEvent.keyDown(window, { key: '6' });
    await abrirDesdeJulio(2);
    expect((screen.getByRole('button', { name: /^30 de septiembre/ }) as HTMLButtonElement).disabled).toBe(true);
    expect((screen.getByRole('button', { name: /^1 de septiembre/ }) as HTMLButtonElement).disabled).toBe(true);
    fireEvent.click(screen.getByRole('button', { name: 'Mes anterior' }));
    expect((screen.getByRole('button', { name: /^31 de agosto/ }) as HTMLButtonElement).disabled).toBe(false);
  });
});

describe('selección compartida y local por pestaña', () => {
  // Controles que hacen lo que hacen las pestañas: elegir, cambiar de pestaña y saltar
  function Mandos() {
    const { seleccion, irA, elegirCero, cambiarPestana, setRangoLocal } = useSeleccion();
    return (
      <>
        <output data-testid="ef">{JSON.stringify(seleccion)}</output>
        <button onClick={() => irA({})}>vacio</button>
        <button onClick={() => elegirCero('CERO-021', { linea: 2 })}>cero21</button>
        <button onClick={() => elegirCero('CERO-012', { linea: 1 })}>cero12</button>
        <button onClick={() => elegirCero('CERO-011')}>cero11</button>
        <button onClick={() => setRangoLocal('2026-08-01', '2026-08-31')}>agosto</button>
        <button onClick={() => cambiarPestana(true)}>ir-dash</button>
        <button onClick={() => cambiarPestana(false)}>ir-otra</button>
        <button onClick={() => cambiarPestana(false, true)}>saltar</button>
      </>
    );
  }
  const ef = () => JSON.parse(screen.getByTestId('ef').textContent!);
  const pulsa = (t: string) => fireEvent.click(screen.getByRole('button', { name: t }));
  const arrancar = () => {
    render(<SeleccionProvider><ArbolPlanta arbol={ARBOL} /><Mandos /></SeleccionProvider>);
    fireEvent.click(nodo('Línea 1'));
    pulsa('ir-otra'); // pestaña que no es Dashboard
  };

  it('«todas las líneas» elegido desde otra pestaña mueve el árbol (la línea es una sola) y vale al cambiar de pestaña', () => {
    arrancar();
    pulsa('vacio');
    expect(ef().linea).toBeNull();
    expect(pulsado('Línea 1')).toBe(false);
    expect(pulsado('Todas las líneas')).toBe(true);
    pulsa('ir-otra');
    expect(ef().linea).toBeNull();
    expect(pulsado('Todas las líneas')).toBe(true);
  });

  it('el equipo elegido en cualquier pestaña vale en todas, igual que la línea (sin mover el árbol)', () => {
    arrancar();
    pulsa('ir-dash');
    pulsa('cero21');
    // el árbol solo resalta dónde estaba el CERO; no cambia la selección del árbol
    expect(pulsado('Línea 2')).toBe(true);
    expect(pulsado('Línea 1')).toBe(false);
    pulsa('ir-otra');
    expect(ef()).toMatchObject({ linea: 2, cero: 'CERO-021' });
    pulsa('cero12'); // elegido en otra pestaña (p. ej. Bandeja)
    expect(ef()).toMatchObject({ linea: 1, cero: 'CERO-012' });
    pulsa('ir-dash');
    expect(ef()).toMatchObject({ linea: 1, cero: 'CERO-012' });
    pulsa('ir-otra'); // Equipos
    expect(ef()).toMatchObject({ linea: 1, cero: 'CERO-012' });
  });

  it('un salto a otra pestaña conserva el equipo puesto y no mueve el árbol', () => {
    arrancar();
    pulsa('cero21');
    pulsa('saltar');
    expect(ef()).toMatchObject({ linea: 2, cero: 'CERO-021' });
    expect(pulsado('Línea 2')).toBe(true);
    pulsa('ir-otra');
    expect(ef().cero).toBe('CERO-021');
  });

  it('con fecha elegida en Dashboard el CERO se ubica en su línea de esas fechas, que siguen valiendo al cambiar de pestaña', async () => {
    // En agosto trabajó en la línea 2; en las demás fechas, en la 1
    vi.stubGlobal('fetch', vi.fn(async (url: string) => ({
      ok: true, status: 200,
      json: async () => (String(url).includes('momento')
        ? { periodo: { desde: 'x', hasta: 'y', esAhora: false }, ceros: [], cajas: [], lotes: [], linea: null, lote: null }
        : { cero: 'CERO-012', enPeriodo: { linea: String(url).includes('desde=2026-08') ? 2 : 1 }, ultimo: null }),
    })));
    try {
      arrancar();
      pulsa('ir-dash');
      pulsa('cero12');
      pulsa('agosto');
      await waitFor(() => expect(ef()).toMatchObject({ linea: 2, cero: 'CERO-012' }));
      expect(pulsado('Línea 2')).toBe(true);
      pulsa('cero11'); // otro de la lista: se queda en la línea que se está viendo
      expect(ef()).toMatchObject({ linea: 2, cero: 'CERO-011' });
      // al cambiar de pestaña la fecha de agosto pasa a ser la común: el CERO sigue en la línea de esas fechas
      pulsa('ir-otra');
      await new Promise((r) => setTimeout(r, 50));
      expect(ef()).toMatchObject({ linea: 2, cero: 'CERO-011' });
      pulsa('ir-otra');
      expect(ef()).toMatchObject({ linea: 2, cero: 'CERO-011' });
    } finally {
      vi.unstubAllGlobals();
    }
  });

  it('un clic en otra línea del árbol borra el equipo elegido', () => {
    arrancar();
    pulsa('cero12');
    expect(ef().cero).toBe('CERO-012');
    fireEvent.click(nodo('Línea 2'));
    expect(ef()).toMatchObject({ linea: 2, cero: null });
  });
});
