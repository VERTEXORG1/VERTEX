import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { RespuestaEnergiaC3 } from '../../../contracts/energia';
import { EnergiaC3, EnergiaVista } from '../EnergiaC3';
import { FranjaProvider, RanuraFranja } from '../franja';
import { SeleccionProvider, useSeleccion } from '../seleccion';

vi.mock('./energia.service', () => ({ fetchEnergia: vi.fn() }));
import { fetchEnergia } from './energia.service';

afterEach(() => { cleanup(); vi.clearAllMocks(); });

const ceros = ['CERO-021', 'CERO-022', 'CERO-023', 'CERO-024', 'CERO-025'].map((cero, i) => ({ cero, linea: 2, caja: `C${i + 1}`, kwh: i === 4 ? null : 487.16, horas: 10, enMarcha: i < 2 }));
const BASE: RespuestaEnergiaC3 = {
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
    expect(document.querySelectorAll('.enSubs .subc')).toHaveLength(4);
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
    expect(container.textContent).toContain('no ve pesos');
    fireEvent.click(screen.getByText('Costo de oportunidad'));
    expect(container.textContent).toContain('no ve pesos');
  });

  it('con VER_COSTOS los botones que escriben están deshabilitados y la oportunidad vacía sale «—»', () => {
    const { container } = vista();
    fireEvent.click(screen.getByText('Precios'));
    expect((screen.getByText('Guardar vigencia') as HTMLButtonElement).disabled).toBe(true);
    expect((screen.getByText('Guardar vigencias') as HTMLButtonElement).title).toBe('Pendiente: sin ruta en el backend');
    expect(container.textContent).toContain('Sin precios por producto registrados en la base');
    fireEvent.click(screen.getByText('Costo de oportunidad'));
    expect((screen.getByText('Exportar PDF') as HTMLButtonElement).disabled).toBe(true);
    expect(container.querySelector('.tlin')!.textContent).toContain('—');
  });

  it('medidores: sin contadores → mensaje; con contadores, tabla y cobertura', () => {
    const { container, rerender } = vista();
    fireEvent.click(screen.getByText('Medidores'));
    expect(container.textContent).toContain('Sin contadores registrados en la base');
    expect((screen.getByText('+ Lectura del mes') as HTMLButtonElement).disabled).toBe(true);
    const d = { ...BASE, medidores: [
      { codigo: 'MED-L2', nombre: 'Contador <línea> 2', ambito: 'LINEA', linea: 2, lecturas: [{ mes: '2026-11', kwh: 10000 }] },
      { codigo: 'MED-PLANTA', nombre: 'General', ambito: 'PLANTA', linea: null, lecturas: [{ mes: '2026-11', kwh: 20000 }] },
    ] };
    rerender(envol(<EnergiaVista datos={d} modo="mes" loteSel={null} lotes={[]} />));
    expect(container.textContent).toContain('MED-L2');
    expect(container.textContent).toContain('Contador <línea> 2');
    expect(container.querySelectorAll('tbody tr')).toHaveLength(2);
    expect(cajas()).toContain('1 de línea + 1 de planta');
    expect(container.textContent).toContain('Alta y edición de contadores en Administración › Tablas › Energía.');
    expect((screen.getByText('Contadores → Tablas') as HTMLButtonElement).disabled).toBe(true);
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
    vista({ modo: 'lote', loteSel: 7 });
    expect(screen.getByRole('button', { name: /^Lote/ }).textContent).toBe('L2-2612-01 · Travertino <b> 45×90 ▾');
    expect(document.querySelector('.enSel b')).toBeNull();
  });
});

describe('Menú «Agregar equipos»', () => {
  it('lista CEROS, tramos y otros sin datos (conteo 0 y «—»), soportes deshabilitado; desmarcar baja el total y atenúa el ventilador', () => {
    const { container } = vista();
    fireEvent.click(screen.getByText(/Agregar equipos/));
    const panel = document.querySelector('.enpanel')!;
    expect(panel.textContent).toContain('CEROS 51.948,6 kWh');
    expect(panel.textContent).toContain('Tramos de correa 0—');
    expect(panel.textContent).toContain('Soportes 0sin dato');
    expect(panel.querySelector('[title="Aún no hay soportes en el modelo de datos"]')).not.toBeNull();
    expect(panel.querySelector('.entot')!.textContent).toContain('1.948,6 kWh');
    fireEvent.click(document.querySelector('[data-eopen="CERO"]')!);
    fireEvent.click(document.querySelector('[data-eeq="CERO:CERO-021"]')!);
    expect(document.querySelector('.entot')!.textContent).toContain('1.461,5 kWh');
    expect(container.querySelector('svg')!.textContent).toContain('1.461,5');
    expect(container.querySelector('[data-cero="CERO-021"]')!.getAttribute('opacity')).toBe('0.25');
    expect(container.querySelector('[data-cero="CERO-022"]')!.getAttribute('opacity')).toBe('1');
    expect(container.querySelector('[data-cero="CERO-021"] .fan.on')).toBeNull();
    fireEvent.click(document.querySelector('[data-etipo="CERO"]')!);
    expect(container.querySelector('svg')!.textContent).toContain('— kWh');
  });
});

describe('Cable y correa de tramos', () => {
  const ancho = (c: Element) => Number(c.querySelector('[data-fila="2"] path')!.getAttribute('stroke-width'));
  const conTramos: RespuestaEnergiaC3 = { ...BASE, equipos: [
    ...ceros.map((c) => ({ tipo: 'CERO' as const, codigo: c.cero, nombre: c.cero, linea: 2, kwh: c.kwh })),
    ...['L2-T02', 'L2-T01'].map((t) => ({ tipo: 'TRAMO' as const, codigo: t, nombre: t, linea: 2, kwh: null })),
  ] } as RespuestaEnergiaC3;

  it('un solo CERO marcado da un cable más delgado que todos marcados', () => {
    const { container } = vista({ datos: conTramos });
    const todos = ancho(container);
    fireEvent.click(screen.getByText(/Agregar equipos/));
    fireEvent.click(document.querySelector('[data-eopen="CERO"]')!);
    ['CERO-022', 'CERO-023', 'CERO-024', 'CERO-025'].forEach((c) => fireEvent.click(document.querySelector(`[data-eeq="CERO:${c}"]`)!));
    expect(ancho(container)).toBeLessThan(todos);
  });

  const desmarcar = (tipo: string, ids: string[]) => {
    fireEvent.click(screen.getByText(/Agregar equipos/));
    fireEvent.click(document.querySelector(`[data-eopen="${tipo}"]`)!);
    ids.forEach((c) => fireEvent.click(document.querySelector(`[data-eeq="${tipo}:${c}"]`)!));
  };
  const tramos20 = Array.from({ length: 20 }, (_, i) => `L2-T${String(i + 1).padStart(2, '0')}`);
  const completo: RespuestaEnergiaC3 = { ...BASE, equipos: [
    ...ceros.map((c) => ({ tipo: 'CERO' as const, codigo: c.cero, nombre: c.cero, linea: 2, kwh: c.kwh })),
    ...tramos20.map((t) => ({ tipo: 'TRAMO' as const, codigo: t, nombre: t, linea: 2, kwh: null })),
  ] } as RespuestaEnergiaC3;

  it('grosor por peso: todo marcado 10,3; solo CEROS 6,2; un CERO 3,7 (aunque los tramos no tengan kWh)', () => {
    const { container } = vista({ datos: completo });
    expect(ancho(container)).toBeCloseTo(10.3, 1);
    desmarcar('TRAMO', []);
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(ancho(container)).toBeCloseTo(6.2, 1);
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(ancho(container)).toBeCloseTo(10.3, 1);
  });

  it('un CERO de 25 equipos pesa 3,7; marcar tramos engruesa con kWh null; sin marcados no hay cable activo', () => {
    const { container } = vista({ datos: completo });
    desmarcar('CERO', ['CERO-022', 'CERO-023', 'CERO-024', 'CERO-025']);
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(ancho(container)).toBeCloseTo(3.7, 1);
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(ancho(container)).toBeGreaterThan(3.7);
    fireEvent.click(document.querySelector('[data-etipo="CERO"]')!);
    expect(container.querySelector('[data-fila="2"] path.powl')).not.toBeNull();
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(container.querySelector('[data-fila="2"] path.powl')).toBeNull();
  });

  it('correa solo bajo líneas con CERO y rectángulos separados', () => {
    const sinCeros: RespuestaEnergiaC3 = { ...BASE, flujo: { ...BASE.flujo, ceros: [] }, equipos: [
      ...['L3-T01', 'L3-T02'].map((t) => ({ tipo: 'TRAMO' as const, codigo: t, nombre: t, linea: 3, kwh: null })),
    ] } as RespuestaEnergiaC3;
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
    fireEvent.click(screen.getByText(/Agregar equipos/));
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(container.querySelectorAll('.ene-tr')).toHaveLength(0);
  });
});

describe('EnergiaC3 (con servicio simulado)', () => {
  it('«Por lote» manda lote=<id> al elegir un lote de la lista', async () => {
    vi.mocked(fetchEnergia).mockResolvedValue(BASE);
    render(<FranjaProvider><RanuraFranja /><SeleccionProvider><EnergiaC3 /></SeleccionProvider></FranjaProvider>);
    await waitFor(() => expect(document.body.textContent).toContain('2.435,8 kWh'));
    expect(vi.mocked(fetchEnergia).mock.calls[0][1]).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: /^Lote \/ producto/ }));
    fireEvent.click(await screen.findByRole('menuitem', { name: /L2-2612-01/ }));
    await waitFor(() => expect(vi.mocked(fetchEnergia).mock.calls.some((c) => c[1] === 7)).toBe(true));
    expect(screen.getByRole('button', { name: /^Lote \/ producto: L2-2612-01/ })).toBeTruthy();
  });
});

describe('Franja: menús de Energía', () => {
  const lotes = [
    { loteId: 7, codigo: 'L2-2612-01', linea: 2, producto: 'Travertino', formato: '45×90', desde: '2026-11-18T05:00:00Z', hasta: '2026-12-07T05:00:00Z' },
    { loteId: 8, codigo: 'L2-2612-02', linea: 2, producto: 'Solera', formato: '30×60', desde: '2026-12-07T05:00:00Z', hasta: null },
    { loteId: 9, codigo: 'L3-2612-01', linea: 3, producto: 'Itria', formato: '60×60', desde: '2026-12-02T05:00:00Z', hasta: null },
  ];
  const D = { ...BASE, lotes };
  const v = (o: Partial<React.ComponentProps<typeof EnergiaVista>> = {}) => render(envol(<EnergiaVista datos={D} modo="mes" loteSel={null} lotes={lotes} {...o} />));

  it('flujo sin cajetines, sin pie ni barra; los tres botones existen', () => {
    const { container } = v();
    expect(document.querySelector('.enCajas')).toBeNull();
    expect(container.querySelector('.enpie, .enbar, select')).toBeNull();
    expect(container.querySelector('svg')!.textContent).not.toContain('CADA VENTILADOR');
    [/Agregar equipos/, /Mes: Diciembre 2026/, /^Lote \/ producto/].forEach((n) => expect(screen.getByRole('button', { name: n }).getAttribute('aria-haspopup')).toBe('true'));
    fireEvent.click(screen.getByText('Medidores'));
    expect(screen.queryByText(/Agregar equipos/)).toBeNull();
    expect(document.querySelector('.enCajas')).not.toBeNull();
  });

  it('abre cada menú, uno a la vez; Escape y clic fuera cierran y el Escape no sube a la ventana', () => {
    v();
    const bE = screen.getByRole('button', { name: /Agregar equipos/ }), bM = screen.getByRole('button', { name: /^Mes/ }), bL = screen.getByRole('button', { name: /^Lote/ });
    fireEvent.click(bE);
    expect(bE.getAttribute('aria-expanded')).toBe('true');
    expect(document.querySelector('.enDrop .entot')).not.toBeNull();
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(bE.getAttribute('aria-expanded')).toBe('true');
    fireEvent.click(bM);
    expect(bE.getAttribute('aria-expanded')).toBe('false');
    expect(screen.getAllByRole('menuitem').map((x) => x.textContent)).toContain('Julio 2026');
    fireEvent.click(bL);
    expect(bM.getAttribute('aria-expanded')).toBe('false');
    const alta = vi.fn();
    window.addEventListener('keydown', alta);
    fireEvent.keyDown(document.body, { key: 'Escape' });
    window.removeEventListener('keydown', alta);
    expect(bL.getAttribute('aria-expanded')).toBe('false');
    expect(alta).not.toHaveBeenCalled();
    fireEvent.click(bM);
    fireEvent.click(document.body);
    expect(bM.getAttribute('aria-expanded')).toBe('false');
  });

  it('meses desde julio 2026 hasta el actual con «en curso» y ✓; período partido muestra dd/mm a dd/mm sin ✓', () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date('2026-12-14T15:00:00Z'));
    const { unmount } = v({ periodo: { desde: '2026-08-01T05:00:00Z', hasta: '2026-09-01T05:00:00Z' } });
    fireEvent.click(screen.getByRole('button', { name: /Mes: Agosto 2026/ }));
    const items = screen.getAllByRole('menuitem').map((x) => x.textContent);
    expect(items).toEqual(['Julio 2026', '✓ Agosto 2026', 'Septiembre 2026', 'Octubre 2026', 'Noviembre 2026', 'Diciembre 2026en curso']);
    unmount();
    v({ periodo: { desde: '2026-08-16T05:00:00Z', hasta: '2026-08-21T05:00:00Z' } });
    fireEvent.click(screen.getByRole('button', { name: /Mes: 16\/08 a 20\/08/ }));
    expect(screen.getAllByRole('menuitem').some((x) => x.textContent!.includes('✓'))).toBe(false);
    vi.useRealTimers();
  });

  it('elegir mes llama onRango con las fechas (mes cerrado y mes actual)', async () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date('2026-12-14T15:00:00Z'));
    vi.mocked(fetchEnergia).mockResolvedValue(BASE);
    const onRango = vi.fn();
    render(<FranjaProvider><RanuraFranja /><SeleccionProvider><EnergiaC3 onRango={onRango} /></SeleccionProvider></FranjaProvider>);
    await waitFor(() => expect(document.body.textContent).toContain('2.435,8 kWh'));
    fireEvent.click(screen.getByRole('button', { name: /^Mes/ }));
    fireEvent.click(screen.getByRole('menuitem', { name: /Agosto 2026/ }));
    expect(onRango).toHaveBeenLastCalledWith('2026-08-01', '2026-08-31');
    fireEvent.click(screen.getByRole('button', { name: /^Mes/ }));
    fireEvent.click(screen.getByRole('menuitem', { name: /Diciembre 2026/ }));
    expect(onRango).toHaveBeenLastCalledWith('2026-12-01', '2026-12-14');
    vi.useRealTimers();
  });

  it('lotes: de la línea del árbol con encabezado y fechas; sin línea, agrupados; sin lotes, aviso', () => {
    const { unmount } = v({ linea: 2 });
    fireEvent.click(screen.getByRole('button', { name: /^Lote/ }));
    expect(document.querySelector('.enCab')!.textContent).toBe('Línea 2 · lotes de diciembre 2026');
    const it = screen.getAllByRole('menuitem').map((x) => x.textContent);
    expect(it).toEqual(['L2-2612-01 · Travertino 45×9018/11 a 07/12', 'L2-2612-02 · Solera 30×6007/12 · en curso']);
    unmount();
    v();
    fireEvent.click(screen.getByRole('button', { name: /^Lote/ }));
    expect(Array.from(document.querySelectorAll('.enCab')).map((x) => x.textContent)).toEqual(['Línea 2', 'Línea 3']);
    cleanup();
    v({ lotes: [] });
    fireEvent.click(screen.getByRole('button', { name: /^Lote/ }));
    expect(screen.getByText('Sin lotes en este período')).toBeTruthy();
  });

  it('el botón de lote muestra el nombre completo y queda activo; el de mes deja de estarlo', () => {
    v({ modo: 'lote', loteSel: 9 });
    const b = screen.getByRole('button', { name: /^Lote/ });
    expect(b.textContent).toBe('L3-2612-01 · Itria 60×60 ▾');
    expect(b.className).toContain('on');
    expect(screen.getByRole('button', { name: /^Mes/ }).className).not.toContain('on');
  });

  it('cambiar de línea en el árbol vuelve a modo mes', async () => {
    vi.mocked(fetchEnergia).mockResolvedValue(D);
    const Irse = () => { const { irA } = useSeleccion(); return <button type="button" onClick={() => irA({ linea: 3 })}>irL3</button>; };
    render(<FranjaProvider><RanuraFranja /><SeleccionProvider inicial={{ linea: 2, banco: null, cero: null, tramo: null }}><EnergiaC3 /><Irse /></SeleccionProvider></FranjaProvider>);
    await waitFor(() => expect(document.body.textContent).toContain('2.435,8 kWh'));
    fireEvent.click(screen.getByRole('button', { name: /^Lote/ }));
    fireEvent.click(await screen.findByRole('menuitem', { name: /L2-2612-01/ }));
    await waitFor(() => expect(screen.getByRole('button', { name: /^Lote/ }).textContent).toContain('L2-2612-01'));
    fireEvent.click(screen.getByText('irL3'));
    await waitFor(() => expect(screen.getByRole('button', { name: /^Lote/ }).textContent).toBe('Lote / producto ▾'));
  });
});

describe('Consumo total = CEROS + tramos + otros, promedios por hora y fecha final', () => {
  const eq = [
    ...ceros.map((c) => ({ tipo: 'CERO' as const, codigo: c.cero, nombre: c.cero, linea: 2, kwh: c.kwh, horas: 10, porLinea: [] })),
    ...['L2-T01', 'L2-T02'].map((t) => ({ tipo: 'TRAMO' as const, codigo: t, nombre: t, linea: 2, kwh: 100, horas: 20, porLinea: [{ linea: 2, kwh: 100, horas: 20 }] })),
    { tipo: 'OTRO' as const, codigo: 'OT-1', nombre: 'Otro', linea: 3, kwh: 50, horas: 5, porLinea: [] },
  ];
  const D: RespuestaEnergiaC3 = { ...BASE, desde: '2026-08-01T05:00:00Z', hasta: '2026-09-01T05:00:00Z', flujo: { ...BASE.flujo, horasPeriodo: 744 }, equipos: eq };
  const svg = (c: Element) => c.querySelector('svg[aria-label="Flujo de energía"]')!;
  // CEROS 4 × 487,16 = 1.948,64 ; tramos 200 ; otros 50 (L3)

  it('todo marcado suma CEROS + tramos + otros; porcentajes sobre el total de todas las líneas; fecha final 31/08', () => {
    const { container } = vista({ datos: D });
    const t = svg(container).textContent!;
    expect(t).toContain('Consumo total2.198,6 kWh');
    expect(t).toContain('Todas · total en 31 días');
    expect(t).toContain('desde 01/08 hasta 31/08');
    expect(container.querySelector('[data-fila="2"]')!.textContent).toContain('2,9 kWh por hora');
    expect(container.querySelector('[data-fila="2"]')!.textContent).toContain('97,7 %');
    expect(container.querySelector('[data-fila="3"]')!.textContent).toContain('2,3 %');
    expect(container.querySelector('[data-fila="1"]')!.textContent).toContain('—');
  });

  it('desmarcar tramos cambia total, línea y menú', () => {
    const { container } = vista({ datos: D });
    fireEvent.click(screen.getByText(/Agregar equipos/));
    expect(document.querySelector('.entot')!.textContent).toContain('2.198,6');
    fireEvent.click(document.querySelector('[data-etipo="TRAMO"]')!);
    expect(svg(container).textContent).toContain('Consumo total1.998,6 kWh');
    expect(container.querySelector('[data-fila="2"]')!.textContent).toContain('2,6 kWh por hora');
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
    expect(container.querySelector('[data-fila="2"]')!.textContent).toContain('promedio de toda la línea');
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
