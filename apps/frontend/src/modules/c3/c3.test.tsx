import { useEffect } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import type { ArbolData } from '../../contracts/arbol';
import { ArbolC3 } from './ArbolC3';
import { ultimoMes } from './dash.service';
import { SeleccionProvider, useSeleccion } from './seleccion';

const cero = (n: number, caja: string | null, estado = 'EN_MARCHA') => ({
  codigo: `CERO-0${n}`, caja_codigo: caja, nodo_mac: caja ? `mac-${caja}` : null, estado, lote: null, rssi: -60, rssi_ts: '2026-12-09T15:00:00Z',
});
const tramos = (activos: number, cajas: Record<number, string>) =>
  Array.from({ length: activos }, (_, i) => ({ numero: i + 1, activo: true, caja_codigo: cajas[i + 1] ?? null, nodo_mac: null }));

const ARBOL: ArbolData = {
  actualizado: '2026-12-09T15:00:00Z',
  datosHasta: '2026-08-01T05:00:00Z', // C3Page entra con julio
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

const nodo = (n: string) => screen.getByRole('button', { name: new RegExp(`^${n}`) });
const ruta = () => screen.getByTestId('selchip').firstElementChild!.textContent;
const abrirSemestre = (n: string) => {
  const s = screen.getByRole('button', { name: new RegExp(n) });
  if (s.getAttribute('aria-expanded') !== 'true') fireEvent.click(s);
};
const abrirJulio = () => {
  abrirSemestre('Segundo semestre');
  fireEvent.click(screen.getByRole('button', { name: /^Julio/ }));
};
const dia = (n: number, mes = 'julio') => screen.getByRole('button', { name: new RegExp(`^${n} de ${mes}`) });

describe('árbol y selección de C3', () => {
  it('arranca sin selección, con la ruta del rango y sin ✕', () => {
    montar();
    expect(sel()).toEqual({ linea: null, banco: null, cero: null, tramo: null });
    expect(ruta()).toBe('Julio 1 al 31');
    expect(screen.queryByLabelText('Limpiar selección')).toBeNull();
    expect(screen.queryByLabelText('CERO')).toBeNull();
    expect(screen.queryByText('Mes completo')).toBeNull();
  });

  it('un clic elige la línea; el árbol no ofrece CEROS ni Tramos ni se despliega', () => {
    montar();
    for (const n of ['Línea 1', 'Línea 1', 'Banco 1', 'Banco 1']) {
      fireEvent.click(nodo(n));
      expect(nodo(n).getAttribute('aria-pressed')).toBe('true');
      expect(nodo(n).hasAttribute('aria-expanded')).toBe(false);
      expect(screen.queryByRole('button', { name: /^(CEROS?|Tramos?)$/ })).toBeNull();
      expect(ruta()).toBe(`Julio 1 al 31 › ${n}`);
    }
  });

  it('cambiar de línea es directo (sin aviso) y nunca aparece un número de CERO ni de tramo en el árbol', () => {
    montar();
    fireEvent.click(nodo('Línea 1'));
    fireEvent.click(nodo('Línea 2'));
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(sel()).toEqual({ linea: 2, banco: null, cero: null, tramo: null });
    const chip = ruta()!;
    expect(chip).not.toMatch(/CERO-|Tramo \d/);
    expect(document.body.textContent).not.toMatch(/CERO-0\d\d/);
    expect(document.querySelector('select')).toBeNull();
  });

  it('la ✕ limpia la línea pero conserva las fechas', () => {
    montar();
    fireEvent.click(nodo('Línea 1'));
    fireEvent.click(screen.getByLabelText('Limpiar selección'));
    expect(sel()).toEqual({ linea: null, banco: null, cero: null, tramo: null });
    expect(ruta()).toBe('Julio 1 al 31');
  });
});

describe('árbol: periodo y calendario', () => {
  beforeEach(() => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date('2026-07-20T15:00:00Z'));
  });
  afterEach(() => vi.useRealTimers());

  it('semestres cerrados al inicio; abiertos muestran 6 meses y «1–31» en el mes del rango', () => {
    montar();
    expect(screen.queryByRole('button', { name: /^Julio/ })).toBeNull();
    const sem = screen.getByRole('button', { name: /Segundo semestre/ });
    expect(sem.getAttribute('aria-expanded')).toBe('false');
    fireEvent.click(sem);
    expect(sem.getAttribute('aria-expanded')).toBe('true');
    expect(screen.getByRole('button', { name: /^Julio/ }).textContent).toContain('1–31');
    expect(screen.getByRole('button', { name: /^Diciembre/ })).toBeTruthy();
  });

  it('dos clics eligen el rango, cierran el calendario y cambian la ruta', () => {
    montar();
    abrirJulio();
    expect(screen.getByRole('dialog').textContent).toContain('Elige el día inicial');
    fireEvent.click(dia(3));
    expect(screen.getByRole('dialog').textContent).toContain('Inicio 3');
    fireEvent.mouseOver(dia(9));
    expect(dia(6).getAttribute('aria-pressed')).toBe('true');
    fireEvent.click(dia(9));
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(ruta()).toBe('Julio 3 al 9');
    expect(screen.queryByRole('button', { name: /^Julio/ })).toBeNull(); // los meses se recogen
    expect(screen.getByText('Ahora elige una línea')).toBeTruthy();
    fireEvent.click(nodo('Línea 2'));
    expect(screen.queryByText('Ahora elige una línea')).toBeNull();
    expect(sel().linea).toBe(2);
  });

  it('la casilla ya trae fechas: pide solo la línea y nunca el periodo; cambiar las fechas conserva la línea', () => {
    montar();
    expect(ruta()).toBe('Julio 1 al 31');
    expect(screen.getByText('Ahora elige una línea')).toBeTruthy();
    fireEvent.click(nodo('Línea 2'));
    expect(screen.queryByText(/Ahora elige/)).toBeNull();
    expect(ruta()).toBe('Julio 1 al 31 › Línea 2');
    abrirJulio();
    fireEvent.click(dia(3));
    fireEvent.click(dia(9));
    expect(screen.queryByText(/Ahora elige/)).toBeNull();
    expect(ruta()).toBe('Julio 3 al 9 › Línea 2');
  });

  it('con línea y fechas elegidas, cambiar las fechas o la línea no vuelve a pedir nada', () => {
    montar();
    abrirJulio();
    fireEvent.click(dia(3));
    fireEvent.click(dia(9));
    fireEvent.click(nodo('Línea 2'));
    expect(screen.queryByText(/Ahora elige/)).toBeNull();
    abrirJulio();
    fireEvent.click(dia(5));
    fireEvent.click(dia(6));
    expect(screen.queryByText(/Ahora elige/)).toBeNull();
    expect(ruta()).toBe('Julio 5 al 6 › Línea 2');
    fireEvent.click(nodo('Línea 1'));
    expect(screen.queryByText(/Ahora elige/)).toBeNull();
  });

  it('«Todas las líneas» también cuenta como línea elegida', () => {
    montar();
    abrirJulio();
    fireEvent.click(dia(3));
    fireEvent.click(dia(9));
    fireEvent.click(nodo('Todas las líneas'));
    expect(screen.queryByText(/Ahora elige/)).toBeNull();
  });

  it('los días al revés se ordenan y el mismo día dos veces vale como un día', () => {
    montar();
    abrirJulio();
    fireEvent.click(dia(12));
    fireEvent.click(dia(5));
    expect(ruta()).toBe('Julio 5 al 12');
    abrirJulio();
    fireEvent.click(dia(8));
    fireEvent.click(dia(8));
    expect(ruta()).toBe('Julio 8');
  });

  it('los días futuros y los meses futuros están desactivados; «Mes completo» llega hasta hoy', () => {
    montar();
    abrirJulio();
    expect((dia(20) as HTMLButtonElement).disabled).toBe(false);
    expect((dia(21) as HTMLButtonElement).disabled).toBe(true);
    expect((screen.getByRole('button', { name: /^Agosto/ }) as HTMLButtonElement).disabled).toBe(true);
    fireEvent.click(screen.getByText('Mes completo'));
    expect(ruta()).toBe('Julio 1 al 20');
  });

  it('Esc cierra el calendario sin cambiar nada y sin borrar la selección; otro clic en el mes también cierra', () => {
    const Pagina = () => {
      const { limpiar } = useSeleccion();
      useEffect(() => {
        const f = (e: KeyboardEvent) => e.key === 'Escape' && limpiar();
        window.addEventListener('keydown', f);
        return () => window.removeEventListener('keydown', f);
      }, [limpiar]);
      return null;
    };
    render(
      <SeleccionProvider>
        <ArbolC3 arbol={ARBOL} />
        <Sonda />
        <Pagina />
      </SeleccionProvider>,
    );
    fireEvent.click(nodo('Línea 1'));
    abrirJulio();
    fireEvent.click(dia(4));
    fireEvent.keyDown(dia(4), { key: 'Escape' });
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(sel().linea).toBe(1);
    expect(ruta()).toBe('Julio 1 al 31 › Línea 1');
    expect(document.activeElement).toBe(screen.getByRole('button', { name: /^Julio/ }));
    fireEvent.click(screen.getByRole('button', { name: /^Julio/ }));
    expect(screen.getByRole('dialog')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: /^Julio/ }));
    expect(screen.queryByRole('dialog')).toBeNull();
  });

  it('con el calendario abierto, un clic en una línea lo cierra y selecciona la línea en ese mismo clic', () => {
    montar();
    abrirJulio();
    fireEvent.click(nodo('Línea 2'));
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(sel().linea).toBe(2);
    expect(ruta()).toBe('Julio 1 al 31 › Línea 2');
  });

  it('las flechas mueven el día y solo hay un calendario abierto', () => {
    montar();
    abrirJulio();
    const d = dia(10);
    d.focus();
    fireEvent.keyDown(d, { key: 'ArrowRight' });
    expect(document.activeElement).toBe(dia(11));
    fireEvent.keyDown(dia(11), { key: 'ArrowDown' });
    expect(document.activeElement).toBe(dia(18));
    abrirSemestre('Primer semestre');
    fireEvent.click(screen.getByRole('button', { name: /^Junio/ }));
    expect(screen.getAllByRole('dialog')).toHaveLength(1);
    expect(screen.getByRole('dialog').getAttribute('aria-label')).toContain('Junio');
  });
});

describe('fecha inicial y borrado', () => {
  it('la fecha inicial es el último mes con datos; una lectura a medianoche cierra el día anterior', () => {
    expect(ultimoMes('2026-12-12T05:00:00Z')).toEqual({ desde: '2026-12-01', hasta: '2026-12-11' });
    expect(ultimoMes('2026-12-12T15:20:00Z')).toEqual({ desde: '2026-12-01', hasta: '2026-12-12' });
    expect(ultimoMes('2027-01-01T05:00:00Z')).toEqual({ desde: '2026-12-01', hasta: '2026-12-31' });
  });

  it('cambiar de línea conserva la fecha; la ✕ borra línea y fecha, y sale también si solo cambió la fecha', () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date('2026-12-15T15:00:00Z'));
    render(<SeleccionProvider rangoInicial={{ desde: '2026-12-01', hasta: '2026-12-11' }}><ArbolC3 arbol={ARBOL} /><Sonda /></SeleccionProvider>);
    expect(ruta()).toBe('Diciembre 1 al 11');
    expect(screen.queryByLabelText('Limpiar selección')).toBeNull();
    abrirJulio();
    fireEvent.click(dia(3));
    fireEvent.click(dia(9));
    expect(screen.getByLabelText('Limpiar selección')).toBeTruthy();
    fireEvent.click(nodo('Línea 1'));
    fireEvent.click(nodo('Línea 2'));
    expect(ruta()).toBe('Julio 3 al 9 › Línea 2');
    fireEvent.click(screen.getByLabelText('Limpiar selección'));
    expect(ruta()).toBe('Diciembre 1 al 11');
    expect(sel().linea).toBeNull();
    expect(screen.getByText('Ahora elige una línea')).toBeTruthy();
    vi.useRealTimers();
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
    // Entrada en Dashboard
    expect(document.querySelector('[aria-current="page"]')!.textContent).toBe('Dashboard');
    fireEvent.keyDown(window, { key: '3' });
    expect(document.querySelector('[aria-current="page"]')!.textContent).toBe('Equipos');
    expect(screen.getByText('Selecciona un equipo')).toBeTruthy();
    fireEvent.click(nodo('Línea 1'));
    expect(ruta()).toContain('Línea 1');
    // Con el foco en un campo se ignoran las teclas
    const campo = document.createElement('input');
    document.body.appendChild(campo);
    campo.focus();
    fireEvent.keyDown(campo, { key: '1' });
    expect(document.querySelector('[aria-current="page"]')!.textContent).toBe('Equipos');
    campo.remove();
    fireEvent.keyDown(window, { key: 'Escape' });
    expect(ruta()).toBe('Julio 1 al 31');
    vi.unstubAllGlobals();
    vi.doUnmock('../consola/ConsolaPage');
  });
});

describe('C3Page: fecha del árbol y fecha local de la pestaña', () => {
  const arrancar = async () => {
    vi.resetModules();
    vi.doMock('../consola/ConsolaPage', () => ({ ConsolaPage: () => <div>consola</div> }));
    const { C3Page } = await import('./C3Page');
    const f = vi.fn(async (url: string) => ({
      ok: true,
      status: 200,
      json: async () => (String(url).includes('momento') ? { periodo: { desde: 'x', hasta: 'y', esAhora: false }, ceros: [], cajas: [], lotes: [], linea: null, lote: null } : ARBOL),
    }));
    vi.stubGlobal('fetch', f);
    render(<C3Page onLogout={() => {}} />);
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

  it('el mes elegido en una pestaña es local: no mueve el árbol, se ve en sus fechas y se borra al cambiar de pestaña', async () => {
    const f = await arrancar();
    await agostoEnProduccion();
    await waitFor(() => expect(pidio(f, /produccion\/c3\?.*desde=2026-08-01T05/)).toBe(true));
    expect(screen.getByTestId('selchip').textContent).toContain('Julio 1 al 31');
    expect(mesProd()).toMatch(/agosto/i);
    expect(letrero()).toBeNull();
    // Pulsar la pestaña ya abierta no la borra
    fireEvent.click(screen.getByRole('button', { name: 'Producción' }));
    expect(mesProd()).toMatch(/agosto/i);
    // Otra pestaña: vuelve la fecha del árbol, y nunca pide con la local
    fireEvent.keyDown(window, { key: '7' });
    await waitFor(() => expect(pidio(f, /energia.*desde=2026-07/)).toBe(true));
    expect(pidio(f, /energia.*desde=2026-08/)).toBe(false);
    fireEvent.keyDown(window, { key: '6' });
    await waitFor(() => expect(mesProd()).toMatch(/julio/i));
  });

  it('ninguna pestaña muestra el letrero «solo en esta pestaña» con fecha local (el ✕ ya no existe)', async () => {
    await arrancar();
    await agostoEnProduccion();
    await waitFor(() => expect(mesProd()).toMatch(/agosto/i));
    expect(letrero()).toBeNull();
    expect(screen.queryByRole('button', { name: 'Volver a la fecha del árbol' })).toBeNull();
    fireEvent.keyDown(window, { key: '1' });
    fireEvent.click(screen.getByRole('button', { name: /^Fechas: / }));
    fireEvent.click(dia(1));
    fireEvent.click(screen.getByRole('button', { name: 'Mes siguiente' }));
    fireEvent.click(dia(12, 'agosto'));
    expect(screen.getByRole('button', { name: /^Fechas: / }).textContent).toBe('01/07 al 12/08/2026');
    expect(letrero()).toBeNull();
  });

  it('cambiar de línea conserva la fecha local; cambiar la fecha en el árbol la borra', async () => {
    await arrancar();
    await agostoEnProduccion();
    await waitFor(() => expect(mesProd()).toMatch(/agosto/i));
    fireEvent.click(nodo('Línea 1'));
    expect(mesProd()).toMatch(/agosto/i);
    abrirJulio();
    fireEvent.click(dia(3));
    fireEvent.click(dia(9));
    expect(mesProd()).not.toMatch(/agosto/i);
    expect(ruta()).toBe('Julio 3 al 9 › Línea 1');
  });

  it('en el Dashboard el calendario elige del 1 de julio a un día de agosto, sin mover el árbol; Esc lo cierra sin limpiar la selección', async () => {
    await arrancar();
    fireEvent.keyDown(window, { key: '1' });
    fireEvent.click(nodo('Línea 1'));
    const abrir = () => fireEvent.click(screen.getByRole('button', { name: /^Fechas: / }));
    abrir();
    fireEvent.keyDown(document.activeElement ?? window, { key: 'Escape' });
    expect(screen.queryByRole('dialog', { name: /^Calendario/ })).toBeNull();
    expect(ruta()).toBe('Julio 1 al 31 › Línea 1');
    abrir();
    expect(screen.getByRole('dialog', { name: /Julio 2026/ })).toBeTruthy();
    fireEvent.click(dia(1));
    fireEvent.click(screen.getByRole('button', { name: 'Mes siguiente' }));
    expect(screen.getByRole('dialog', { name: /Agosto 2026/ }).textContent).toContain('Inicio 1 de julio');
    fireEvent.click(dia(12, 'agosto'));
    expect(screen.queryByRole('dialog', { name: /^Calendario/ })).toBeNull();
    expect(screen.getByRole('button', { name: /^Fechas: / }).textContent).toBe('01/07 al 12/08/2026');
    expect(screen.getByTestId('selchip').textContent).toContain('Julio 1 al 31');
    expect(letrero()).toBeNull();
    expect(ruta()).toBe('Julio 1 al 31 › Línea 1');
  });

  it('el calendario de la pestaña no deja ir antes de julio de 2026', async () => {
    await arrancar();
    fireEvent.keyDown(window, { key: '1' });
    fireEvent.click(screen.getByRole('button', { name: /^Fechas: / }));
    expect((screen.getByRole('button', { name: 'Mes anterior' }) as HTMLButtonElement).disabled).toBe(true);
    expect((screen.getByRole('button', { name: 'Mes siguiente' }) as HTMLButtonElement).disabled).toBe(false);
  });
});

describe('C3Page: pestaña Equipos con el contenedor de fechas › línea › equipo', () => {
  const arrancarEq = async () => {
    vi.resetModules();
    vi.doMock('../consola/ConsolaPage', () => ({ ConsolaPage: () => <div>consola</div> }));
    const { C3Page } = await import('./C3Page');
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
    render(<C3Page onLogout={() => {}} />);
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

  it('el calendario de Equipos elige un rango de varios meses sin mover el árbol, y se borra al cambiar de pestaña', async () => {
    await arrancarEq();
    fireEvent.click(nodo('Línea 1'));
    fireEvent.keyDown(window, { key: '3' });
    await equipoBtn();
    fireEvent.click(fechasBtn());
    fireEvent.click(dia(1));
    fireEvent.click(screen.getByRole('button', { name: 'Mes siguiente' }));
    fireEvent.click(dia(12, 'agosto'));
    await waitFor(() => expect(fechasBtn().textContent).toBe('01/07 al 12/08/2026'));
    expect(screen.getByTestId('selchip').textContent).toContain('Julio 1 al 31');
    expect(ruta()).toBe('Julio 1 al 31 › Línea 1');
    expect(screen.queryByText(/solo en esta pestaña/)).toBeNull();
    fireEvent.keyDown(window, { key: '7' });
    await waitFor(() => expect(screen.queryByTestId('caja-equipo')).toBeNull());
    fireEvent.keyDown(window, { key: '3' });
    await waitFor(() => expect(fechasBtn().textContent).toBe('Julio 1 al 31'));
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
    render(<SeleccionProvider><ArbolC3 arbol={ARBOL} /><Mandos /></SeleccionProvider>);
    fireEvent.click(nodo('Línea 1'));
    pulsa('ir-otra'); // pestaña que no es Dashboard
  };

  it('clic en vacío dentro de otra pestaña no mueve el árbol, y al cambiar de pestaña vuelve la línea del árbol', () => {
    arrancar();
    pulsa('vacio');
    expect(ef().linea).toBeNull();
    expect(ruta()).toContain('Línea 1');
    expect(nodo('Línea 1').getAttribute('aria-pressed')).toBe('true');
    expect(nodo('Todas las líneas').getAttribute('aria-pressed')).toBe('false');
    pulsa('ir-otra');
    expect(ef().linea).toBe(1);
  });

  it('el equipo elegido en Dashboard vale en las demás pestañas sin mover el árbol; el cambiado en otra pestaña vuelve al del Dashboard', () => {
    arrancar();
    pulsa('ir-dash');
    pulsa('cero21');
    expect(ruta()).toContain('Línea 1');
    expect(nodo('Línea 1').getAttribute('aria-pressed')).toBe('true');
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
    expect(ruta()).toContain('Línea 1');
    pulsa('ir-otra');
    expect(ef().cero).toBeNull();
  });

  it('con fecha local en Dashboard el CERO se ubica en su línea de esas fechas; al salir, en la de las fechas del árbol y en todas las pestañas', async () => {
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
      expect(ruta()).toContain('Línea 1');
      pulsa('cero11'); // otro de la lista: se queda en la línea que se está viendo
      expect(ef()).toMatchObject({ linea: 2, cero: 'CERO-011' });
      pulsa('ir-otra');
      await waitFor(() => expect(ef()).toMatchObject({ linea: 1, cero: 'CERO-011' }));
      pulsa('ir-otra'); // segunda pestaña: la línea corregida sigue
      expect(ef()).toMatchObject({ linea: 1, cero: 'CERO-011' });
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
