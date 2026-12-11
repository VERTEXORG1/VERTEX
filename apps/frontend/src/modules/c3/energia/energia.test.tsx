import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { RespuestaEnergiaC3 } from '../../../contracts/energia';
import { EnergiaC3, EnergiaVista } from '../EnergiaC3';
import { FranjaProvider, RanuraFranja } from '../franja';
import { SeleccionProvider } from '../seleccion';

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
    expect(cajas()).toContain('$ 812');
    expect(container.querySelector('.strip')).toBeNull();
    expect(document.querySelectorAll('.enSubs .subc')).toHaveLength(4);
  });

  it('nulos salen como «—»', () => {
    const { container } = vista();
    expect(container.querySelectorAll('.ene-ven title')[4].textContent).toContain('CERO-025 · — kWh');
    expect(container.querySelector('[data-fila="1"]')!.textContent).toContain('—');
  });

  it('sin VER_COSTOS: candado en Precios y Costo de oportunidad, y 🔒 en el valor del kWh', () => {
    const d = { ...BASE, verCostos: false, tarifaVigente: null };
    const { container } = vista({ datos: d });
    expect(cajas()).toContain('🔒');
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
    const aros = container.querySelectorAll('circle[r="15"]');
    expect(aros).toHaveLength(1);
    expect(aros[0].closest('.ene-ven')!.getAttribute('data-cero')).toBe('CERO-022');
    fireEvent.click(container.querySelector('[data-cero="CERO-023"]')!);
    expect(onCero).toHaveBeenCalledWith('CERO-023', 2);
  });

  it('escapa textos de la base', () => {
    const { container } = vista({ modo: 'lote', loteSel: 7 });
    expect(container.querySelector('option')!.textContent).toBe('L2-2612-01 · Travertino <b> 45×90 · en curso');
    expect(container.querySelector('option b')).toBeNull();
  });
});

describe('Menú «Agregar equipos»', () => {
  it('lista CEROS, tramos y otros sin datos (conteo 0 y «—»), soportes deshabilitado; desmarcar baja el total y atenúa el ventilador', () => {
    const { container } = vista();
    fireEvent.click(screen.getByText(/Agregar equipos/));
    const panel = container.querySelector('.enpanel')!;
    expect(panel.textContent).toContain('CEROS 51.948,6 kWh');
    expect(panel.textContent).toContain('Tramos de correa 0—');
    expect(panel.textContent).toContain('Soportes 0sin dato');
    expect(panel.querySelector('[title="Aún no hay soportes en el modelo de datos"]')).not.toBeNull();
    expect(panel.querySelector('.entot')!.textContent).toContain('1.948,6 kWh');
    fireEvent.click(container.querySelector('[data-eopen="CERO"]')!);
    fireEvent.click(container.querySelector('[data-eeq="CERO:CERO-021"]')!);
    expect(container.querySelector('.entot')!.textContent).toContain('1.461,5 kWh');
    expect(cajas()).toContain('1.461,5');
    expect(container.querySelector('[data-cero="CERO-021"]')!.getAttribute('opacity')).toBe('0.25');
    expect(container.querySelector('[data-cero="CERO-022"]')!.getAttribute('opacity')).toBe('1');
    expect(container.querySelector('[data-cero="CERO-021"] .fan.on')).toBeNull();
    fireEvent.click(container.querySelector('[data-etipo="CERO"]')!);
    expect(cajas()).toContain('—');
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
    fireEvent.click(container.querySelector('[data-eopen="CERO"]')!);
    ['CERO-022', 'CERO-023', 'CERO-024', 'CERO-025'].forEach((c) => fireEvent.click(container.querySelector(`[data-eeq="CERO:${c}"]`)!));
    expect(ancho(container)).toBeLessThan(todos);
  });

  const desmarcar = (container: Element, tipo: string, ids: string[]) => {
    fireEvent.click(screen.getByText(/Agregar equipos/));
    fireEvent.click(container.querySelector(`[data-eopen="${tipo}"]`)!);
    ids.forEach((c) => fireEvent.click(container.querySelector(`[data-eeq="${tipo}:${c}"]`)!));
  };
  const tramos20 = Array.from({ length: 20 }, (_, i) => `L2-T${String(i + 1).padStart(2, '0')}`);
  const completo: RespuestaEnergiaC3 = { ...BASE, equipos: [
    ...ceros.map((c) => ({ tipo: 'CERO' as const, codigo: c.cero, nombre: c.cero, linea: 2, kwh: c.kwh })),
    ...tramos20.map((t) => ({ tipo: 'TRAMO' as const, codigo: t, nombre: t, linea: 2, kwh: null })),
  ] } as RespuestaEnergiaC3;

  it('grosor por peso: todo marcado 10,3; solo CEROS 6,2; un CERO 3,7 (aunque los tramos no tengan kWh)', () => {
    const { container } = vista({ datos: completo });
    expect(ancho(container)).toBeCloseTo(10.3, 1);
    desmarcar(container, 'TRAMO', []);
    fireEvent.click(container.querySelector('[data-etipo="TRAMO"]')!);
    expect(ancho(container)).toBeCloseTo(6.2, 1);
    fireEvent.click(container.querySelector('[data-etipo="TRAMO"]')!);
    expect(ancho(container)).toBeCloseTo(10.3, 1);
  });

  it('un CERO de 25 equipos pesa 3,7; marcar tramos engruesa con kWh null; sin marcados no hay cable activo', () => {
    const { container } = vista({ datos: completo });
    desmarcar(container, 'CERO', ['CERO-022', 'CERO-023', 'CERO-024', 'CERO-025']);
    fireEvent.click(container.querySelector('[data-etipo="TRAMO"]')!);
    expect(ancho(container)).toBeCloseTo(3.7, 1);
    fireEvent.click(container.querySelector('[data-etipo="TRAMO"]')!);
    expect(ancho(container)).toBeGreaterThan(3.7);
    fireEvent.click(container.querySelector('[data-etipo="CERO"]')!);
    expect(container.querySelector('[data-fila="2"] path.powl')).not.toBeNull();
    fireEvent.click(container.querySelector('[data-etipo="TRAMO"]')!);
    expect(container.querySelector('[data-fila="2"] path.powl')).toBeNull();
  });

  it('correa solo bajo líneas con CERO y rectángulos separados', () => {
    const sinCeros: RespuestaEnergiaC3 = { ...BASE, flujo: { ...BASE.flujo, ceros: [] }, equipos: [
      ...['L3-T01', 'L3-T02'].map((t) => ({ tipo: 'TRAMO' as const, codigo: t, nombre: t, linea: 3, kwh: null })),
    ] } as RespuestaEnergiaC3;
    expect(vista({ datos: sinCeros }).container.querySelectorAll('.ene-tr')).toHaveLength(0);
    cleanup();
    const { container } = vista({ datos: conTramos });
    const r = container.querySelector('.ene-tr rect[rx="2"]')!;
    expect(r.getAttribute('stroke-width')).toBe('1');
    expect(Number(r.getAttribute('width'))).toBeCloseTo((1500 - 40 - 820) / 20 - 6, 1);
  });

  it('correa visible con tramos marcados, ordenada, con su tooltip; desaparece al desmarcar el tipo', () => {
    const { container } = vista({ datos: conTramos });
    const tr = container.querySelectorAll('.ene-tr');
    expect(tr).toHaveLength(2);
    expect(tr[0].getAttribute('data-tramo')).toBe('L2-T01');
    expect(tr[0].querySelector('title')!.textContent).toBe('L2-T01 · tramo · sin lecturas (su inversor aún no se captura)');
    expect(container.querySelector('svg[aria-label="Flujo de energía"]')!.textContent).toContain('LA CORREA DE ABAJO SON LOS TRAMOS');
    fireEvent.click(screen.getByText(/Agregar equipos/));
    fireEvent.click(container.querySelector('[data-etipo="TRAMO"]')!);
    expect(container.querySelectorAll('.ene-tr')).toHaveLength(0);
  });
});

describe('EnergiaC3 (con servicio simulado)', () => {
  it('«Por lote» manda lote=<id> con la lista de lotes', async () => {
    vi.mocked(fetchEnergia).mockResolvedValue(BASE);
    render(<FranjaProvider><RanuraFranja /><SeleccionProvider><EnergiaC3 /></SeleccionProvider></FranjaProvider>);
    await waitFor(() => expect(document.body.textContent).toContain('2.435,8 kWh'));
    expect(vi.mocked(fetchEnergia).mock.calls[0][1]).toBeNull();
    fireEvent.click(screen.getByText('Por lote / producto'));
    await waitFor(() => expect(vi.mocked(fetchEnergia).mock.calls.some((c) => c[1] === 7)).toBe(true));
    await waitFor(() => expect(document.querySelector('option')?.textContent).toContain('L2-2612-01'));
  });
});
