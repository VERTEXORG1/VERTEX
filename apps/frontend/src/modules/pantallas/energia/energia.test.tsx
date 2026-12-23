import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { RespuestaEnergia } from '../../../contracts/energia';
import { PantallaEnergia, EnergiaVista } from '../PantallaEnergia';
import { FranjaProvider, RanuraFranja } from '../franja';
import { SeleccionProvider, useSeleccion } from '../seleccion';

vi.mock('./energia.service', () => ({ fetchEnergia: vi.fn(), guardarPrecioProducto: vi.fn(), guardarTarifa: vi.fn() }));
import { fetchEnergia, guardarPrecioProducto, guardarTarifa } from './energia.service';

afterEach(() => { cleanup(); vi.clearAllMocks(); });

const ceros = ['CERO-021', 'CERO-022', 'CERO-023', 'CERO-024', 'CERO-025'].map((cero, i) => ({ cero, linea: 2, caja: `C${i + 1}`, kwh: i === 4 ? null : 487.16, horas: 10, enMarcha: i < 2 }));
const BASE: RespuestaEnergia = {
  desde: '2026-12-01T05:00:00Z', hasta: '2026-12-04T15:00:00Z', modo: 'mes', loteId: null, soloLinea: null, verCostos: true, tarifaVigente: 812,
  flujo: {
    totalKwh: 2435.8,
    lineas: [1, 2, 3, 4, 5, 6].map((n) => (n === 2 ? { linea: 2, kwh: 2435.8, pct: 100, activa: true } : { linea: n, kwh: null, pct: null, activa: false })),
    ceros,
  },
  lotes: [{ loteId: 7, codigo: 'L2-2612-01', linea: 2, producto: 'Travertino <b>', formato: '45×90', desde: '2026-12-01T05:00:00Z', hasta: null }],
  medidores: [],
  precios: { tarifas: [{ desde: '2026-11-01', hasta: null, copKwh: 812, esEstimado: true, fuente: null }], productos: [] },
  oportunidad: [1, 2, 3, 4, 5, 6].map((n) => ({ linea: n, activa: n === 2, lote: null, minParados: null, piezasMin: null, areaM2: null, formato: null, m2Perdidos: null, copM2: null, cop: null })),
  informe: [1, 2, 3, 4, 5, 6].map((n) => ({ linea: n, activa: n === 2, kwh: null, energiaCop: null, horasTecnico: null, manoObraCop: null, repuestosUnd: null, repuestosCop: null, oportunidadCop: null })),
};
const envol = (hijo: React.ReactNode) => <FranjaProvider><RanuraFranja />{hijo}</FranjaProvider>;
const vista = (o: Partial<React.ComponentProps<typeof EnergiaVista>> = {}) =>
  render(envol(<EnergiaVista datos={BASE} modo="mes" loteSel={null} lotes={BASE.lotes} {...o} />));
const cajas = () => document.querySelector('.enCajas')!.textContent!;

describe('Energía y costos (boceto con datos reales)', () => {
  it('flujo: L2 con 2.435,8 kWh y 5 ventiladores; los que están en marcha giran', () => {
    const { container } = vista();
    const txt = container.querySelector('svg[aria-label="Flujo de energía"]')!.textContent!;
    expect(txt).toContain('2.435,8 kWh');
    expect(container.querySelectorAll('.ene-ven')).toHaveLength(5);
    expect(container.querySelectorAll('.fan.on')).toHaveLength(2);
    expect(container.querySelector('.ene-ven title')!.textContent).toContain('CERO-021 · 487,2 kWh');
    expect(document.querySelector('.enCajas')).toBeNull();
    expect(container.querySelector('.strip')).toBeNull();
    expect(document.querySelectorAll('.frSubs .frSub')).toHaveLength(4);
  });

  it('nulos salen como «—»', () => {
    const { container } = vista();
    expect(container.querySelectorAll('.ene-ven title')[4].textContent).toContain('CERO-025 · — kWh');
    expect(container.querySelector('[data-fila="1"]')!.textContent).toContain('—');
  });

  it('sin VER_COSTOS: candado en Precios y Costo de oportunidad', () => {
    const d = { ...BASE, verCostos: false, tarifaVigente: null };
    const { container } = vista({ datos: d });
    fireEvent.click(screen.getByText('Precios'));
    expect(container.textContent).toContain('Tu rol no tiene los permisos necesarios para acceder a esta información.');
    fireEvent.click(screen.getByText('Costo de oportunidad'));
    expect(container.textContent).toContain('Tu rol no tiene los permisos necesarios para acceder a esta información.');
  });

  it('con VER_COSTOS los botones que escriben están deshabilitados y la oportunidad vacía sale «—»', () => {
    const { container } = vista();
    fireEvent.click(screen.getByText('Precios'));
    expect(screen.queryByText('Guardar vigencia')).toBeNull();
    expect(container.textContent).not.toContain('Precios editables con vigencia');
    expect(container.textContent).toContain('Sin precios por producto registrados en la base');
    fireEvent.click(screen.getByText('Costo de oportunidad'));
    expect(screen.getByText('Descargar Excel (CSV)').getAttribute('href')).toMatch(/^data:text\/csv/);
    expect(container.querySelector('.tlin')!.textContent).toContain('—');
  });

  it('medidores: sin contadores → mensaje; con contadores, tabla y cobertura', () => {
    const { container, rerender } = vista();
    fireEvent.click(screen.getByText('Medidores'));
    expect(container.textContent).toContain('Sin contadores registrados en la base');
    expect(screen.queryByText('+ Lectura del mes')).toBeNull();
    const d = { ...BASE, medidores: [
      { codigo: 'MED-L2', nombre: 'Contador <línea> 2', ambito: 'LINEA', linea: 2, lecturas: [{ mes: '2026-11', kwh: 10000 }] },
      { codigo: 'MED-PLANTA', nombre: 'General', ambito: 'PLANTA', linea: null, lecturas: [{ mes: '2026-11', kwh: 20000 }] },
    ] };
    rerender(envol(<EnergiaVista datos={d} modo="mes" loteSel={null} lotes={[]} />));
    expect(container.textContent).toContain('MED-L2');
    expect(container.textContent).toContain('Contador <línea> 2');
    expect(container.querySelectorAll('tbody tr')).toHaveLength(2);
    expect(cajas()).toContain('1 de línea + 1 de planta');
    expect(container.textContent).toContain('Contadores y lecturas se registran en Administración › Tablas › Energía.');
    expect(screen.queryByText('Contadores → Tablas')).toBeNull();
  });

  it('línea elegida: su fila con borde cian y las demás al 30 %; CERO elegido con aro; clic en ventilador elige el CERO', () => {
    const onCero = vi.fn();
    const { container } = vista({ linea: 2, cero: 'CERO-022', onCero });
    expect(container.querySelector('[data-fila="2"]')!.getAttribute('opacity')).toBe('1');
    expect(container.querySelector('[data-fila="1"]')!.getAttribute('opacity')).toBe('0.3');
    expect(container.querySelector('[data-fila="2"] rect.hb')!.getAttribute('style')).toContain('#2BE0F0');
    const aros = container.querySelectorAll('circle[r="22"]');
    expect(aros).toHaveLength(1);
    expect(aros[0].closest('.ene-ven')!.getAttribute('data-cero')).toBe('CERO-022');
    fireEvent.click(container.querySelector('[data-cero="CERO-023"]')!);
    expect(onCero).toHaveBeenCalledWith('CERO-023', 2);
  });

  it('escapa textos de la base', () => {
    const { container } = vista({ modo: 'lote', loteSel: 7 });
    expect(container.querySelector('[data-lcaja="2"] .enNomL')!.textContent).toBe('L2-2612-01 · Travertino <b>…');
    expect(container.querySelector('[data-lcaja="2"] > title')!.textContent).toBe('L2-2612-01 · Travertino <b> 45×90');
    expect(container.querySelector('[data-lcaja="2"] b')).toBeNull();
  });
});

describe('Menú «Equipos»', () => {
  it('lista CEROS, tramos y otros sin datos (conteo 0 y «—»), soportes deshabilitado; desmarcar baja el total y atenúa el ventilador', () => {
    const { container } = vista();
    fireEvent.click(screen.getByRole('button', { name: /^Equipos/ }));
    const panel = document.querySelector('.enpanel')!;
    expect(panel.textContent).toContain('CEROS 51.948,6 kWh');
    expect(panel.textContent).toContain('Tramos de correa 0—');
    expect(panel.textContent).toContain('Soportes 0sin dato');
    expect(panel.querySelector('[title="Aún no hay soportes en el modelo de datos"]')).not.toBeNull();
    expect(panel.querySelector('.entot')!.textContent).toContain('1.948,6 kWh');
    fireEvent.click(document.querySelector('[data-eopen="CERO"]')!);
    fireEvent.click(document.querySelector('[data-eeq="CERO:CERO-021"]')!);
    expect(document.querySelector('.entot')!.textContent).toContain('1.461,5 kWh');
    expect(container.querySelector('svg.sheet')!.textContent).toContain('1.461,5');
    expect(container.querySelector('[data-cero="CERO-021"]')!.getAttribute('opacity')).toBe('0.25');
    expect(container.querySelector('[data-cero="CERO-022"]')!.getAttribute('opacity')).toBe('1');
    expect(container.querySelector('[data-cero="CERO-021"] .fan.on')).toBeNull();
    fireEvent.click(document.querySelector('[data-etipo="CERO"]')!);
    expect(container.querySelector('svg.sheet')!.textContent).toContain('— kWh');
  });
});

describe('Franja sin botón «Todas las líneas»', () => {
  it('no hay botón; el clic en vacío vuelve a todas las líneas', () => {
    const onLinea = vi.fn();
    vista({ linea: 3, onLinea });
    expect(screen.queryByRole('button', { name: /^Todas las líneas/ })).toBeNull();
    fireEvent.click(document.querySelector('svg.esc') ?? document.querySelector('[data-fila]')!.closest('svg')!);
    expect(onLinea).toHaveBeenCalledWith(null);
  });
});

describe('Caja de línea: clic = elegir línea; flecha ▾ = lista', () => {
  it('clic en la caja elige la línea y muestra «Todos» sin abrir la lista', () => {
    const onLinea = vi.fn(), onLote = vi.fn();
    const { container } = vista({ onLinea, onLote });
    fireEvent.click(container.querySelector('[data-lcaja="3"] rect.hb')!);
    expect(onLinea).toHaveBeenCalledWith(3);
    expect(onLote).toHaveBeenCalledWith(null);
    expect(document.querySelector('[data-encaja]')).toBeNull();
  });

  it('clic en la flecha abre la lista; elige la línea solo si no estaba elegida', () => {
    const onLinea = vi.fn();
    const { container, unmount } = vista({ onLinea });
    fireEvent.click(container.querySelector('[data-lflecha="3"]')!);
    expect(onLinea).toHaveBeenCalledWith(3);
    expect(document.querySelector('[data-encaja]')).not.toBeNull();
    unmount();
    const onL2 = vi.fn();
    const r = vista({ onLinea: onL2, linea: 3 });
    fireEvent.click(r.container.querySelector('[data-lflecha="3"]')!);
    expect(onL2).not.toHaveBeenCalled();
    expect(document.querySelector('[data-encaja]')).not.toBeNull();
  });

  it('textos de la caja: L2 y promedio arriba; «Todos» y ▾ abajo', () => {
    const { container } = vista({ datos: { ...BASE, flujo: { ...BASE.flujo, horasPeriodo: 96 } } });
    const g = container.querySelector('[data-lcaja="2"]')!;
    expect(g.textContent).toContain('L2');
    expect(g.querySelector('.enMarca')!.textContent).toBe('25,4 kWh promedio de la línea');
    expect(g.querySelector('.enMarca')!.textContent).not.toContain('por hora');
    expect(g.querySelector('title')!.textContent).toMatch(/^Todos \(01\/12 a 04\/12\)/);
    expect(g.querySelector('.enFl')!.textContent).toBe('▾');
  });

  it('la lista se abre hacia arriba cuando abajo no cabe', () => {
    const rect = vi.spyOn(Element.prototype, 'getBoundingClientRect').mockImplementation(function (this: Element) {
      return (this.hasAttribute('data-lcaja') ? { top: 700, bottom: 762, left: 100, right: 335, width: 235, height: 62, x: 100, y: 700, toJSON: () => ({}) } : { top: 0, bottom: 0, left: 0, right: 0, width: 0, height: 0, x: 0, y: 0, toJSON: () => ({}) }) as DOMRect;
    });
    const alto = Object.getOwnPropertyDescriptor(HTMLElement.prototype, 'scrollHeight');
    Object.defineProperty(HTMLElement.prototype, 'scrollHeight', { configurable: true, get: () => 200 });
    try {
      const { container } = vista();
      fireEvent.click(container.querySelector('[data-lflecha="6"]')!);
      const pan = document.querySelector('[data-encaja]') as HTMLElement;
      expect(pan.style.top).toBe('494px');
      expect(pan.style.visibility).toBe('');
    } finally {
      rect.mockRestore();
      if (alto) Object.defineProperty(HTMLElement.prototype, 'scrollHeight', alto); else delete (HTMLElement.prototype as unknown as Record<string, unknown>).scrollHeight;
    }
  });
});

describe('Opción A y clic vacío', () => {
  it('sin lote elegido la caja nombra el primer lote del mes; clic en vacío vuelve a todas las líneas', async () => {
    const lt = [{ ...BASE.lotes[0], kwhPeriodo: 1200 }];
    vi.mocked(fetchEnergia).mockImplementation(async () => ({ ...BASE, lotes: lt }));
    const Linea = () => { const { seleccion } = useSeleccion(); return <output data-testid="lin">{String(seleccion.linea)}</output>; };
    render(<FranjaProvider><RanuraFranja /><SeleccionProvider><PantallaEnergia /><Linea /></SeleccionProvider></FranjaProvider>);
    await waitFor(() => expect(document.querySelector('[data-lcaja="2"] .enNomL')!.textContent).toMatch(/^L2-2612-01/));
    fireEvent.click(document.querySelector('[data-lcaja="2"] rect')!);
    await waitFor(() => expect(screen.getByTestId('lin').textContent).toBe('2'));
    fireEvent.click(document.querySelector('svg.sheet')!);
    await waitFor(() => expect(screen.getByTestId('lin').textContent).toBe('null'));
  });
});

describe('Clic en vacío con un lote elegido', () => {
  it('deja el modo lote y todas las líneas quedan seleccionadas en el dibujo', async () => {
    const lt = [{ ...BASE.lotes[0], kwhPeriodo: 1200 }];
    vi.mocked(fetchEnergia).mockImplementation(async (_p, lote) => (lote == null ? { ...BASE, lotes: lt } : { ...BASE, modo: 'lote', loteId: lote, soloLinea: 2, lotes: [] }));
    const Linea = () => { const { seleccion } = useSeleccion(); return <output data-testid="lin">{String(seleccion.linea)}</output>; };
    render(<FranjaProvider><RanuraFranja /><SeleccionProvider><PantallaEnergia /><Linea /></SeleccionProvider></FranjaProvider>);
    await waitFor(() => expect(document.body.textContent).toContain('2.435,8 kWh'));
    fireEvent.click(document.querySelector('[data-lflecha="2"]')!);
    fireEvent.click(await screen.findByRole('menuitem', { name: /L2-2612-01/ }));
    await waitFor(() => expect(document.querySelector('[data-fila="1"]')!.getAttribute('opacity')).toBe('0.3'));
    fireEvent.click(document.querySelector('[data-fila]')!.closest('svg')!); // clic en vacío
    await waitFor(() => expect(document.querySelector('[data-fila="1"]')!.getAttribute('opacity')).toBe('1'));
    expect(screen.getByTestId('lin').textContent).toBe('null');
    expect(document.querySelector('[data-lcaja="2"] title')!.textContent).toMatch(/^Todos \(01\/12 a 04\/12\)/);
    expect([1, 2, 3, 4, 5, 6].every((n) => document.querySelector(`[data-fila="${n}"]`)!.getAttribute('opacity') === '1')).toBe(true);
  });
});

describe('«Todos» en la lista uno por uno', () => {
  it('es la primera opción: desmarca todos y vuelve a marcarlos; con uno suelto, los marca todos', () => {
    const { container } = vista();
    fireEvent.click(screen.getByRole('button', { name: /^Equipos/ }));
    fireEvent.click(document.querySelector('[data-eopen="CERO"]')!);
    const todos = () => document.querySelector<HTMLInputElement>('[data-etodos]')!;
    expect(document.querySelector('.enits label')!.textContent).toMatch(/^ Todos/);
    expect(todos().checked).toBe(true);
    const total = document.querySelector('.entot')!.textContent;
    fireEvent.click(todos());
    expect(todos().checked).toBe(false);
    expect(document.querySelectorAll('[data-eeq^="CERO:"]:checked').length).toBe(0);
    expect(container.querySelector('svg.sheet')!.textContent).toContain('— kWh');
    fireEvent.click(document.querySelector('[data-eeq="CERO:CERO-021"]')!);
    fireEvent.click(todos());
    expect(todos().checked).toBe(true);
    expect(document.querySelector('.entot')!.textContent).toBe(total);
  });
});

describe('Cable y correa de tramos', () => {
  const ancho = (c: Element) => Number(c.querySelector('[data-fila="2"] path')!.getAttribute('stroke-width'));
  const conTramos: RespuestaEnergia = { ...BASE, equipos: [
    ...ceros.map((c) => ({ tipo: 'CERO' as const, codigo: c.cero, nombre: c.cero, linea: 2, kwh: c.kwh })),
    ...['L2-T02', 'L2-T01'].map((t) => ({ tipo: 'TRAMO' as const, codigo: t, nombre: t, linea: 2, kwh: null })),
  ] } as RespuestaEnergia;

  it('un solo CERO marcado da un cable más delgado que todos marcados', () => {
    const { container } = vista({ datos: conTramos });
    const todos = ancho(container);
    fireEvent.click(screen.getByRole('button', { name: /^Equipos/ }));
    fireEvent.click(document.querySelector('[data-eopen="CERO"]')!);
    ['CERO-022', 'CERO-023', 'CERO-024', 'CERO-025'].forEach((c) => fireEvent.click(document.querySelector(`[data-eeq="CERO:${c}"]`)!));
    expect(ancho(container)).toBeLessThan(todos);
  });

  const desmarcar = (tipo: string, ids: string[]) => {
    fireEvent.click(screen.getByRole('button', { name: /^Equipos/ }));
    fireEvent.click(document.querySelector(`[data-eopen="${tipo}"]`)!);
    ids.forEach((c) => fireEvent.click(document.querySelector(`[data-eeq="${tipo}:${c}"]`)!));
  };
  const tramos20 = Array.from({ length: 20 }, (_, i) => `L2-T${String(i + 1).padStart(2, '0')}`);
  const completo: RespuestaEnergia = { ...BASE, equipos: [
    ...ceros.map((c) => ({ tipo: 'CERO' as const, codigo: c.cero, nombre: c.cero, linea: 2, kwh: c.kwh })),
    ...tramos20.map((t) => ({ tipo: 'TRAMO' as const, codigo: t, nombre: t, linea: 2, kwh: null })),
  ] } as RespuestaEnergia;

  it('grosor por lo marcado de la propia línea: todo 4,9; solo CEROS 3,9; un CERO 3,3 (aunque los tramos no tengan kWh)', () => {
    const { container } = vista({ datos: completo });
    expect(ancho(container)).toBeCloseTo(4.9, 1);
    desmarcar('TRAMO', []);
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(ancho(container)).toBeCloseTo(3.87, 1);
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(ancho(container)).toBeCloseTo(4.9, 1);
  });

  it('un CERO de 25 equipos pesa 3,3; marcar tramos engruesa con kWh null; sin marcados no hay cable activo', () => {
    const { container } = vista({ datos: completo });
    desmarcar('CERO', ['CERO-022', 'CERO-023', 'CERO-024', 'CERO-025']);
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(ancho(container)).toBeCloseTo(3.25, 1);
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(ancho(container)).toBeGreaterThan(3.3);
    fireEvent.click(document.querySelector('[data-etipo="CERO"]')!);
    expect(container.querySelector('[data-fila="2"] path.powl')).not.toBeNull();
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(container.querySelector('[data-fila="2"] path.powl')).toBeNull();
  });

  it('correa solo bajo líneas con CERO y rectángulos separados', () => {
    const sinCeros: RespuestaEnergia = { ...BASE, flujo: { ...BASE.flujo, ceros: [] }, equipos: [
      ...['L3-T01', 'L3-T02'].map((t) => ({ tipo: 'TRAMO' as const, codigo: t, nombre: t, linea: 3, kwh: null })),
    ] } as RespuestaEnergia;
    expect(vista({ datos: sinCeros }).container.querySelectorAll('.ene-tr')).toHaveLength(0);
    cleanup();
    const { container } = vista({ datos: conTramos });
    const r = container.querySelector('.ene-tr rect[rx="3"]')!;
    expect(r.getAttribute('stroke-width')).toBe('1');
    expect(Number(r.getAttribute('width'))).toBeCloseTo((1492 - 948) / 20 - 5.2, 1);
  });

  it('correa visible con tramos marcados, ordenada, con su tooltip; desaparece al desmarcar el tipo', () => {
    const { container } = vista({ datos: conTramos });
    const tr = container.querySelectorAll('.ene-tr');
    expect(tr).toHaveLength(2);
    expect(tr[0].getAttribute('data-tramo')).toBe('L2-T01');
    expect(tr[0].querySelector('title')!.textContent).toBe('L2-T01 · tramo · sin lecturas (su inversor aún no se captura)');
    fireEvent.click(screen.getByRole('button', { name: /^Equipos/ }));
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(container.querySelectorAll('.ene-tr')).toHaveLength(0);
  });
});

describe('PantallaEnergia (con servicio simulado)', () => {
  it('elegir un lote en la caja de su línea manda lote + desde + hasta; clic en la caja vuelve a modo mes', async () => {
    const lt = [{ ...BASE.lotes[0], kwhPeriodo: 1200 }];
    vi.mocked(fetchEnergia).mockResolvedValue({ ...BASE, flujo: { ...BASE.flujo, horasPeriodo: 96 }, lotes: lt });
    render(<FranjaProvider><RanuraFranja /><SeleccionProvider><PantallaEnergia /></SeleccionProvider></FranjaProvider>);
    await waitFor(() => expect(document.body.textContent).toContain('2.435,8 kWh'));
    expect(vi.mocked(fetchEnergia).mock.calls[0][1]).toBeNull();
    fireEvent.click(document.querySelector('[data-lflecha="2"]')!);
    fireEvent.click(await screen.findByRole('menuitem', { name: /L2-2612-01/ }));
    await waitFor(() => expect(vi.mocked(fetchEnergia).mock.calls.some((c) => c[1] === 7)).toBe(true));
    const c = vi.mocked(fetchEnergia).mock.calls.find((x) => x[1] === 7)!;
    expect(c[0] === null || (typeof c[0]!.desde === 'string' && typeof c[0]!.hasta === 'string')).toBe(true);
    expect(document.querySelector('[data-lcaja="2"] .enNomL')!.textContent).toContain('L2-2612-01');
    expect(document.querySelector('[data-lcaja="2"] .enMarca')!.textContent).toContain('promedio del lote');
    fireEvent.click(document.querySelector('[data-lcaja="2"] rect')!);
    await waitFor(() => expect(document.querySelector('[data-lcaja="2"] title')!.textContent).toMatch(/^Todos \(01\/12 a 04\/12\)/));
  });
});

describe('Franja: menús de Energía', () => {
  const lotes = [
    { loteId: 7, codigo: 'L2-2612-01', linea: 2, producto: 'Travertino', formato: '45×90', desde: '2026-11-18T05:00:00Z', hasta: '2026-12-07T05:00:00Z' },
    { loteId: 8, codigo: 'L2-2612-02', linea: 2, producto: 'Solera', formato: '30×60', desde: '2026-12-07T05:00:00Z', hasta: null },
    { loteId: 9, codigo: 'L3-2612-01', linea: 3, producto: 'Itria', formato: '60×60', desde: '2026-12-02T05:00:00Z', hasta: null },
  ];
  const D = { ...BASE, flujo: { ...BASE.flujo, horasPeriodo: 96 }, lotes };
  const v = (o: Partial<React.ComponentProps<typeof EnergiaVista>> = {}) => render(envol(<EnergiaVista datos={D} modo="mes" loteSel={null} lotes={lotes} {...o} />));

  it('flujo sin cajetines, sin pie ni barra; los tres botones existen', () => {
    const { container } = v();
    expect(document.querySelector('.enCajas')).toBeNull();
    expect(container.querySelector('.enpie, .enbar, select')).toBeNull();
    expect(container.querySelector('svg.sheet')!.textContent).not.toContain('CADA VENTILADOR');
    expect(screen.queryByRole('button', { name: /^Lote/ })).toBeNull();
    expect(document.querySelector('.enLoteW')).toBeNull();
    expect(screen.getByRole('button', { name: /^Equipos/ }).getAttribute('aria-haspopup')).toBe('true');
    expect(screen.getByRole('button', { name: /^Fechas: Diciembre / }).getAttribute('aria-haspopup')).toBe('dialog');
    expect(screen.queryByRole('button', { name: /^Mes/ })).toBeNull();
    fireEvent.click(screen.getByText('Medidores'));
    expect(screen.queryByRole('button', { name: /^Equipos/ })).toBeNull();
    expect(document.querySelector('.enCajas')).not.toBeNull();
  });

  it('abre cada menú, uno a la vez; Escape y clic fuera cierran y el Escape no sube a la ventana', () => {
    v();
    const bE = screen.getByRole('button', { name: /^Equipos/ }), bM = screen.getByRole('button', { name: /^Fechas: / });
    fireEvent.click(bE);
    expect(bE.getAttribute('aria-expanded')).toBe('true');
    expect(document.querySelector('.enDrop .entot')).not.toBeNull();
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(bE.getAttribute('aria-expanded')).toBe('true');
    fireEvent.click(bM);
    expect(bE.getAttribute('aria-expanded')).toBe('false');
    expect(screen.getByRole('dialog', { name: /Diciembre 2026/ })).toBeTruthy();
    expect(bM.getAttribute('aria-expanded')).toBe('true');
    fireEvent.click(document.querySelector('[data-lflecha="2"]')!);
    expect(bM.getAttribute('aria-expanded')).toBe('false');
    expect(document.querySelector('[data-encaja]')).not.toBeNull();
    const alta = vi.fn();
    window.addEventListener('keydown', alta);
    fireEvent.keyDown(document.body, { key: 'Escape' });
    window.removeEventListener('keydown', alta);
    expect(document.querySelector('[data-encaja]')).toBeNull();
    expect(alta).not.toHaveBeenCalled();
    fireEvent.click(bM);
    fireEvent.click(document.body);
    expect(bM.getAttribute('aria-expanded')).toBe('false');
  });

  it('el botón de fechas muestra el mes o dd/mm a dd/mm y abre el calendario en el mes de inicio', () => {
    const { unmount } = v({ periodo: { desde: '2026-08-01T05:00:00Z', hasta: '2026-09-01T05:00:00Z' } });
    fireEvent.click(screen.getByRole('button', { name: /^Fechas: Agosto / }));
    expect(screen.getByRole('dialog', { name: /Agosto 2026/ })).toBeTruthy();
    unmount();
    v({ periodo: { desde: '2026-08-16T05:00:00Z', hasta: '2026-08-21T05:00:00Z' } });
    expect(screen.getByRole('button', { name: /^Fechas: Agosto 16 al 20/ }).textContent).toBe('Agosto 16 al 20');
  });

  it('elegir el mes completo (clic en el nombre del mes) o un rango de días llama onRango con esas fechas', async () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date('2026-12-14T15:00:00Z'));
    vi.mocked(fetchEnergia).mockResolvedValue(BASE);
    const onRango = vi.fn();
    render(<FranjaProvider><RanuraFranja /><SeleccionProvider><PantallaEnergia onRango={onRango} /></SeleccionProvider></FranjaProvider>);
    await waitFor(() => expect(document.body.textContent).toContain('2.435,8 kWh'));
    fireEvent.click(screen.getByRole('button', { name: /^Fechas: / }));
    for (let i = 0; i < 4; i++) fireEvent.click(screen.getByRole('button', { name: 'Mes anterior' }));
    // El clic en el nombre del mes (y «Mes completo» al pie) eligen el mes entero
    fireEvent.click(screen.getByRole('button', { name: /^Agosto 2026$/ }));
    expect(onRango).toHaveBeenLastCalledWith('2026-08-01', '2026-08-31');
    fireEvent.click(screen.getByRole('button', { name: /^Fechas: / }));
    fireEvent.click(screen.getByRole('button', { name: /^Diciembre 2026$/ }));
    // 19/12: el botón de fechas llega al fin del mes de hoy + 2, así que el mes en curso completo va al día 31
    expect(onRango).toHaveBeenLastCalledWith('2026-12-01', '2026-12-31');
    fireEvent.click(screen.getByRole('button', { name: /^Fechas: / }));
    fireEvent.click(screen.getByRole('button', { name: /^3 de diciembre/ }));
    fireEvent.click(screen.getByRole('button', { name: /^9 de diciembre/ }));
    expect(onRango).toHaveBeenLastCalledWith('2026-12-03', '2026-12-09');
    vi.useRealTimers();
  });

  it('con un rango parcial los textos nombran las fechas; con el mes entero, el mes', () => {
    v({ periodo: { desde: '2026-12-01T05:00:00Z', hasta: '2026-12-10T05:00:00Z' } });
    expect(document.querySelector('[data-lcaja="2"] title')!.textContent).toMatch(/^Todos \(01\/12 a 04\/12\)/);
    cleanup();
    vista({ datos: { ...BASE, hasta: '2027-01-01T05:00:00Z', flujo: { ...BASE.flujo, horasPeriodo: 96 } } });
    expect(document.querySelector('[data-lcaja="2"] title')!.textContent).toMatch(/^Todos \(mes completo\)/);
  });

  const lk = lotes.map((l, i) => ({ ...l, kwhPeriodo: [900.5, 410.25, 77][i] }));
  const Dk = { ...D, lotes: lk, sinLote: [{ linea: 2, kwh: 33.3 }] };

  it('clic en la caja L2: lista sin «Todos»: lotes con kWh y «Sin lote» no elegible; con ✓ en el activo', () => {
    const { container } = v({ datos: Dk, lotes: lk });
    fireEvent.click(container.querySelector('[data-lflecha="2"]')!);
    const it = screen.getAllByRole('menuitem');
    expect(it.map((x) => x.textContent)).toEqual(['L2-2612-01 · Travertino 45×90900,5 kWh', 'L2-2612-02 · Solera 30×60410,3 kWh', 'Sin lote · cambio de producto33,3 kWh']);
    const sin = it[2];
    expect(sin.tagName).not.toBe('BUTTON');
    expect(sin.getAttribute('aria-disabled')).toBe('true');
    expect(sin.className).toContain('enSin');
    expect(document.querySelectorAll('[data-encaja] .enCab')).toHaveLength(0);
  });

  it('sin kwhPeriodo ni sinLote salen «—»; cada caja abre su propia lista', () => {
    const { container } = v();
    fireEvent.click(container.querySelector('[data-lflecha="3"]')!);
    expect(screen.getAllByRole('menuitem').map((x) => x.textContent)).toEqual(['L3-2612-01 · Itria 60×60—', 'Sin lote · cambio de producto—']);
    fireEvent.click(container.querySelector('[data-lflecha="2"]')!);
    expect(screen.getAllByRole('menuitem')).toHaveLength(3);
  });

  it('con lote elegido: ✓ en él, marca «promedio del lote»; nombre largo recortado con title completo', () => {
    const largo = [{ ...lotes[0], producto: 'Travertino Romano Extra Largo Pulido Brillante Premium' }];
    const { container } = render(envol(<EnergiaVista datos={{ ...D, modo: 'lote', loteId: 7, lotes: largo }} modo="lote" loteSel={7} lotes={largo} />));
    const nom = container.querySelector('[data-lcaja="2"] .enNomL')!;
    expect(nom.textContent).toContain('…');
    expect(nom.textContent!.length).toBeLessThan('L2-2612-01 · Travertino Romano Extra Largo Pulido Brillante Premium 45×90'.length);
    expect(container.querySelector('[data-lcaja="2"] > title')!.textContent).toBe('L2-2612-01 · Travertino Romano Extra Largo Pulido Brillante Premium 45×90');
    expect(container.querySelector('[data-lcaja="2"] .enMarca')!.textContent).toContain('promedio del lote');
    fireEvent.click(container.querySelector('[data-lflecha="2"]')!);
    expect(screen.getAllByRole('menuitem')[0].textContent).toContain('✓ L2-2612-01');
  });

  it('en modo mes la caja dice «Todos» y la marca «promedio de la línea»', () => {
    const { container } = v();
    expect(container.querySelector('[data-lcaja="2"] title')!.textContent).toMatch(/^Todos \(01\/12 a 04\/12\)/);
    expect(container.querySelector('[data-lcaja="2"] .enMarca')!.textContent).toContain('promedio de la línea');
  });

  it('cambiar de línea en el árbol vuelve a modo mes', async () => {
    vi.mocked(fetchEnergia).mockResolvedValue(D);
    const Irse = () => { const { irA } = useSeleccion(); return <button type="button" onClick={() => irA({ linea: 3 })}>irL3</button>; };
    render(<FranjaProvider><RanuraFranja /><SeleccionProvider inicial={{ linea: 2, banco: null, cero: null, tramo: null }}><PantallaEnergia /><Irse /></SeleccionProvider></FranjaProvider>);
    await waitFor(() => expect(document.body.textContent).toContain('2.435,8 kWh'));
    fireEvent.click(document.querySelector('[data-lflecha="2"]')!);
    fireEvent.click(await screen.findByRole('menuitem', { name: /L2-2612-01/ }));
    await waitFor(() => expect(document.querySelector('[data-lcaja="2"] .enNomL')!.textContent).toContain('L2-2612-01'));
    fireEvent.click(screen.getByText('irL3'));
    await waitFor(() => expect(document.querySelector('[data-lcaja="2"] title')!.textContent).toMatch(/^Todos \(01\/12 a 04\/12\)/));
  });
});

describe('Consumo total = CEROS + tramos + otros, promedios por hora y fecha final', () => {
  const eq = [
    ...ceros.map((c) => ({ tipo: 'CERO' as const, codigo: c.cero, nombre: c.cero, linea: 2, kwh: c.kwh, horas: 10, porLinea: [] })),
    ...['L2-T01', 'L2-T02'].map((t) => ({ tipo: 'TRAMO' as const, codigo: t, nombre: t, linea: 2, kwh: 100, horas: 20, porLinea: [{ linea: 2, kwh: 100, horas: 20 }] })),
    { tipo: 'OTRO' as const, codigo: 'OT-1', nombre: 'Otro', linea: 3, kwh: 50, horas: 5, porLinea: [] },
  ];
  const D: RespuestaEnergia = { ...BASE, desde: '2026-08-01T05:00:00Z', hasta: '2026-09-01T05:00:00Z', flujo: { ...BASE.flujo, horasPeriodo: 744 }, equipos: eq };
  const svg = (c: Element) => c.querySelector('svg[aria-label="Flujo de energía"]')!;
  // CEROS 4 × 487,16 = 1.948,64 ; tramos 200 ; otros 50 (L3)

  it('todo marcado suma CEROS + tramos + otros; porcentajes sobre el total de todas las líneas; fecha final 31/08', () => {
    const { container } = vista({ datos: D });
    const t = svg(container).textContent!;
    expect(t).toContain('Consumo total2.198,6 kWh');
    expect(t).toContain('Todas · total en 31 días');
    expect(t).toContain('desde 01/08 hasta 31/08');
    expect(container.querySelector('[data-fila="2"]')!.textContent).toContain('2,9 kWh promedio de la línea');
    expect(container.querySelector('[data-fila="2"]')!.textContent).toContain('97,7 %');
    expect(container.querySelector('[data-fila="3"]')!.textContent).toContain('2,3 %');
    expect(container.querySelector('[data-fila="1"]')!.textContent).toContain('—');
  });

  it('desmarcar tramos cambia total, línea y menú', () => {
    const { container } = vista({ datos: D });
    fireEvent.click(screen.getByRole('button', { name: /^Equipos/ }));
    expect(document.querySelector('.entot')!.textContent).toContain('2.198,6');
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(svg(container).textContent).toContain('Consumo total1.998,6 kWh');
    expect(container.querySelector('[data-fila="2"]')!.textContent).toContain('2,6 kWh promedio de lo marcado');
    expect(document.querySelector('.entot')!.textContent).toContain('1.998,6');
  });

  it('con una línea: tipos con conteo, kWh y promedio por hora; sin equipos en la línea no se dibuja el tipo', () => {
    const { container } = vista({ datos: D, linea: 2 });
    const t = svg(container).textContent!;
    expect(t).toContain('Consumo total2.148,6 kWh');
    expect(t).toContain('Línea 2 · total en 31 días');
    expect(t).toContain('4 CEROS1.948,6 kWh');
    expect(t).toContain('2 tramos200,0 kWh');
    expect(t).not.toContain('otro');
    expect(t).toContain('cada uno: 48,7 kWh por hora');
  });

  it('con todas: seis renglones de línea; promedio por hora de la línea y de los tramos', () => {
    const { container } = vista({ datos: D });
    const t = svg(container).textContent!;
    expect(t).toContain('Línea 1sin consumo');
    expect(t).toContain('Línea 3');
    expect(container.querySelector('[data-fila="2"]')!.textContent).toContain('promedio de la línea');
    expect(container.querySelector('.ene-tr title')!.textContent).toContain('5,0 kWh por hora encendido');
  });

  it('respuesta sin campos nuevos ni equipos no falla', () => {
    const { container } = vista();
    const t = svg(container).textContent!;
    expect(t).toContain('Consumo total2.435,8 kWh');
    expect(t).not.toContain('total en');
    expect(t).not.toContain('Red del operador');
    expect(container.querySelector('[data-fila="2"]')!.textContent).toContain('—');
  });
});

describe('Precios editables (lápiz y disquete)', () => {
  const b64 = (o: unknown) => btoa(JSON.stringify(o));
  const sesion = (rol: string[]) => sessionStorage.setItem('vx_token', `${b64({ alg: 'none' })}.${b64({ userId: '1', username: 'u', rol, exp: Math.floor(Date.now() / 1000) + 3600 })}.x`);
  const D: RespuestaEnergia = {
    ...BASE,
    precios: {
      tarifas: [{ desde: '2026-11-01', hasta: null, copKwh: 812, esEstimado: false, fuente: 'factura', costoId: 5, franja: 'UNICA' }],
      productos: [{ producto: 'Serpino', formato: '60×60', calidad: 'Primera', calidadCodigo: 'PRIMERA', desde: '2026-11-01', hasta: null, copM2: 40000, esEstimado: false, precioId: 9, productoId: 3, formatoId: 4 }],
    },
  };
  const abrir = () => { vista({ datos: D }); fireEvent.click(screen.getByText('Precios')); };
  afterEach(() => sessionStorage.clear());

  it('solo el administrador ve la columna Acción', () => {
    sesion(['OPERADOR']);
    abrir();
    expect(screen.queryByText('Acción')).toBeNull();
    cleanup(); sesion(['ADMINISTRADOR']);
    abrir();
    expect(screen.getAllByText('Acción')).toHaveLength(2);
  });

  it('el lápiz habilita la fila, el disquete va apagado sin cambios y con cambio pide motivo y envía el cuerpo', async () => {
    sesion(['ADMINISTRADOR']);
    vi.mocked(guardarPrecioProducto).mockResolvedValue({});
    const onRec = vi.fn();
    render(envol(<EnergiaVista datos={D} modo="mes" loteSel={null} lotes={BASE.lotes} onRecarga={onRec} />));
    fireEvent.click(screen.getByText('Precios'));
    const lapices = screen.getAllByLabelText('Modificar fila');
    fireEvent.click(lapices[1]);
    const guardar = screen.getAllByLabelText('Guardar fila')[1] as HTMLButtonElement;
    expect(guardar.disabled).toBe(true);
    fireEvent.change(screen.getByLabelText('$/m² sin IVA'), { target: { value: '42000' } });
    expect(screen.getByText('$ 49.980')).toBeTruthy();
    expect(guardar.disabled).toBe(false);
    fireEvent.click(guardar);
    fireEvent.change(document.querySelector('input[type="password"]')!, { target: { value: 'Clave123' } });
    fireEvent.change([...document.querySelectorAll('textarea, input[type="text"]')].at(-1)!, { target: { value: 'Ajuste de lista diciembre' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    await waitFor(() => expect(guardarPrecioProducto).toHaveBeenCalledWith({ productoId: 3, formatoId: 4, calidad: 'PRIMERA', copM2: 42000, desde: '2026-11-01', hasta: null, motivo: 'Ajuste de lista diciembre', password_actual: 'Clave123' }));
    await waitFor(() => expect(onRec).toHaveBeenCalled());
  });

  it('el valor del kWh se guarda en PUT tarifas', async () => {
    sesion(['ADMINISTRADOR']);
    vi.mocked(guardarTarifa).mockResolvedValue({});
    abrir();
    fireEvent.click(screen.getAllByLabelText('Modificar fila')[0]);
    fireEvent.change(screen.getByLabelText('$/kWh'), { target: { value: '830' } });
    fireEvent.click(screen.getAllByLabelText('Guardar fila')[0]);
    fireEvent.change(document.querySelector('input[type="password"]')!, { target: { value: 'Clave123' } });
    fireEvent.change([...document.querySelectorAll('textarea, input[type="text"]')].at(-1)!, { target: { value: 'Nueva tarifa del operador' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    await waitFor(() => expect(guardarTarifa).toHaveBeenCalledWith({ copKwh: 830, desde: '2026-11-01', hasta: null, franja: 'UNICA', motivo: 'Nueva tarifa del operador', password_actual: 'Clave123' }));
  });
});
