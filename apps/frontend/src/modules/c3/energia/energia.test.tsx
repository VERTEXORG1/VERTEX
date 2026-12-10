import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { RespuestaEnergiaC3 } from '../../../contracts/energia';
import { EnergiaC3, EnergiaVista } from '../EnergiaC3';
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
const vista = (o: Partial<React.ComponentProps<typeof EnergiaVista>> = {}) =>
  render(<EnergiaVista datos={BASE} modo="mes" loteSel={null} lotes={BASE.lotes} {...o} />);

describe('Energía y costos (boceto con datos reales)', () => {
  it('flujo: L2 con 2.435,8 kWh y 5 ventiladores; los que están en marcha giran', () => {
    const { container } = vista();
    const txt = container.querySelector('svg[aria-label="Flujo de energía"]')!.textContent!;
    expect(txt).toContain('2.435,8 kWh');
    expect(container.querySelectorAll('.ene-ven')).toHaveLength(5);
    expect(container.querySelectorAll('.fan.on')).toHaveLength(2);
    expect(container.querySelector('.ene-ven title')!.textContent).toContain('CERO-021 · 487,2 kWh');
    expect(container.querySelector('.strip')!.textContent).toContain('$ 812');
  });

  it('nulos salen como «—»', () => {
    const { container } = vista();
    expect(container.querySelectorAll('.ene-ven title')[4].textContent).toContain('CERO-025 · — kWh');
    expect(container.querySelector('[data-fila="1"]')!.textContent).toContain('—');
  });

  it('sin VER_COSTOS: candado en Precios y Costo de oportunidad, y 🔒 en el valor del kWh', () => {
    const d = { ...BASE, verCostos: false, tarifaVigente: null };
    const { container } = vista({ datos: d });
    expect(container.querySelector('.strip')!.textContent).toContain('🔒');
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
    rerender(<EnergiaVista datos={d} modo="mes" loteSel={null} lotes={[]} />);
    expect(container.textContent).toContain('MED-L2');
    expect(container.textContent).toContain('Contador <línea> 2');
    expect(container.querySelectorAll('tbody tr')).toHaveLength(2);
    expect(container.textContent).toContain('1 de línea + 1 de planta');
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

describe('EnergiaC3 (con servicio simulado)', () => {
  it('«Por lote» manda lote=<id> con la lista de lotes', async () => {
    vi.mocked(fetchEnergia).mockResolvedValue(BASE);
    render(<SeleccionProvider><EnergiaC3 /></SeleccionProvider>);
    await waitFor(() => expect(document.body.textContent).toContain('2.435,8 kWh'));
    expect(vi.mocked(fetchEnergia).mock.calls[0][1]).toBeNull();
    fireEvent.click(screen.getByText('Por lote / producto'));
    await waitFor(() => expect(vi.mocked(fetchEnergia).mock.calls.some((c) => c[1] === 7)).toBe(true));
    await waitFor(() => expect(document.querySelector('option')?.textContent).toContain('L2-2612-01'));
  });
});
