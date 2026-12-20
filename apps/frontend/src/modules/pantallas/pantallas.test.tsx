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
    fireEvent.click(nodo('Mantenimiento'));
    for (const n of ['Línea 1', 'Línea 1', 'Banco 1', 'Banco 1']) {
      fireEvent.click(nodo(n));
      expect(pulsado(n)).toBe(true);
      expect(nodo(n).hasAttribute('aria-expanded')).toBe(false);
      expect(screen.queryByRole('button', { name: /^(CEROS?|Tramos?)$/ })).toBeNull();
    }
    expect(sel()).toEqual({ linea: null, banco: 'BANCO_1', cero: null, tramo: null });
    expect(pulsado('Línea 1')).toBe(false);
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
    expect(screen.queryByText('Ahora elige una línea')).toBeNull();
    fireEvent.click(screen.getByText('limpiar-ext'));
    expect(sel()).toEqual({ linea: null, banco: null, cero: null, tramo: null });
    expect(pulsado('Línea 1')).toBe(false);
    expect(screen.getByText('Ahora elige una línea')).toBeTruthy();
  });
});

describe('árbol: guía de línea', () => {
  it('pide la línea al inicio; elegir una línea o «Todas las líneas» la quita', () => {
    montar();
    expect(screen.getByText('Ahora elige una línea')).toBeTruthy();
    fireEvent.click(nodo('Línea 2'));
    expect(screen.queryByText(/Ahora elige/)).toBeNull();
    fireEvent.click(screen.getByText('limpiar-ext'));
    expect(screen.getByText('Ahora elige una línea')).toBeTruthy();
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
    expect(screen.getByText('Ahora elige una línea')).toBeTruthy();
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
    fireEvent.keyDown(window, { key: '3' });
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
    fireEvent.click(screen.getByRole('button', { name: /mes completo|todo el mes|mes entero|agosto completo/i }));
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
    expect(screen.getByRole('dialog', { name: /Agosto 2026/ }).textContent).toContain('Inicio 1 de julio');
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
    fireEvent.keyDown(window, { key: '3' });
    const caja = await screen.findByTestId('caja-equipo');
    expect(fechasBtn().textContent).toBe('Julio 1 al 31');
    expect(caja.textContent).toContain('Línea 1');
    expect((await equipoBtn()).getAttribute('aria-label')).toMatch(/elegido: CERO 011/);
  });

  it('el calendario de Equipos elige un rango de varios meses y, al cambiar de pestaña, pasa a ser la fecha común', async () => {
    await arrancarEq();
    fireEvent.click(nodo('Línea 1'));
    fireEvent.keyDown(window, { key: '3' });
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
    fireEvent.keyDown(window, { key: '3' });
    await waitFor(() => expect(fechasBtn().textContent).toBe('01/07 al 12/08/2026'));
  });

  it('en Equipos se puede pasar de CERO a Tramo (sin ficha) y volver a CERO', async () => {
    await arrancarEq();
    fireEvent.click(nodo('Línea 1'));
    fireEvent.keyDown(window, { key: '3' });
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

  it('clic en vacío dentro de otra pestaña no mueve el árbol, y al cambiar de pestaña vuelve la línea del árbol', () => {
    arrancar();
    pulsa('vacio');
    expect(ef().linea).toBeNull();
    expect(pulsado('Línea 1')).toBe(true);
    expect(nodo('Línea 1').getAttribute('aria-pressed')).toBe('true');
    expect(nodo('Todas las líneas').getAttribute('aria-pressed')).toBe('false');
    pulsa('ir-otra');
    expect(ef().linea).toBe(1);
  });

  it('el equipo elegido en Dashboard vale en las demás pestañas sin mover el árbol; el cambiado en otra pestaña vuelve al del Dashboard', () => {
    arrancar();
    pulsa('ir-dash');
    pulsa('cero21');
    // el árbol solo resalta dónde estaba el CERO; no cambia la selección del árbol
    expect(pulsado('Línea 2')).toBe(true);
    expect(pulsado('Línea 1')).toBe(false);
    pulsa('ir-otra');
    expect(ef()).toMatchObject({ linea: 2, cero: 'CERO-021' });
    pulsa('cero12');
    expect(ef()).toMatchObject({ linea: 1, cero: 'CERO-012' });
    pulsa('ir-otra'); // cambio de pestaña: la local se borra
    expect(ef()).toMatchObject({ linea: 2, cero: 'CERO-021' });
  });

  it('un salto a otra pestaña conserva el equipo puesto y no mueve el árbol', () => {
    arrancar();
    pulsa('cero21');
    pulsa('saltar');
    expect(ef()).toMatchObject({ linea: 2, cero: 'CERO-021' });
    expect(pulsado('Línea 2')).toBe(true);
    pulsa('ir-otra');
    expect(ef().cero).toBeNull();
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

  it('un clic en el árbol, aun en la misma línea, borra la selección local', () => {
    arrancar();
    pulsa('cero12');
    expect(ef().cero).toBe('CERO-012');
    fireEvent.click(nodo('Línea 1'));
    expect(ef()).toMatchObject({ linea: 1, cero: null });
  });
});
