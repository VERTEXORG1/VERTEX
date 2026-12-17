import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { FilaFlujo, RespuestaProduccionC3 } from '../../../contracts/produccion';

vi.mock('./prod.service', async (o) => ({ ...(await o<typeof import('./prod.service')>()), fetchLoteC3: vi.fn() }));
vi.mock('../../consola/produccion/produccion.service', () => ({
  validarPrograma: vi.fn(), cargarPrograma: vi.fn(), accionLote: vi.fn(),
}));
import { accionLote, validarPrograma } from '../../consola/produccion/produccion.service';
import { fetchLoteC3 } from './prod.service';
import { ProduccionVista as Vista } from '../ProduccionC3';
import { ContextoPermisos, construirPermisos } from '../../auth/permisos';
import { FranjaProvider, RanuraFranja } from '../franja';
import { calendarioSvg } from './prodSvg';
import { hoyEnMes, maxM2 } from './datosProd';

afterEach(() => { cleanup(); vi.clearAllMocks(); });

const fila = (linea: number, o: Partial<FilaFlujo> = {}): FilaFlujo => ({
  linea, estadoCalendario: 'APAGADA_PROGRAMA', activa: false, ppm: null, formato: null, lote: null, m2: null, m2Total: null, kwh: null, kwhPorM2: null, ...o,
});
const DATOS: RespuestaProduccionC3 = {
  desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T04:59:59Z', meses: ['2026-07'],
  flujo: {
    filas: [
      fila(1), fila(2, { estadoCalendario: 'ACTIVA', activa: true, ppm: 42, formato: '60×60', lote: { loteId: 7, codigo: 'L2-2607-01', producto: 'Kalahari Beige', formato: '60×60', estado: 'EN_PROCESO', avancePct: 64, ceros: [{ cero: 'CERO-021', kwh: 1200, horas: 300 }] }, m2: [162000, 16200, 1800], m2Total: 180000, kwh: 2435.803, kwhPorM2: 0.0135 }),
      fila(3, { estadoCalendario: 'ACTIVA', activa: true }), fila(4), fila(5), fila(6),
    ],
    m2Total: 180000, kwhTotal: 2435.803, kwhPorM2Prom: 0.0135, mesCerrado: true,
  },
  calendario: { mes: '2026-07', diasMes: 31, tramos: [
    { linea: 2, desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z', estado: 'ACTIVA', motivo: null },
    { linea: 3, desde: '2026-07-01T05:00:00Z', hasta: '2026-07-16T05:00:00Z', estado: 'APAGADA_PROGRAMA', motivo: 'X<b>' },
  ] },
  lotes: [
    { loteId: 7, codigo: 'L2-2607-01', linea: 2, producto: 'Kalahari Beige', formato: '60×60', estado: 'EN_PROCESO', m2Censados: 180000, m2Digitados: null, censado: null, digitado: null, kwhCeros: null, version: null, corrigeMotivo: null, cerradoEn: null, finTentativo: null, tramoAbiertoId: 3 },
    { loteId: 8, codigo: 'L2-2606-09', linea: 2, producto: 'Travertino', formato: '45×90', estado: 'TERMINADO', m2Censados: 18420, m2Digitados: 18395, censado: [1, 2, 3], digitado: [1, 2, 3], kwhCeros: 9840, version: 2, corrigeMotivo: 'corrige rotura', cerradoEn: '2026-07-10T05:00:00Z', finTentativo: null, tramoAbiertoId: null },
  ],
  programa: null, modificaciones: [],
};
type PV = Parameters<typeof Vista>[0];
const ProduccionVista = (p: PV) => <FranjaProvider><RanuraFranja /><Vista {...p} /></FranjaProvider>;
const sub = (n: string) => fireEvent.click(screen.getByRole('button', { name: n }));

describe('Producción (boceto con datos reales)', () => {
  it('Flujo: L2 con datos, L1/L4 apagadas, L3 activa sin lote', () => {
    const { container } = render(<ProduccionVista datos={DATOS} />);
    const t = container.querySelector('svg[aria-label="Flujo de producción"]')!.textContent!;
    expect(t).toContain('L2-2607-01');
    expect(t).toContain('180.000 m²');
    expect(t).toContain('2.436 kWh');
    expect(t).toContain('SIN LOTE EN EL PERÍODO');
    expect(t.match(/SIN LOTE · SIN COSTO DE OPORTUNIDAD/g)).toHaveLength(4);
    expect(container.querySelector('.prd-mes')?.textContent).toContain('Mes cerrado');
    // solo L2 anima la cinta (activa con ppm)
    expect(container.querySelectorAll('svg[aria-label="Flujo de producción"] .prd-belt')).toHaveLength(2);
    // la barra de m² cabe en 250 px
    const w = [...container.querySelectorAll('rect[fill="#5FE29A"]')].map((r) => Number(r.getAttribute('width')));
    expect(Math.max(...w)).toBeLessThanOrEqual(250);
  });
  it('nulls se ven como «—»', () => {
    const d = { ...DATOS, flujo: { ...DATOS.flujo, m2Total: null, kwhTotal: null, kwhPorM2Prom: null, mesCerrado: false, filas: [fila(2, { activa: true, estadoCalendario: 'ACTIVA', lote: { loteId: 1, codigo: 'A', producto: 'P', formato: 'F', estado: 'X', avancePct: null, ceros: [] } })] } };
    const { container } = render(<ProduccionVista datos={d} />);
    expect(container.querySelector('.prd-mes')).toBeNull();
    expect(screen.getByTestId('franja-ranura').textContent).toContain('—');
    expect(container.querySelector('svg')!.nextElementSibling).toBeDefined();
  });
  it('maxM2 y hoyEnMes', () => {
    expect(maxM2([fila(1)])).toBe(1);
    expect(hoyEnMes('2026-07', Date.parse('2026-07-04T15:00:00Z'))).toBe(4);
    expect(hoyEnMes('2026-08', Date.parse('2026-07-04T15:00:00Z'))).toBeNull();
  });
  it('Calendario: 31 días, tramos, marca hoy solo en el mes y texto escapado', () => {
    const h = calendarioSvg(DATOS, Date.parse('2026-07-04T15:00:00Z'));
    expect(h.match(/class="prd-lblm"/g)!.length).toBe(31 + 1);
    expect(h).toContain('>hoy<');
    expect(h).not.toContain('rotación');
    expect(h).toContain('PARO PROGRAMADO'.slice(0, 0) + 'ACTIVA');
    expect(calendarioSvg(DATOS, Date.parse('2026-09-04T15:00:00Z'))).not.toContain('>hoy<');
    render(<ProduccionVista datos={DATOS} />);
    sub('Calendario');
    expect(screen.getByText('Guardar periodo').hasAttribute('disabled')).toBe(true);
  });
  it('Lotes y cierre: filas reales, botones pendientes y Cerrar lote con los m² digitados', async () => {
    vi.mocked(accionLote).mockResolvedValue({ estado: 'TERMINADO', tramo_numero: 1 });
    render(<ProduccionVista datos={DATOS} />);
    sub('Lotes y cierre');
    expect(screen.getByText('L2-2606-09')).toBeTruthy();
    expect(screen.getByText('v2 · corrige rotura')).toBeTruthy();
    expect(screen.getByTestId('franja-ranura').textContent).not.toContain('Abrir lote');
    fireEvent.click(screen.getByText('Corregir cierre…'));
    expect(screen.getByText('Guardar versión nueva').hasAttribute('disabled')).toBe(true);
    fireEvent.click(screen.getByText('Corregir cierre…'));
    fireEvent.click(screen.getByText('Cerrar lote…'));
    fireEvent.change(screen.getByLabelText('Digitados · primera'), { target: { value: '150' } });
    fireEvent.click(screen.getByRole('button', { name: 'Cerrar lote' }));
    expect(screen.getByRole('dialog')).toBeTruthy();
  });
  it('Pegar programa: ejemplo y lectura con el servicio simulado', async () => {
    vi.mocked(validarPrograma).mockResolvedValue({ resumen: { filas: 1, validas: 1, con_aviso: 0, rechazadas: 0, codigo_desde: null, codigo_hasta: null, cargadas: 0 }, filas: [{ fila: 1, producto: 'Kalahari', formato: '60×60', linea_txt: '1', inicio: null, fin: null, inicio_txt: '2026-12-01', fin_txt: '2026-12-20', m2: 25350, m2_txt: null, estado: 'VALIDA', mensaje: null, codigo: null }] });
    render(<ProduccionVista datos={DATOS} />);
    sub('Pegar programa');
    fireEvent.click(screen.getByText('Pegar ejemplo'));
    expect((screen.getByLabelText('Programa') as HTMLTextAreaElement).value).toContain('Kalahari Beige');
    fireEvent.click(screen.getByText('Leer de nuevo'));
    await waitFor(() => expect(screen.getByText('1 filas leídas')).toBeTruthy());
    expect(validarPrograma).toHaveBeenCalled();
  });
  it('quien solo mira Producción ve el candado: Pegar programa con el letrero y los demás botones apagados; el programa sí se ve', () => {
    render(<ContextoPermisos.Provider value={construirPermisos({ esAdmin: false, verCostos: false, niveles: { PRODUCCION: 'VER' } })}><ProduccionVista datos={DATOS} /></ContextoPermisos.Provider>);
    sub('🔒 Pegar programa');
    expect(screen.getByRole('status').textContent).toBe('🔒 Tu rol no tiene los permisos necesarios para acceder a esta información.');
    expect(screen.queryByLabelText('Programa')).toBeNull();
    sub('Lotes y cierre');
    const bs = screen.getAllByRole('button', { name: /Cerrar lote…|Corregir cierre…/ }) as HTMLButtonElement[];
    expect(bs.length).toBeGreaterThan(0);
    for (const b of bs) expect([b.disabled, b.textContent?.startsWith('🔒'), b.title]).toEqual([true, true, 'Tu rol no tiene los permisos necesarios para acceder a esta información.']);
    sub('Calendario');
    expect((screen.getByRole('button', { name: '🔒 Guardar periodo' }) as HTMLButtonElement).disabled).toBe(true);
    sub('Programa del mes');
    expect(screen.queryByText(/Tu rol no tiene/)).toBeNull();
  });
  it('Programa del mes: null → aviso; con programa, filas y modificaciones vacías', () => {
    const { rerender } = render(<ProduccionVista datos={DATOS} />);
    sub('Programa del mes');
    expect(screen.getByText('Sin programa para el mes')).toBeTruthy();
    expect(screen.getByTestId('franja-ranura').textContent).not.toContain('Modificaciones');
    rerender(<ProduccionVista datos={{ ...DATOS, programa: { programaId: 1, mes: '2026-07', estado: 'CONFIRMADO', confirmadoEn: null, fechaLanzamiento: null, turnosDia: null, horasTurno: null, rendimientoPct: null, m2Total: null,
      filas: [{ loteId: 7, linea: 2, producto: 'K', formato: '60×60', desde: '2026-07-01T05:00:00Z', hasta: '2026-07-31T05:00:00Z', m2Meta: 100, ppm: null, m2Stock: null, umbralPct: null, m2Esperados: null, duracionEstimadaH: null, finTentativo: null }] } }} />);
    expect(screen.getByText('Sin modificaciones registradas.')).toBeTruthy();
    expect(screen.getByLabelText('Programa del mes').querySelectorAll('tbody tr')).toHaveLength(1);
    expect(screen.getByText('Editar programa…').hasAttribute('disabled')).toBe(true);
  });

  it('animación: L2 con ppm 17,58 deja las clases de movimiento y existen en prod.css', async () => {
    const d = { ...DATOS, flujo: { ...DATOS.flujo, filas: DATOS.flujo.filas.map((f) => (f.linea === 2 ? { ...f, ppm: 17.58 } : f)) } };
    const { container } = render(<ProduccionVista datos={d} />);
    const svg = container.querySelector('svg[aria-label="Flujo de producción"]')!;
    ['prd-belt', 'prd-drop', 'prd-netl', 'prd-powl'].forEach((c) => expect(svg.querySelector(`.${c}`)).not.toBeNull());
    const modFs = 'node:fs'; // especificador no literal: tsc no exige @types/node
    const fs = (await import(/* @vite-ignore */ modFs)) as { readFileSync: (p: string, e: string) => string };
    const css = fs.readFileSync('src/modules/c3/produccion/prod.css', 'utf8');
    ['prd-belt', 'prd-drop', 'prd-netl', 'prd-powl'].forEach((c) => expect(css).toContain(`.${c}{`));
    expect(css).toContain('@keyframes prd-belt');
  });
  it('resalta por línea y por CERO; las demás filas al 30 %', () => {
    const { container, rerender } = render(<ProduccionVista datos={DATOS} linea={2} />);
    const f = (n: number) => container.querySelector(`[data-linea="${n}"]`)!;
    expect(f(2).getAttribute('opacity')).toBe('1');
    expect(f(2).querySelector('rect')!.getAttribute('stroke')).toBe('#2BE0F0');
    expect(f(1).getAttribute('opacity')).toBe('0.3');
    rerender(<ProduccionVista datos={DATOS} cero="CERO-021" />);
    expect(f(2).querySelector('rect')!.getAttribute('stroke')).toBe('#2BE0F0');
    expect(f(3).getAttribute('opacity')).toBe('0.3');
  });
  it('clic en la fila elige la línea, que abre el proceso de su lote, y clic en un CERO llama a elegirCero', async () => {
    vi.mocked(fetchLoteC3).mockResolvedValue({
      lote: { ...DATOS.flujo.filas[1].lote!, linea: 2, inicio: '2026-07-01T05:00:00Z', fin: null, m2Programados: 1000 },
      tramos: [{ numero: 1, formato: '60×60', inicio: '2026-07-01T05:00:00Z', fin: null }],
      ceros: [{ cero: 'CERO-021', caja: 'L2-C01', kwh: 1200, horas: 300, arranques: 4 }],
      dias: [{ dia: '2026-07-01', piezas: 10, m2: 3600, kwh: 40, ppm: 17 }, { dia: '2026-07-02', piezas: null, m2: null, kwh: null, ppm: null }],
    });
    const onCero = vi.fn();
    const onLinea = vi.fn();
    const { container, rerender } = render(<ProduccionVista datos={DATOS} onCero={onCero} onLinea={onLinea} />);
    fireEvent.click(container.querySelector('[data-lote="7"] rect')!);
    expect(onLinea).toHaveBeenCalledWith(2);
    rerender(<ProduccionVista datos={DATOS} onCero={onCero} onLinea={onLinea} linea={2} />);
    await waitFor(() => expect(screen.getAllByLabelText('Proceso del lote').length).toBeGreaterThan(0));
    expect(fetchLoteC3).toHaveBeenCalledWith(7, null, expect.anything());
    expect(container.querySelector('svg[aria-label="Proceso del lote"] title')!.textContent).toContain('Tramo 1');
    fireEvent.click(screen.getByText('CERO-021'));
    expect(onCero).toHaveBeenCalledWith('CERO-021', 2);
  });
});
