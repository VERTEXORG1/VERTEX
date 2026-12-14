import { act, cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

/* Consola copia del boceto D4: Distribución, vista de una caja y diálogos. Cada prueba importa los módulos de nuevo para poder cambiar el modo demo. */

const b64 = (o: object) => btoa(JSON.stringify(o)).replace(/=+$/, '');
const exp = () => Math.floor(Date.now() / 1000) + 3600;
const tokenAdmin = () => `${b64({ alg: 'none' })}.${b64({ userId: '1', username: 'u', rol: ['ADMINISTRADOR'], exp: exp() })}.x`;
const tokenDemo = () => `${b64({ alg: 'none' })}.${b64({ demo: true, exp: exp() })}.demo`;

function modoDemo() {
  vi.stubEnv('VITE_DEMO_MODE', 'true');
  sessionStorage.setItem('vx_token', tokenDemo());
}

beforeEach(() => {
  sessionStorage.clear();
  vi.resetModules();
});

afterEach(() => {
  cleanup();
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

async function datos() {
  const demo = await import('./plantaDemo');
  const sondas = new Map(demo.sondasDemo().map((s) => [s.rom, s]));
  return { lineas: demo.plantaDemo(), sondas, demo };
}

const respuesta = (cuerpo: unknown, status = 200) => ({ ok: status < 400, status, json: async () => cuerpo });

/** Lista de "Cambios de estado" de ejemplo: un aviso pendiente y uno del historial */
const CAMBIOS = {
  pendientes_total: 1,
  referencia: '2026-11-30T15:15:00.000Z',
  clave_min: 30,
  pendientes: [
    { cambio_num: 11, cero: 'CERO-020', caja: 'L3-C02', inversor_num: 2, tipo: 'SIN_DATOS', prioridad: 'ALTA', estado: 'PENDIENTE', detectado_en: '2026-11-30T15:15:00.000Z', ultima_lectura: '2026-11-27T15:15:00.000Z', motivo: null, nota: null, detalle: 'Dejo de enviar', clasificado_por: null, clasificado_usuario: null, clasificado_en: null, cerrado_por: null, cerrado_en: null },
  ],
  historial: [
    { cambio_num: 12, cero: 'CERO-003', caja: 'L3-C03', inversor_num: 2, tipo: 'REEMPLAZADO', prioridad: 'NORMAL', estado: 'CERRADO', detectado_en: '2026-11-29T10:00:00.000Z', ultima_lectura: '2026-11-29T09:55:00.000Z', motivo: 'RETIRADO', nota: null, detalle: 'Reemplazado por CERO-001', clasificado_por: 'SISTEMA', clasificado_usuario: null, clasificado_en: '2026-11-29T10:00:00.000Z', cerrado_por: 'SISTEMA', cerrado_en: '2026-11-29T10:00:00.000Z' },
  ],
  cortes: [],
};

/** Responde a /api/admin/* con los datos de ejemplo; las escrituras devuelven `escritura` */
async function simularApi(...escrituras: ReturnType<typeof respuesta>[]) {
  const { demo } = await datos();
  const salidas = escrituras.length ? escrituras : [respuesta({ ok: true })];
  let escritas = 0;
  const fetchMock = vi.fn(async (entrada: string, init?: { method?: string }) => {
    const ruta = new URL(entrada).pathname.replace('/api/admin/', '');
    if ((init?.method ?? 'GET') !== 'GET') return salidas[Math.min(escritas++, salidas.length - 1)];
    if (ruta === 'distribucion') return respuesta({ lineas: demo.plantaDemo() });
    if (ruta === 'sondas') return respuesta({ sondas: demo.sondasDemo() });
    if (ruta === 'cambios-estado') return respuesta(CAMBIOS);
    const hist = /^sondas\/([^/]+)\/historial$/.exec(ruta);
    if (hist) return respuesta({ historial: demo.historialSondaDemo(hist[1]) });
    const caja = /^cajas\/([^/]+)$/.exec(ruta);
    if (caja) {
      const d = demo.detalleDemo(caja[1]);
      return d ? respuesta(d) : respuesta({ error: 'Caja no encontrada' }, 404);
    }
    return respuesta({ error: 'Sin datos' }, 404);
  });
  vi.stubGlobal('fetch', fetchMock);
  sessionStorage.setItem('vx_token', tokenAdmin());
  return fetchMock;
}

async function pintarConsola() {
  const { ConsolaPage } = await import('./ConsolaPage');
  const onVolver = vi.fn();
  render(<ConsolaPage onVolver={onVolver} onLogout={vi.fn()} />);
  await screen.findByRole('img', { name: /Línea L1: 5 cajas/ });
  return { onVolver };
}

describe('hora de Colombia', () => {
  it('muestra las fechas en UTC-5', async () => {
    const { fechaHoraColombia, fechaColombia } = await import('./fechaColombia');
    expect(fechaHoraColombia('2026-11-29T03:30:00Z')).toBe('28/11/2026 22:30');
    expect(fechaHoraColombia('2026-11-29T15:05:00Z')).toBe('29/11/2026 10:05');
    expect(fechaColombia('2026-11-01T00:00:00Z')).toBe('31/10/2026');
    expect(fechaColombia('2026-10-05')).toBe('05/10/2026');
    expect(fechaHoraColombia(null)).toBe('—');
  });
});

describe('modo demo', () => {
  it('la consola no se ve nunca en la demo', async () => {
    modoDemo();
    const { puedeVerConsola } = await import('./puedeVerConsola');
    expect(puedeVerConsola()).toBe(false);
    sessionStorage.setItem('vx_token', tokenAdmin());
    expect(puedeVerConsola()).toBe(false);
  });

  it('los botones de escritura de la caja están deshabilitados con su título', async () => {
    modoDemo();
    const planta = await datos();
    const { CajaPage } = await import('./caja/CajaPage');
    const caja = planta.lineas[0].cajas[0];
    render(<CajaPage caja={caja} planta={planta} version={0} onCambio={vi.fn()} onDistribucion={vi.fn()} />);
    for (const nombre of ['Cambiar nodo', 'Editar', '+ Toma', '− Toma', 'Apagar caja']) {
      const b = screen.getByRole('button', { name: nombre }) as HTMLButtonElement;
      expect(b.disabled).toBe(true);
      expect(b.getAttribute('title')).toBe('Solo lectura en la demo');
    }
  });
});

describe('Distribución', () => {
  it('muestra "Disponibles" con sus CEROS al final, y nada si no hay', async () => {
    const planta = await datos();
    const { DistribucionPage } = await import('./distribucion/DistribucionPage');
    const r = render(<DistribucionPage lineas={planta.lineas} onAbrir={vi.fn()} disponibles={['CERO-061', 'CERO-062']} />);
    const bloque = screen.getByRole('region', { name: 'CEROS disponibles' });
    expect(bloque.textContent).toContain('Disponibles');
    expect(bloque.textContent).toContain('2 CEROS');
    expect(within(bloque).getByText('CERO-061')).toBeTruthy();
    expect(r.container.lastElementChild).toBe(bloque);
    r.unmount();
    render(<DistribucionPage lineas={planta.lineas} onAbrir={vi.fn()} />);
    expect(screen.queryByRole('region', { name: 'CEROS disponibles' })).toBeNull();
  });

  it('dibuja las 10 posiciones de cada línea: las activas como caja y las apagadas como fantasma con "Activar"', async () => {
    const planta = await datos();
    const { DistribucionPage } = await import('./distribucion/DistribucionPage');
    const onAbrir = vi.fn();
    render(<DistribucionPage lineas={planta.lineas} onAbrir={onAbrir} />);
    expect(screen.getByRole('img', { name: 'Línea L1: 5 cajas' })).toBeTruthy();
    expect(screen.getByRole('img', { name: 'Línea L3: 3 cajas' })).toBeTruthy();
    expect(screen.getByRole('link', { name: 'Abrir caja L1-C05' })).toBeTruthy();
    // 33 cajas activas (5+7+3+6+8+4) y 27 deshabilitadas: 60 posiciones, ninguna "LIBRE"
    expect(screen.getAllByRole('link', { name: /^Abrir caja/ })).toHaveLength(33);
    expect(screen.getAllByRole('button', { name: /^Activar caja/ })).toHaveLength(27);
    expect(screen.getAllByRole('group', { name: /deshabilitada$/ })).toHaveLength(27);
    expect(screen.queryByText(/LIBRE/)).toBeNull();
    for (let p = 1; p <= 10; p++) {
      const c = `L3-C${String(p).padStart(2, '0')}`;
      expect(screen.getByLabelText(new RegExp(`^(Abrir caja ${c}|Caja ${c} deshabilitada)$`))).toBeTruthy();
    }
    // El cajetín de la línea
    expect(screen.getAllByText('CAJAS ACTIVAS')).toHaveLength(6);
    expect(screen.getAllByText('3 / 10').length).toBeGreaterThan(0);
    // "Activar" pide abrir la caja con el formulario de activación
    fireEvent.click(screen.getByRole('button', { name: 'Activar caja L1-C06' }));
    expect(onAbrir).toHaveBeenLastCalledWith(expect.objectContaining({ caja: 'L1-C06' }), true);
  });

  it('una caja deshabilitada no tiene cables ni conectores hacia la cinta', async () => {
    const planta = await datos();
    const { DistribucionPage } = await import('./distribucion/DistribucionPage');
    const { container } = render(<DistribucionPage lineas={planta.lineas} onAbrir={vi.fn()} />);
    // L3: 3 cajas activas con 3 cables cada una (ESP32, T1, T2) = 9 conectores; las 7 apagadas, ninguno
    expect(container.querySelectorAll('#vx-linea-3 circle[cy="228"]')).toHaveLength(9);
  });

  it('el nodo lleva el código de la caja y su punto es verde solo con nodo y algún CERO; la sonda, verde o roja', async () => {
    const planta = await datos();
    const { DistribucionPage } = await import('./distribucion/DistribucionPage');
    render(<DistribucionPage lineas={planta.lineas} onAbrir={vi.fn()} />);
    expect(screen.getByText('Nodo L1-C01')).toBeTruthy();
    expect(screen.queryByText(/ESP32-L1-C01/)).toBeNull();
    const punto = (codigo: string) => screen.getByLabelText(`Abrir caja ${codigo}`).querySelector('circle')!.getAttribute('fill');
    expect(punto('L1-C01')).toBe('#2FBF6B');
    expect(punto('L3-C03')).toBe('#9AA9B3'); // con nodo pero sin ningún CERO
    expect(punto('L2-C07')).toBe('#9AA9B3'); // sin nodo
    const c1 = screen.getByLabelText('Abrir caja L1-C01');
    expect(c1.textContent).toContain('sonda');
    expect(c1.textContent).not.toContain('sin sonda');
    expect(c1.querySelectorAll('circle[fill="#2FBF6B"]')).toHaveLength(3); // nodo + 2 sondas
    const c2 = screen.getByLabelText('Abrir caja L1-C02');
    expect(c2.textContent).toContain('sin sonda');
    expect(c2.querySelectorAll('circle[fill="#E5483D"]')).toHaveLength(1);
  });

  it('la marca de cada toma calcula sus pendientes y abre un globo que se cierra con X, clic fuera y Esc', async () => {
    const planta = await datos();
    const { DistribucionPage } = await import('./distribucion/DistribucionPage');
    render(<DistribucionPage lineas={planta.lineas} onAbrir={vi.fn()} />);
    // L1-C04 T2: sin CERO, sin sonda y sin inversor
    fireEvent.click(screen.getByRole('button', { name: 'Pendientes de T2 en L1-C04: 3' }));
    const globo = screen.getByRole('dialog', { name: 'Pendientes de la toma 2 de L1-C04' });
    expect(within(globo).getAllByRole('listitem').map((l) => l.textContent)).toEqual(['CERO desconectado', 'Sonda sin conectar', 'Inversor sin asignar']);
    fireEvent.click(within(globo).getByRole('button', { name: 'Cerrar pendientes' }));
    expect(screen.queryByRole('dialog')).toBeNull();
    // solo la demo trae sondas irregulares
    fireEvent.click(screen.getByRole('button', { name: 'Pendientes de T2 en L1-C03: 1' }));
    expect(within(screen.getByRole('dialog')).getByText('La sonda envía datos de forma irregular')).toBeTruthy();
    fireEvent.keyDown(document, { key: 'Escape' });
    expect(screen.queryByRole('dialog')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Pendientes de T2 en L1-C02: 1' }));
    expect(within(screen.getByRole('dialog')).getAllByRole('listitem').map((l) => l.textContent)).toEqual(['Sonda sin conectar']);
    fireEvent.mouseDown(document.body);
    expect(screen.queryByRole('dialog')).toBeNull();
    // una toma completa no tiene pendientes: "Sin eventos" y no es un botón
    expect(screen.queryByRole('button', { name: /Pendientes de T1 en L1-C01/ })).toBeNull();
    expect(screen.getAllByText('Sin eventos').length).toBeGreaterThan(0);
  });

  it('pendientesToma solo devuelve lo calculable; lo irregular existe solo si la demo lo marca', async () => {
    const { pendientesToma } = await import('./pendientes');
    const completa = { toma: 1, conectada: true, inversor: { serie: 'S', modelo: 'GA500', perfil: null, desde: '' }, cero: 'CERO-001', sonda: { rom: 'R', alias: null } };
    expect(pendientesToma(completa)).toEqual([]);
    expect(pendientesToma({ ...completa, sonda: null })).toEqual(['Sonda sin conectar']);
    expect(pendientesToma({ ...completa, cero: null, inversor: null })).toEqual(['CERO desconectado', 'Inversor sin asignar']);
    expect(pendientesToma({ ...completa, sonda_irregular: true })).toEqual(['La sonda envía datos de forma irregular']);
    const { CAJAS_DEMO } = await import('./plantaDemo');
    const irregulares = CAJAS_DEMO.flatMap((c) => c.tomas).filter((t) => t.sonda_irregular);
    expect(irregulares.length).toBeGreaterThanOrEqual(1);
    expect(irregulares.length).toBeLessThanOrEqual(2);
  });

  it('la leyenda de las marcas va arriba del riel de avisos y de las líneas', async () => {
    const planta = await datos();
    const { DistribucionPage } = await import('./distribucion/DistribucionPage');
    render(<DistribucionPage lineas={planta.lineas} onAbrir={vi.fn()} />);
    const leyenda = screen.getByText(/CÓMO LEER/);
    const riel = screen.getByText('Baliza encendida');
    const linea = screen.getByRole('img', { name: 'Línea L1: 5 cajas' });
    expect(leyenda.compareDocumentPosition(riel) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(riel.compareDocumentPosition(linea) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(screen.getByRole('button', { name: /Exportar lista/ })).toBeTruthy();
  });

  it('el clic y la tecla Enter en una caja avisan cuál se abre', async () => {
    const planta = await datos();
    const { DistribucionPage } = await import('./distribucion/DistribucionPage');
    const onAbrir = vi.fn();
    render(<DistribucionPage lineas={planta.lineas} onAbrir={onAbrir} />);
    fireEvent.click(screen.getByRole('link', { name: 'Abrir caja L1-C02' }));
    expect(onAbrir).toHaveBeenLastCalledWith(expect.objectContaining({ caja: 'L1-C02' }));
    fireEvent.keyDown(screen.getByRole('link', { name: 'Abrir caja L1-C03' }), { key: 'Enter' });
    expect(onAbrir).toHaveBeenLastCalledWith(expect.objectContaining({ caja: 'L1-C03' }));
  });

  it('los cables pulsan solo en las cajas con algún CERO y, por toma, solo si la toma tiene CERO', async () => {
    const planta = await datos();
    const { DistribucionPage } = await import('./distribucion/DistribucionPage');
    const { container } = render(<DistribucionPage lineas={planta.lineas} onAbrir={vi.fn()} />);
    const pulsos = (n: number) => container.querySelectorAll(`#vx-linea-${n} path[class*="pulse"]`).length;
    // L3: C01 y C02 completas (3 cables cada una) y C03 con nodo pero sin ningún CERO: ninguno
    expect(pulsos(3)).toBe(6);
    // L1: C01, C02, C03 y C05 con 3; C04 tiene un solo CERO: ESP32 y T1 = 2
    expect(pulsos(1)).toBe(3 * 4 + 2);
  });

  it('una caja sin ningún CERO conectado no muestra pulso y sus cables quedan grises', async () => {
    const planta = await datos();
    planta.lineas[0].cajas[0].tomas.forEach((t) => (t.cero = null));
    const { DistribucionPage } = await import('./distribucion/DistribucionPage');
    const { container } = render(<DistribucionPage lineas={planta.lineas} onAbrir={vi.fn()} />);
    const linea = container.querySelector('#vx-linea-1')!;
    // L1: C02, C03 y C05 con 3 pulsos y C04 con 2; la C01 ya no tiene ninguno
    expect(linea.querySelectorAll('path[class*="pulse"]')).toHaveLength(11);
    // conectores grises: los 3 de la C01 y el T2 de la C04
    expect(linea.querySelectorAll('circle[cy="228"][fill="#E8EEF3"]')).toHaveLength(4);
  });
});

describe('Registro de cambios (F04)', () => {
  it('la barra lo abre y la Distribución vuelve', async () => {
    const mock = await simularApi();
    await pintarConsola();
    const base = mock.getMockImplementation()!;
    mock.mockImplementation(async (u: string, i?: { method?: string }) =>
      new URL(u).pathname.endsWith('/auditoria')
        ? respuesta({ filas: [], contadores: { cambios: 0, manuales: 0, automaticos: 0, fallos: 0 }, porArea: { todo: 0, SEG: 0, PLA: 0, AJU: 0, PRO: 0, MAN: 0 }, desplazar: 0, tam: 25 })
        : base(u, i),
    );
    fireEvent.click(screen.getByRole('button', { name: 'Registro de cambios' }));
    await screen.findByText('Nada coincide con estos filtros.');
    expect(screen.getByRole('button', { name: 'Registro de cambios' }).getAttribute('aria-current')).toBe('page');
    expect(screen.getByRole('button', { name: 'Distribución' }).getAttribute('aria-current')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Distribución' }));
    await screen.findByRole('img', { name: /Línea L1: 5 cajas/ });
  });
});

describe('Cambios de estado (punto 2)', () => {
  it('muestra los pendientes con prioridad y clasifica con un motivo', async () => {
    const fetchMock = await simularApi();
    await pintarConsola();
    const nav = screen.getByRole('navigation', { name: 'Secciones de la consola' });
    fireEvent.click(await within(nav).findByRole('button', { name: /Cambios de estado/ }));
    expect(await screen.findByText('CERO-020')).toBeTruthy();
    expect(screen.getByText('Alta')).toBeTruthy();
    expect(screen.getByText('Dejó de enviar')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Clasificar' }));
    const boton = screen.getAllByRole('button', { name: 'Clasificar' }).at(-1)!;
    expect(boton.hasAttribute('disabled')).toBe(true);
    fireEvent.click(screen.getByLabelText('Sonda dañada'));
    fireEvent.change(screen.getByLabelText('Nota (opcional)'), { target: { value: 'cable suelto' } });
    fireEvent.click(boton);
    await waitFor(() => expect(fetchMock.mock.calls.some((c) => c[1]?.method === 'POST')).toBe(true));
    const post = fetchMock.mock.calls.find((c) => c[1]?.method === 'POST')!;
    expect(post[0]).toContain('/api/admin/cambios-estado/11/clasificar');
    expect(JSON.parse((post[1] as { body: string }).body)).toEqual({ motivo: 'SONDA_DANADA', nota: 'cable suelto' });
  });

  it('el historial dice quién clasificó (sistema) y que el reemplazo no fue alerta', async () => {
    await simularApi();
    await pintarConsola();
    const nav = screen.getByRole('navigation', { name: 'Secciones de la consola' });
    fireEvent.click(await within(nav).findByRole('button', { name: /Cambios de estado/ }));
    fireEvent.click(await screen.findByRole('button', { name: /^Historial/ }));
    expect(screen.getByText('CERO-003')).toBeTruthy();
    expect(screen.getByText('Sistema')).toBeTruthy();
    expect(screen.getByText('Sin alerta')).toBeTruthy();
  });
});

describe('Cambios de estado: columna y refresco', () => {
  it('la columna trae Pendientes, Historial y Cortes de energía con su número; elegir una cambia el título y la tabla', async () => {
    await simularApi();
    await pintarConsola();
    const nav = screen.getByRole('navigation', { name: 'Secciones de la consola' });
    fireEvent.click(await within(nav).findByRole('button', { name: /Cambios de estado/ }));
    await screen.findByText('CERO-020');
    const col = screen.getByRole('complementary', { name: 'Cambios de estado' });
    const filas = within(col).getAllByRole('button').filter((b) => b.hasAttribute('aria-pressed'));
    expect(filas.map((b) => b.textContent)).toEqual(['Pendientes1', 'Historial1', 'Cortes de energía0']);
    expect(filas[0].getAttribute('aria-pressed')).toBe('true');
    expect(screen.getByRole('heading', { name: 'Cambios de estado · Pendientes' })).toBeTruthy();
    // La pestaña de la barra queda marcada y ya no hay «Revisar ahora» ni pestañas arriba
    expect(within(screen.getByRole('navigation', { name: 'Secciones de la consola' })).getByRole('button', { name: /Cambios de estado/ }).getAttribute('aria-current')).toBe('page');
    expect(screen.queryByRole('button', { name: 'Revisar ahora' })).toBeNull();
    expect(screen.queryByRole('tab')).toBeNull();
    expect(screen.getByText(/^Actualizado \d{2}:\d{2}$/)).toBeTruthy();
    fireEvent.click(filas[2]);
    expect(await screen.findByRole('heading', { name: 'Cambios de estado · Cortes de energía' })).toBeTruthy();
    expect(screen.getByText(/Sin cortes de energía/)).toBeTruthy();
    expect(screen.queryByText('CERO-020')).toBeNull();
  });

  it('la lista se vuelve a pedir sola a los 5 minutos', async () => {
    vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout', 'Date'] });
    try {
      const mock = await simularApi();
      const { ConsolaPage } = await import('./ConsolaPage');
      render(<ConsolaPage onVolver={vi.fn()} onLogout={vi.fn()} />);
      await act(async () => {
        await vi.advanceTimersByTimeAsync(50);
      });
      const pedidos = () => mock.mock.calls.filter(([u]) => new URL(u).pathname.endsWith('/cambios-estado')).length;
      const antes = pedidos();
      expect(antes).toBeGreaterThan(0);
      await act(async () => {
        await vi.advanceTimersByTimeAsync(5 * 60 * 1000 + 100);
      });
      expect(pedidos()).toBeGreaterThan(antes);
    } finally {
      vi.useRealTimers();
    }
  });
});

describe('Recuadro en «L» en todas las pantallas', () => {
  it('Distribución, Cambios, Registro y Producción llevan su columna y marcan su pestaña; la vista de una caja no', async () => {
    const mock = await simularApi();
    await pintarConsola();
    const base = mock.getMockImplementation()!;
    mock.mockImplementation(async (u: string, i?: { method?: string }) => {
      const ruta = new URL(u).pathname;
      if (ruta.endsWith('/auditoria')) return respuesta({ filas: [], contadores: { cambios: 0, manuales: 0, automaticos: 0, fallos: 0 }, porArea: { todo: 0, SEG: 0, PLA: 0, AJU: 0, PRO: 0, MAN: 0 }, desplazar: 0, tam: 50 });
      if (ruta === '/api/produccion/lotes') return respuesta({ lotes: [], recuadros: null });
      return base(u, i);
    });
    const nav = () => screen.getByRole('navigation', { name: 'Secciones de la consola' });
    expect(screen.getByRole('complementary', { name: 'Líneas y avisos' })).toBeTruthy();
    fireEvent.click(within(nav()).getByRole('button', { name: /Cambios de estado/ }));
    await screen.findByRole('complementary', { name: 'Cambios de estado' });
    fireEvent.click(within(nav()).getByRole('button', { name: 'Registro de cambios' }));
    await screen.findByRole('complementary', { name: 'Áreas y fechas' });
    expect(within(nav()).getByRole('button', { name: 'Registro de cambios' }).getAttribute('aria-current')).toBe('page');
    fireEvent.click(within(nav()).getByRole('button', { name: 'Producción' }));
    const col = await screen.findByRole('complementary', { name: 'Programa de producción' });
    expect(within(col).getByRole('button', { name: 'Pegar programa' })).toBeTruthy();
    expect(within(nav()).getByRole('button', { name: 'Producción' }).getAttribute('aria-current')).toBe('page');
    fireEvent.click(within(nav()).getByRole('button', { name: 'Distribución' }));
    await screen.findByRole('complementary', { name: 'Líneas y avisos' });
    fireEvent.click(screen.getByRole('link', { name: 'Abrir caja L1-C01' }));
    await screen.findByRole('navigation', { name: 'Camino' });
    expect(screen.queryByRole('complementary', { name: 'Líneas y avisos' })).toBeNull();
  });

  it('teléfono acostado: «celular» es solo el vertical, así que la L también se ve acostado', async () => {
    const consultas: string[] = [];
    vi.stubGlobal('matchMedia', (q: string) => {
      consultas.push(q);
      return { matches: false, media: q, addEventListener: () => undefined, removeEventListener: () => undefined };
    });
    const { useCelular } = await import('./useCelular');
    function Sonda() {
      return <span>{useCelular() ? 'vertical' : 'no vertical'}</span>;
    }
    render(<Sonda />);
    expect(consultas[0]).toContain('max-width: 767px');
    expect(consultas[0]).toContain('not ((orientation: landscape) and (max-height: 500px))');
    expect(screen.getByText('no vertical')).toBeTruthy();
  });
});

describe('Navegación de la consola', () => {
  it('la barra tiene Dashboard, Distribución y Cambios de estado en la Distribución', async () => {
    await simularApi();
    const { onVolver } = await pintarConsola();
    const nav = screen.getByRole('navigation', { name: 'Secciones de la consola' });
    await within(nav).findByText('1');
    expect(within(nav).getAllByRole('button').map((b) => b.textContent)).toEqual(['Dashboard', 'Distribución', 'Cambios de estado1', 'Registro de cambios', 'Producción', 'Errores del minado']);
    expect(screen.queryByRole('button', { name: 'Detalle' })).toBeNull();
    fireEvent.click(within(nav).getByRole('button', { name: 'Dashboard' }));
    expect(onVolver).toHaveBeenCalled();
  });

  it('el clic en una caja muestra solo esa caja y las migas vuelven', async () => {
    await simularApi();
    await pintarConsola();
    fireEvent.click(screen.getByRole('link', { name: 'Abrir caja L1-C01' }));
    const migas = await screen.findByRole('navigation', { name: 'Camino' });
    expect(within(migas).getAllByRole('button').map((b) => b.textContent)).toEqual(['← Volver', 'Distribución', 'Línea L1']);
    // La barra muestra Dashboard, Distribución y Detalle (la activa)
    const barra = screen.getByRole('navigation', { name: 'Secciones de la consola' });
    expect(within(barra).getAllByRole('button').map((b) => b.textContent)).toEqual(['Dashboard', 'Distribución', 'Detalle', expect.stringMatching(/^Cambios de estado/), 'Registro de cambios', 'Producción', 'Errores del minado']);
    expect(within(barra).getByRole('button', { name: 'Detalle' }).getAttribute('aria-current')).toBe('page');
    expect(within(barra).getByRole('button', { name: 'Distribución' }).getAttribute('aria-current')).toBeNull();
    expect(within(migas).getByText('L1-C01')).toBeTruthy();
    // Solo esa caja: ya no se ven las otras
    expect(screen.queryByRole('link', { name: /^Abrir caja/ })).toBeNull();
    expect(screen.getByRole('img', { name: /Figura de la caja L1-C01/ })).toBeTruthy();
    const arbol = screen.getByRole('complementary', { name: 'Árbol de la caja L1-C01' });
    expect(within(arbol).getByText('Nodo ESP32')).toBeTruthy();
    expect(within(arbol).getByText('Toma 1')).toBeTruthy();
    expect(within(arbol).getByText('Toma 2')).toBeTruthy();
    expect(within(arbol).getAllByText('Inversor GA500')).toHaveLength(2);
    expect(within(arbol).getByText('CERO-001 (motor)')).toBeTruthy();
    expect(within(arbol).getAllByText('Sonda').length).toBeGreaterThan(0);
    for (const nombre of ['Cambiar nodo', 'Editar', '+ Toma', 'Apagar caja']) expect(screen.getByRole('button', { name: nombre })).toBeTruthy();

    fireEvent.click(within(migas).getByRole('button', { name: 'Línea L1' }));
    expect(await screen.findByRole('img', { name: 'Línea L1: 5 cajas' })).toBeTruthy();
    expect(screen.queryByRole('navigation', { name: 'Camino' })).toBeNull();
  });

  it('la ficha cambia al elegir un punto de la figura o un nombre del árbol', async () => {
    await simularApi();
    await pintarConsola();
    fireEvent.click(screen.getByRole('link', { name: 'Abrir caja L1-C01' }));
    const ficha = await screen.findByRole('complementary', { name: 'Ficha técnica' });
    expect(within(ficha).getByText('FICHA TÉCNICA · MOTOR')).toBeTruthy();
    expect(within(ficha).getByRole('heading', { name: 'CERO-001' })).toBeTruthy();
    expect(within(ficha).getByText('Llega en la Etapa 4')).toBeTruthy();

    fireEvent.click(screen.getByRole('button', { name: 'Elegir motor CERO-002' }));
    expect(within(ficha).getByRole('heading', { name: 'CERO-002' })).toBeTruthy();

    fireEvent.click(screen.getByRole('button', { name: 'Elegir conexión de la sonda de la toma 1' }));
    expect(within(ficha).getByText('FICHA TÉCNICA · SONDA')).toBeTruthy();
    expect(await within(ficha).findByText('HISTORIAL DE LA SONDA')).toBeTruthy();
    expect(within(ficha).getByRole('button', { name: 'Mover sonda' })).toBeTruthy();

    const arbol = screen.getByRole('complementary', { name: 'Árbol de la caja L1-C01' });
    fireEvent.click(within(arbol).getByText('Nodo ESP32'));
    expect(within(ficha).getByText('FICHA TÉCNICA · NODO ESP32')).toBeTruthy();
  });

  it('una toma sin inversor, CERO ni sonda se ve vacía con "—"', async () => {
    const planta = await datos();
    const caja = planta.lineas[0].cajas[0];
    caja.tomas = [...caja.tomas, { toma: 3, conectada: true, inversor: null, cero: null, sonda: null }];
    const { CajaPage } = await import('./caja/CajaPage');
    render(<CajaPage caja={caja} planta={planta} version={0} onCambio={vi.fn()} onDistribucion={vi.fn()} />);
    const arbol = screen.getByRole('complementary', { name: 'Árbol de la caja L1-C01' });
    expect(within(arbol).getByText('Toma 3')).toBeTruthy();
    expect(within(arbol).getByText('Sin inversor')).toBeTruthy();
    expect(within(arbol).getByText('Sin CERO')).toBeTruthy();
    expect(within(arbol).getByText('Sin sonda')).toBeTruthy();
    expect(screen.getByRole('img', { name: /3 tomas/ })).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Elegir el motor de la toma 3 (sin CERO)' })).toBeTruthy();
  });

  it('"← Volver" regresa a la Distribución y "Detalle" desaparece de la barra', async () => {
    await simularApi();
    await pintarConsola();
    fireEvent.click(screen.getByRole('link', { name: 'Abrir caja L1-C01' }));
    const migas = await screen.findByRole('navigation', { name: 'Camino' });
    fireEvent.click(within(migas).getByRole('button', { name: '← Volver' }));
    expect(await screen.findByRole('img', { name: 'Línea L1: 5 cajas' })).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Detalle' })).toBeNull();
    // La pestaña "Distribución" de la barra también vuelve
    fireEvent.click(screen.getByRole('link', { name: 'Abrir caja L1-C01' }));
    await screen.findByRole('navigation', { name: 'Camino' });
    const barra = screen.getByRole('navigation', { name: 'Secciones de la consola' });
    fireEvent.click(within(barra).getByRole('button', { name: 'Distribución' }));
    expect(await screen.findByRole('img', { name: 'Línea L1: 5 cajas' })).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Detalle' })).toBeNull();
  });

  it('en la vista de la caja las señales de la sonda solo salen si la toma tiene sonda', async () => {
    await simularApi();
    const { demo } = await datos();
    const { CajaPage } = await import('./caja/CajaPage');
    const planta = await datos();
    const completa = demo.CAJAS_DEMO.find((c) => c.caja === 'L1-C01')!;
    const r1 = render(<CajaPage caja={completa} planta={planta} version={0} onCambio={vi.fn()} onDistribucion={vi.fn()} />);
    // consulta (rombo ámbar) y respuesta (punto cian) de las dos tomas
    expect(r1.container.querySelectorAll('svg[role="img"] animateMotion').length).toBeGreaterThanOrEqual(4);
    r1.unmount();
    const sinSonda = { ...completa, tomas: completa.tomas.map((t) => ({ ...t, sonda: null })) };
    const r2 = render(<CajaPage caja={sinSonda} planta={planta} version={0} onCambio={vi.fn()} onDistribucion={vi.fn()} />);
    expect(r2.container.querySelectorAll('svg[role="img"] animateMotion')).toHaveLength(0);
  });

  it('"Activar" en una caja deshabilitada abre su vista ya con el formulario de activación', async () => {
    await simularApi();
    await pintarConsola();
    fireEvent.click(screen.getByRole('button', { name: 'Activar caja L1-C06' }));
    expect(await screen.findByRole('dialog', { name: 'Activar L1-C06' })).toBeTruthy();
    expect(await screen.findByText(/L1-C06 está apagada/)).toBeTruthy();
  });
});

describe('Diálogos', () => {
  async function abrirEditar() {
    await simularApi();
    await pintarConsola();
    fireEvent.click(screen.getByRole('link', { name: 'Abrir caja L1-C01' }));
    fireEvent.click(await screen.findByRole('button', { name: 'Editar' }));
    return screen.getByRole('dialog', { name: 'Editar L1-C01' });
  }

  it('la X de arriba a la derecha cierra el diálogo', async () => {
    const dialogo = await abrirEditar();
    fireEvent.click(within(dialogo).getByRole('button', { name: 'Cerrar (Esc)' }));
    expect(screen.queryByRole('dialog')).toBeNull();
  });

  it('Esc cierra el diálogo', async () => {
    await abrirEditar();
    fireEvent.keyDown(document, { key: 'Escape' });
    expect(screen.queryByRole('dialog')).toBeNull();
  });

  it('Esc cierra solo el diálogo de encima (la confirmación con contraseña)', async () => {
    // La primera escritura (registrar el inversor) sale bien; la segunda pide confirmar con la contraseña
    await simularApi(respuesta({ ok: true }), respuesta({ error: 'x', mensaje: 'La toma ya tiene otro inversor.', codigo: 'REEMPLAZO_REQUIERE_CONFIRMACION' }, 409));
    await pintarConsola();
    fireEvent.click(screen.getByRole('link', { name: 'Abrir caja L1-C01' }));
    fireEvent.click(await screen.findByRole('button', { name: 'Editar motor' }));
    const dialogo = screen.getByRole('dialog', { name: 'Asignar inversor en L1-C01' });
    expect((within(dialogo).getByLabelText(/Dirección Modbus/) as HTMLInputElement).value).toBe('');
    expect((within(dialogo).getByRole('button', { name: 'Asignar inversor' }) as HTMLButtonElement).disabled).toBe(true);
    fireEvent.change(within(dialogo).getByLabelText(/Dirección Modbus/), { target: { value: '5' } });
    fireEvent.change(within(dialogo).getByLabelText('Motivo (obligatorio)'), { target: { value: 'Cambio de motor' } });
    fireEvent.click(within(dialogo).getByRole('button', { name: 'Asignar inversor' }));
    await screen.findByLabelText('Tu contraseña');
    await waitFor(() => expect(screen.getAllByRole('dialog')).toHaveLength(2));
    fireEvent.keyDown(document, { key: 'Escape' });
    await waitFor(() => expect(screen.getAllByRole('dialog')).toHaveLength(1));
    expect(screen.queryByLabelText('Tu contraseña')).toBeNull();
  });
});

describe('Asignar inversor · motor', () => {
  it('envía motor_codigo y muestra el aviso si el backend responde MOTOR_REQUERIDO', async () => {
    const mock = await simularApi(respuesta({ ok: true }), respuesta({ error: 'x', codigo: 'MOTOR_REQUERIDO' }, 400));
    await pintarConsola();
    fireEvent.click(screen.getByRole('link', { name: 'Abrir caja L1-C01' }));
    fireEvent.click(await screen.findByRole('button', { name: 'Editar motor' }));
    const dialogo = screen.getByRole('dialog', { name: 'Asignar inversor en L1-C01' });
    fireEvent.change(within(dialogo).getByLabelText(/Dirección Modbus/), { target: { value: '5' } });
    fireEvent.change(within(dialogo).getByLabelText('Código del motor (opcional)'), { target: { value: 'M-2' } });
    fireEvent.change(within(dialogo).getByLabelText('Motivo (obligatorio)'), { target: { value: 'x' } });
    fireEvent.click(within(dialogo).getByRole('button', { name: 'Asignar inversor' }));
    expect(await within(dialogo).findByText('Ese CERO tiene varios motores: indica el código del motor')).toBeTruthy();
    const cuerpos = mock.mock.calls.map((c: unknown[]) => String((c[1] as { body?: string } | undefined)?.body ?? ''));
    expect(cuerpos.some((b: string) => b.includes('"motor_codigo":"M-2"'))).toBe(true);
  });
});

describe('ConfirmarTraslado', () => {
  it('reintenta con la contraseña y sin guardarla', async () => {
    sessionStorage.setItem('vx_token', tokenAdmin());
    const fetchMock = vi
      .fn()
      .mockResolvedValueOnce({ ok: false, status: 409, json: async () => ({ error: 'La sonda está en CERO-010.', requiereConfirmacion: true, ceroActual: 'CERO-010' }) })
      .mockResolvedValueOnce({ ok: true, status: 200, json: async () => ({ rom: 'X' }) });
    vi.stubGlobal('fetch', fetchMock);
    const onHecho = vi.fn();
    const { TrasladarSonda } = await import('./caja/TrasladarSonda');
    render(<TrasladarSonda rom="28FF641E8C160471" ceroActual="CERO-010" ceros={['CERO-010', 'CERO-012']} onHecho={onHecho} />);

    fireEvent.click(screen.getByRole('button', { name: 'Mover sonda' }));
    fireEvent.change(screen.getByLabelText('Pasar la sonda a'), { target: { value: 'CERO-012' } });
    fireEvent.change(screen.getByLabelText('Motivo (obligatorio)'), { target: { value: 'Cambio de motor' } });
    fireEvent.click(screen.getByRole('button', { name: 'Trasladar sonda' }));

    const campo = await screen.findByLabelText('Tu contraseña');
    expect(screen.getByText('La sonda está en CERO-010.')).toBeTruthy();
    expect((screen.getByRole('button', { name: 'Confirmar cambio' }) as HTMLButtonElement).disabled).toBe(true);
    fireEvent.change(campo, { target: { value: 'Clave-De-Prueba-1' } });
    fireEvent.click(screen.getByRole('button', { name: 'Confirmar cambio' }));

    await waitFor(() => expect(onHecho).toHaveBeenCalled());
    expect(fetchMock).toHaveBeenCalledTimes(2);
    const primera = JSON.parse(fetchMock.mock.calls[0][1].body);
    expect(primera.confirmarTraslado).toBeUndefined();
    expect(primera.password_actual).toBeUndefined();
    const segunda = JSON.parse(fetchMock.mock.calls[1][1].body);
    expect(segunda).toMatchObject({ rom: '28FF641E8C160471', confirmarTraslado: true, password_actual: 'Clave-De-Prueba-1' });
    expect(fetchMock.mock.calls[1][0]).toContain('/api/admin/ceros/CERO-012/sonda');
    expect(JSON.stringify({ ...sessionStorage })).not.toContain('Clave-De-Prueba-1');
    expect(JSON.stringify({ ...localStorage })).not.toContain('Clave-De-Prueba-1');
  });
});
