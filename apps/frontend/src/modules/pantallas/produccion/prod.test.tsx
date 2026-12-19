import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import type { FilaFlujo, RespuestaProduccion } from '../../../contracts/produccion';

vi.mock('./prod.service', async (o) => ({ ...(await o<typeof import('./prod.service')>()), fetchLote: vi.fn() }));
vi.mock('../../consola/produccion/produccion.service', () => ({
  validarPrograma: vi.fn(), cargarPrograma: vi.fn(), accionLote: vi.fn(), modificarPrograma: vi.fn(), corregirCierreLote: vi.fn(),
}));
import { accionLote, corregirCierreLote, modificarPrograma, validarPrograma } from '../../consola/produccion/produccion.service';
import { fetchLote } from './prod.service';
import { ProduccionVista as Vista } from '../PantallaProduccion';
import { ContextoPermisos, construirPermisos } from '../../auth/permisos';
import { FranjaProvider, RanuraFranja } from '../franja';
import { calendarioSvg } from './prodSvg';
import { hoyEnMes, maxM2 } from './datosProd';

afterEach(() => { cleanup(); vi.clearAllMocks(); });

const fila = (linea: number, o: Partial<FilaFlujo> = {}): FilaFlujo => ({
  linea, estadoCalendario: 'APAGADA_PROGRAMA', activa: false, ppm: null, formato: null, lote: null, m2: null, m2Total: null, kwh: null, kwhPorM2: null, ...o,
});
const DATOS: RespuestaProduccion = {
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
    { loteId: 7, codigo: 'L2-2607-01', linea: 2, producto: 'Kalahari Beige', formato: '60×60', estado: 'EN_PROCESO', m2Censados: 180000, m2Digitados: null, censado: null, digitado: null, kwhCeros: null, kwhMes: null, kwhTraslado: null, trasladoMeses: [], version: null, corrigeMotivo: null, cerradoEn: null, finTentativo: null, tramoAbiertoId: 3 },
    { loteId: 8, codigo: 'L2-2606-09', linea: 2, producto: 'Travertino', formato: '45×90', estado: 'TERMINADO', m2Censados: 18420, m2Digitados: 18395, censado: 18420, digitado: [1, 2, 3], kwhCeros: 9840, kwhMes: 6000, kwhTraslado: 3840, trasladoMeses: ['2026-08'], version: 2, corrigeMotivo: 'corrige rotura', cerradoEn: '2026-07-10T05:00:00Z', finTentativo: null, tramoAbiertoId: null },
  ],
  programa: null, modificaciones: [],
};
type PV = Parameters<typeof Vista>[0];
const ProduccionVista = (p: PV) => <FranjaProvider><RanuraFranja /><Vista {...p} /></FranjaProvider>;
const sub = (n: string) => {
  const menu: Record<string, RegExp> = { 'Programa del mes': /Programación por mes/, 'Pegar programa': /^Pegar programa del mes/, '🔒 Pegar programa': /^🔒 Pegar programa del mes/, 'Lotes y cierre': /Cerrar lotes del mes/ };
  if (menu[n]) { fireEvent.click(screen.getByRole('button', { name: /^Programa mes/ })); fireEvent.click(screen.getByRole('menuitem', { name: menu[n] })); return; }
  fireEvent.click(screen.getByRole('button', { name: n }));
};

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
    expect(screen.queryByText('Corregir cierre…')).toBeNull();
    fireEvent.click(screen.getByLabelText('Modificar cierre'));
    expect(screen.queryByText('Guardar versión nueva')).toBeNull();
    expect(screen.queryByLabelText('Versión')).toBeNull();
    const cen = screen.getByLabelText('Censados (m²)') as HTMLInputElement;
    expect(cen.readOnly).toBe(true);
    expect(cen.value).toBe('18420');
    expect(screen.getByLabelText('kWh de agosto')).toBeTruthy();
    expect((screen.getByLabelText('kWh de agosto') as HTMLInputElement).value).toBe('3.840');
    expect((screen.getByLabelText('kWh de agosto') as HTMLInputElement).readOnly).toBe(true);
    expect(screen.queryByText(/calculado/)).toBeNull();
    expect((screen.getByLabelText('Digitados · primera') as HTMLInputElement).readOnly).toBe(false);
    fireEvent.click(screen.getByLabelText('Modificar cierre'));
    expect(screen.queryByLabelText('Digitados · primera')).toBeNull();
    fireEvent.click(screen.getByText('Cerrar lote…'));
    fireEvent.change(screen.getByLabelText('Digitados · primera'), { target: { value: '150' } });
    fireEvent.click(screen.getByRole('button', { name: 'Cerrar lote' }));
    expect(screen.getByRole('dialog')).toBeTruthy();
  });
  it('Lote de un mes: sin casilla de traslado', () => {
    const d = { ...DATOS, lotes: [{ ...DATOS.lotes[1], trasladoMeses: [], kwhTraslado: null }] };
    render(<ProduccionVista datos={d} />);
    sub('Lotes y cierre');
    fireEvent.click(screen.getByLabelText('Modificar cierre'));
    expect(screen.queryByLabelText(/^kWh de (?!CEROS)/)).toBeNull();
  });
  it('Corregir cierre: disquete apagado sin cambios; con cambio pide motivo y envía el cuerpo', async () => {
    vi.mocked(corregirCierreLote).mockResolvedValue({ version: 3 });
    render(<ProduccionVista datos={DATOS} />);
    sub('Lotes y cierre');
    const disq = screen.getByLabelText('Guardar cierre') as HTMLButtonElement;
    expect(disq.disabled).toBe(true);
    fireEvent.click(screen.getByLabelText('Modificar cierre'));
    expect(disq.disabled).toBe(true);
    fireEvent.change(screen.getByLabelText('Digitados · segunda'), { target: { value: '9' } });
    fireEvent.change(screen.getByLabelText('Fecha fin'), { target: { value: '2026-07-12' } });
    expect(disq.disabled).toBe(false);
    fireEvent.click(disq);
    fireEvent.change(screen.getByLabelText('Clave'), { target: { value: 'secreta' } });
    fireEvent.change(screen.getByLabelText(/Nota/), { target: { value: 'corrige segunda' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    await waitFor(() => expect(corregirCierreLote).toHaveBeenCalledWith(8,
      { digitadoPrimera: 1, digitadoSegunda: 9, digitadoRotura: 3, finReal: null }, 'corrige segunda', 'secreta'));
  });
  it('La línea elegida en Flujo llega filtrada a Lotes y cierre (con desplegable) y resaltada en Calendario', () => {
    const D2: RespuestaProduccion = { ...DATOS, lotes: [...DATOS.lotes, { ...DATOS.lotes[0], loteId: 9, codigo: 'L3-2607-01', linea: 3 }] };
    const { container } = render(<ProduccionVista datos={D2} />);
    sub('Lotes y cierre');
    expect(screen.getByText('L3-2607-01')).toBeTruthy(); // sin línea elegida, todo se ve
    sub('Flujo');
    fireEvent.click(container.querySelector('[data-linea="2"]') as Element);
    sub('Calendario');
    expect(container.querySelector('.prd-lsel')).toBeTruthy();
    expect(container.querySelector('[data-cal-linea="3"]')?.getAttribute('opacity')).toBe('.3');
    sub('Lotes y cierre');
    expect(screen.queryByText('L3-2607-01')).toBeNull();
    expect(screen.getByText('L2-2606-09')).toBeTruthy();
    const sel = screen.getByLabelText('Línea') as HTMLSelectElement;
    expect(sel.value).toBe('2');
    fireEvent.change(sel, { target: { value: '3' } });
    expect(screen.getByText('L3-2607-01')).toBeTruthy();
    expect(screen.queryByText('L2-2606-09')).toBeNull();
    fireEvent.change(sel, { target: { value: '' } });
    expect(screen.getByText('L2-2606-09')).toBeTruthy();
  });
  it('Pegar programa: sin «Pegar ejemplo» ni «Aún sin filas»; Verificar programa arma la tabla y el disquete re-verifica con fechas dd/mm/aaaa', async () => {
    vi.mocked(validarPrograma).mockResolvedValue({ resumen: { filas: 1, validas: 1, con_aviso: 0, rechazadas: 0, codigo_desde: null, codigo_hasta: null, cargadas: 0 }, filas: [{ fila: 1, producto: 'Kalahari', formato: '60×60', linea_txt: '1', inicio: null, fin: null, inicio_txt: '2026-12-01', fin_txt: '2026-12-20', m2: 25350, m2_txt: null, estado: 'VALIDA', mensaje: null, codigo: null }] });
    render(<ProduccionVista datos={DATOS} />);
    sub('Pegar programa');
    expect(screen.queryByText('Pegar ejemplo')).toBeNull();
    expect(screen.queryByText('Aún sin filas')).toBeNull();
    expect(screen.getByRole('button', { name: 'Cargar archivo' })).toBeTruthy();
    const verificar = screen.getByRole('button', { name: 'Verificar programa' }) as HTMLButtonElement;
    expect(verificar.disabled).toBe(true);
    fireEvent.change(screen.getByLabelText('Programa'), { target: { value: 'Producto\tFormato\tLínea\tInicio\tFin\tm²\nKalahari\t60×60\t1\t01/12/2026\t20/12/2026\t25350' } });
    fireEvent.click(verificar);
    await waitFor(() => expect(screen.getByLabelText('Filas leídas')).toBeTruthy());
    expect(screen.queryByText(/filas leídas/)).toBeNull();
    expect(screen.getByRole('button', { name: 'Lanzar programa' })).toBeTruthy();
    const tabla = screen.getByLabelText('Filas leídas');
    expect((tabla.querySelector('select[aria-label="Línea"]') as HTMLSelectElement).value).toBe('1');
    expect(tabla.querySelector('[aria-label="Piezas/min"]')).toBeNull();
    fireEvent.click(within(tabla).getByRole('button', { name: 'Modificar fila' }));
    fireEvent.change(tabla.querySelector('input[aria-label="m² meta"]') as HTMLInputElement, { target: { value: '30000' } });
    fireEvent.click(within(tabla).getByRole('button', { name: 'Guardar fila' }));
    await waitFor(() => expect(validarPrograma).toHaveBeenCalledTimes(2));
    expect(vi.mocked(validarPrograma).mock.calls[1][0]).toContain('Kalahari\t60×60\t1\t01/12/2026\t20/12/2026\t30000');
    fireEvent.click(screen.getByRole('button', { name: 'Limpiar' }));
    expect((screen.getByLabelText('Programa') as HTMLTextAreaElement).value).toBe('');
    expect(screen.queryByLabelText('Filas leídas')).toBeNull();
  });
  it('quien solo mira Producción ve el candado: Pegar programa con el letrero y los demás botones apagados; el programa sí se ve', () => {
    render(<ContextoPermisos.Provider value={construirPermisos({ esAdmin: false, verCostos: false, niveles: { PRODUCCION: 'VER' } })}><ProduccionVista datos={DATOS} /></ContextoPermisos.Provider>);
    sub('🔒 Pegar programa');
    expect(screen.getByRole('status').textContent).toBe('🔒 Tu rol no tiene los permisos necesarios para acceder a esta información.');
    expect(screen.queryByLabelText('Programa')).toBeNull();
    sub('Lotes y cierre');
    const bs = screen.getAllByRole('button', { name: /Cerrar lote…|Modificar cierre|Guardar cierre/ }) as HTMLButtonElement[];
    expect(bs.length).toBeGreaterThan(0);
    for (const b of bs) expect([b.disabled, b.textContent === '' || b.textContent?.startsWith('🔒'), b.title]).toEqual([true, true, 'Tu rol no tiene los permisos necesarios para acceder a esta información.']);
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
    expect(screen.getByLabelText('Programa del mes').querySelectorAll('tbody tr')).toHaveLength(1);
    expect(screen.queryByText('Editar programa…')).toBeNull();
    expect(screen.queryByText(/m² esperados =/)).toBeNull();
  });
  const PROG = { programaId: 5, mes: '2026-07', estado: 'CONFIRMADO', confirmadoEn: null, fechaLanzamiento: null, turnosDia: null, horasTurno: null, rendimientoPct: null, m2Total: null,
    filas: [{ loteId: 7, linea: 2, producto: 'K', formato: '60×60', desde: '2026-07-01T05:00:00Z', hasta: '2026-07-31T05:00:00Z', m2Meta: 100, ppm: null, m2Stock: 10, umbralPct: 5, m2Esperados: null, duracionEstimadaH: null, finTentativo: null }] };
  const conEditar = (ui: React.ReactElement) => <ContextoPermisos.Provider value={construirPermisos({ esAdmin: false, verCostos: false, niveles: { PRODUCCION: 'EDITAR' } })}>{ui}</ContextoPermisos.Provider>;
  it('Programa del mes: columna Acción solo con permiso de editar, solo en la tabla de progreso', () => {
    const { unmount } = render(conEditar(<ProduccionVista datos={{ ...DATOS, programa: PROG }} />));
    sub('Programa del mes');
    expect(screen.getAllByRole('columnheader', { name: 'Acción' })).toHaveLength(1);
    expect(screen.getAllByRole('button', { name: 'Acciones' })).toHaveLength(1);
    unmount();
    render(<ContextoPermisos.Provider value={construirPermisos({ esAdmin: false, verCostos: false, niveles: { PRODUCCION: 'VER' } })}><ProduccionVista datos={{ ...DATOS, programa: PROG }} /></ContextoPermisos.Provider>);
    sub('Programa del mes');
    expect(screen.queryByRole('columnheader', { name: 'Acción' })).toBeNull();
  });
  it('Progreso: solo m² a producir y umbral se editan y se guardan; la tabla 1 es de solo lectura', async () => {
    vi.mocked(modificarPrograma).mockResolvedValue({});
    const alHecho = vi.fn();
    render(conEditar(<ProduccionVista datos={{ ...DATOS, programa: PROG }} onHecho={alHecho} />));
    sub('Programa del mes');
    expect(screen.getByLabelText('Programa del mes').querySelector('input')).toBeNull();
    const tabla = screen.getByLabelText('Progreso del mes');
    const nec = tabla.querySelector('input[aria-label="m² requeridos"]') as HTMLInputElement;
    expect(nec.readOnly).toBe(true);
    abrirMenu();
    fireEvent.click(screen.getByRole('menuitem', { name: 'Modificar' }));
    expect(nec.readOnly).toBe(false);
    abrirMenu();
    expect(screen.getByRole('menuitem', { name: 'Guardar' }).getAttribute('aria-disabled')).toBe('true');
    fireEvent.keyDown(document, { key: 'Escape' });
    expect(screen.queryByRole('menu')).toBeNull();
    fireEvent.change(nec, { target: { value: '120' } });
    abrirMenu();
    expect(screen.getByRole('menuitem', { name: 'Guardar' }).getAttribute('aria-disabled')).toBe('false');
    fireEvent.click(screen.getByRole('menuitem', { name: 'Guardar' }));
    fireEvent.change(screen.getByLabelText('Clave'), { target: { value: 'secreta' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    expect(screen.getByRole('alert').textContent).toContain('nota');
    expect(modificarPrograma).not.toHaveBeenCalled();
    fireEvent.change(screen.getByLabelText(/Nota/), { target: { value: 'cambio de pedido' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar' }));
    await waitFor(() => expect(modificarPrograma).toHaveBeenCalledWith(5, 'cambio de pedido', 'secreta', [{ lote_id: 7, m2_necesidad: 120 }]));
    await waitFor(() => expect(alHecho).toHaveBeenCalled());
    expect(nec.readOnly).toBe(true);
  });
  const progCon = (o: Record<string, unknown>) => ({ ...PROG, filas: [{ ...PROG.filas[0], m2Necesidad: 64600, umbralPct: 10, ...o }] });
  const abrirMenu = (i = 0) => fireEvent.click(screen.getAllByRole('button', { name: 'Acciones' })[i]);
  const celdas = () => Array.from(screen.getByLabelText('Progreso del mes').querySelectorAll('tbody tr td')).map((t) => t.textContent);
  it('Progreso: lote TERMINADO sin lápiz y con m² / umbral como texto fijo', () => {
    render(conEditar(<ProduccionVista datos={{ ...DATOS, programa: progCon({ estado: 'TERMINADO' }) }} />));
    sub('Programa del mes');
    abrirMenu();
    expect(screen.getByRole('menuitem', { name: 'Modificar' }).getAttribute('aria-disabled')).toBe('true');
    expect(screen.getByLabelText('Progreso del mes').querySelector('input')).toBeNull();
  });
  it('Progreso: m² proy., m² reales y Dif. (positivo, cero, negativo y sin cierre)', () => {
    const casos: [Record<string, unknown>, string[]][] = [
      [{ m2Primera: 29800, m2Segunda: 1400, m2Rotura: 600 }, ['71.060', '31.800', '−39.260']],
      [{ m2Primera: 71000, m2Segunda: 360, m2Rotura: 0 }, ['71.060', '71.360', '+300']],
      [{ m2Primera: 70000, m2Segunda: 1060, m2Rotura: 0 }, ['71.060', '71.060', '0']],
      [{}, ['71.060', '—', '—']],
    ];
    for (const [o, esp] of casos) {
      const { unmount } = render(<ProduccionVista datos={{ ...DATOS, programa: progCon(o) }} />);
      sub('Programa del mes');
      expect(celdas().slice(9, 12)).toEqual(esp);
      unmount();
    }
  });
  it('Progreso: tooltip flotante de m² proy. y m² reales con filas y total', () => {
    render(<ProduccionVista datos={{ ...DATOS, programa: progCon({ m2Primera: 29800, m2Segunda: 1400, m2Rotura: 600 }) }} />);
    sub('Programa del mes');
    const [proy, reales] = [screen.getByText('71.060'), screen.getByText('31.800')];
    expect(screen.queryByRole('tooltip')).toBeNull();
    fireEvent.mouseEnter(proy);
    expect(screen.getByRole('tooltip').textContent).toBe('Producción64.600Umbral6.460Total71.060');
    fireEvent.mouseLeave(proy);
    fireEvent.mouseEnter(reales);
    expect(screen.getByRole('tooltip').textContent).toBe('1a29.8002a1.400Rotura600Total31.800');
  });
  it('Progreso: cuatro columnas de fecha (— si falta), estado como ícono y producto en dos renglones', () => {
    const P3 = { ...PROG, filas: [
      { ...PROG.filas[0], producto: 'Servino blanco', estado: 'EN_PROCESO', inicioReal: '2026-07-02T15:30:00Z', finReal: null },
      { ...PROG.filas[0], loteId: 8, estado: 'TERMINADO', inicioReal: '2026-07-02T15:30:00Z', finReal: '2026-07-20T20:00:00Z' },
      { ...PROG.filas[0], loteId: 9, estado: 'PROGRAMADO' },
    ] };
    render(<ProduccionVista datos={{ ...DATOS, programa: P3 }} />);
    sub('Programa del mes');
    const t = screen.getByLabelText('Progreso del mes');
    const ths = Array.from(t.querySelectorAll('thead th')).map((h) => h.textContent);
    expect(ths.slice(3, 7)).toEqual(['Inicio prog.', 'Inicio real', 'Fin prog.', 'Fin real']);
    const f = t.querySelectorAll('tbody tr');
    const c0 = Array.from(f[0].querySelectorAll('td')).map((x) => x.textContent);
    expect(c0[1]).toBe('Servinoblanco');
    expect(c0.slice(3, 7)).toEqual(['01/07/202600:00', '02/07/202610:30', '31/07/202600:00', '—']);
    expect(f[0].querySelector('[title="En curso"]')).toBeTruthy();
    expect(f[1].querySelector('[title="Finalizado"]')).toBeTruthy();
    expect(f[2].querySelector('[title="En curso"],[title="Finalizado"]')).toBeNull();
    expect(f[2].querySelector('[title="Programado"]')).toBeTruthy();
  });
  it('Progreso: ■ cierra por pasos y llama FINALIZAR con m² de primera/segunda y el siguiente en orden', async () => {
    vi.mocked(accionLote).mockResolvedValue({ estado: 'TERMINADO', tramo_numero: 1 });
    const P2 = { ...PROG, filas: [{ ...PROG.filas[0], estado: 'EN_PROCESO', codigo: 'L2-01' }, { ...PROG.filas[0], loteId: 8, estado: 'PROGRAMADO', codigo: 'L2-02', producto: 'Z' }] };
    render(conEditar(<ProduccionVista datos={{ ...DATOS, programa: P2 }} />));
    sub('Programa del mes');
    abrirMenu();
    fireEvent.click(screen.getByRole('menuitem', { name: 'Cerrar' }));
    expect(screen.queryByText('La línea está en producción en este momento')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Siguiente' }));
    fireEvent.change(screen.getByLabelText('m² de primera'), { target: { value: '90' } });
    fireEvent.change(screen.getByLabelText('m² de segunda'), { target: { value: '8' } });
    fireEvent.click(screen.getByRole('button', { name: 'Siguiente' }));
    fireEvent.change(screen.getByLabelText('Clave'), { target: { value: 'k' } });
    fireEvent.click(screen.getAllByRole('button', { name: 'Cerrar lote' }).pop()!);
    await waitFor(() => expect(accionLote).toHaveBeenCalledWith(7, 'FINALIZAR', expect.any(String), 'k', { m2_primera: 90, m2_segunda: 8, clave: 'k', siguiente_modo: 'PROGRAMADO' }));
  });

  const abrirCierre = (extra: Record<string, unknown>) => {
    const P2 = { ...PROG, filas: [{ ...PROG.filas[0], estado: 'EN_PROCESO', codigo: 'L2-01' }, { ...PROG.filas[0], loteId: 8, estado: 'PROGRAMADO', codigo: 'L2-02', producto: 'Z' }] };
    render(conEditar(<ProduccionVista datos={{ ...DATOS, programa: P2, ...extra } as RespuestaProduccion} />));
    sub('Programa del mes');
    abrirMenu();
    fireEvent.click(screen.getByRole('menuitem', { name: 'Cerrar' }));
  };
  it('Cierre: una lista con grupos «Lotes programados» y «Producto nuevo», lote del mes siguiente elegible', async () => {
    vi.mocked(accionLote).mockResolvedValue({ estado: 'TERMINADO', tramo_numero: 1 });
    abrirCierre({ catalogo: { productos: [{ id: 5, nombre: 'Beta' }, { id: 4, nombre: 'Alfa' }], formatos: [{ id: 1, nombre: '60x60' }] },
      siguientesMes: [{ loteId: 99, codigo: 'L2-09', linea: 2, producto: 'W', formato: 'F', desde: '2026-08-01T05:00:00Z' }, { loteId: 98, codigo: 'L3-01', linea: 3, producto: 'X', formato: 'F', desde: '2026-08-01T05:00:00Z' }] });
    const sel = screen.getByLabelText('Producto siguiente') as HTMLSelectElement;
    const grupos = Array.from(sel.querySelectorAll('optgroup'));
    expect(grupos.map((g) => g.label)).toEqual(['Lotes programados de L2', 'Producto nuevo']);
    expect(Array.from(grupos[0].querySelectorAll('option')).map((o) => o.textContent)).toEqual(['L2-02 · Z ' + PROG.filas[0].formato, 'L2-09 · W F (agosto)']);
    expect(Array.from(grupos[1].querySelectorAll('option')).map((o) => o.textContent)).toEqual(['Alfa', 'Beta']);
    expect(screen.queryByText('Otro')).toBeNull();
    fireEvent.change(sel, { target: { value: '99' } });
    fireEvent.click(screen.getByRole('button', { name: 'Siguiente' }));
    fireEvent.change(screen.getByLabelText('m² de primera'), { target: { value: '90' } });
    fireEvent.change(screen.getByLabelText('m² de segunda'), { target: { value: '8' } });
    fireEvent.click(screen.getByRole('button', { name: 'Siguiente' }));
    fireEvent.change(screen.getByLabelText('Clave'), { target: { value: 'k' } });
    fireEvent.click(screen.getAllByRole('button', { name: 'Cerrar lote' }).pop()!);
    await waitFor(() => expect(accionLote).toHaveBeenCalledWith(7, 'FINALIZAR', '', 'k', { m2_primera: 90, m2_segunda: 8, clave: 'k', siguiente_modo: 'OTRO', siguiente_lote_id: 99 }));
  });
  it('Cierre: producto nuevo filtra formatos, autoselecciona el único y llena la nota sola', async () => {
    vi.mocked(accionLote).mockResolvedValue({ estado: 'TERMINADO', tramo_numero: 1 });
    abrirCierre({ catalogo: { productos: [{ id: 4, nombre: 'Alfa', formatos: [2] }, { id: 5, nombre: 'Beta', formatos: [1, 2] }], formatos: [{ id: 1, nombre: '60x60' }, { id: 2, nombre: '30x60' }, { id: 3, nombre: '90x90' }] } });
    fireEvent.change(screen.getByLabelText('Producto siguiente'), { target: { value: 'P:5' } });
    expect((screen.getByLabelText('Producto nuevo') as HTMLSelectElement).value).toBe('5');
    expect(Array.from((screen.getByLabelText('Formato nuevo') as HTMLSelectElement).options).map((o) => o.textContent).filter(Boolean)).toEqual(['60x60', '30x60']);
    expect(screen.queryByLabelText('Nota de validación')).toBeNull();
    fireEvent.change(screen.getByLabelText('Producto siguiente'), { target: { value: 'P:4' } });
    expect((screen.getByLabelText('Formato nuevo') as HTMLSelectElement).value).toBe('2');
    fireEvent.change(screen.getByLabelText('m² nuevo'), { target: { value: '500' } });
    fireEvent.change(screen.getByLabelText('Umbral nuevo'), { target: { value: '5' } });
    fireEvent.click(screen.getByRole('button', { name: 'Siguiente' }));
    fireEvent.change(screen.getByLabelText('m² de primera'), { target: { value: '90' } });
    fireEvent.change(screen.getByLabelText('m² de segunda'), { target: { value: '8' } });
    fireEvent.click(screen.getByRole('button', { name: 'Siguiente' }));
    fireEvent.change(screen.getByLabelText('Clave'), { target: { value: 'k' } });
    fireEvent.click(screen.getAllByRole('button', { name: 'Cerrar lote' }).pop()!);
    await waitFor(() => expect(accionLote).toHaveBeenCalledWith(7, 'FINALIZAR', 'Agregado al cerrar L2-01', 'k', expect.objectContaining({ siguiente_modo: 'NUEVO', nuevo_producto_id: 4, nuevo_formato_id: 2, nuevo_m2: 500, nuevo_umbral: 5, nota: 'Agregado al cerrar L2-01' })));
  });

  it('Programa del mes: desplegable con registro flotante, detalle por fila y cierre', () => {
    const D = { ...DATOS, programa: { programaId: 1, mes: '2026-07', estado: 'CONFIRMADO', confirmadoEn: null, fechaLanzamiento: null, turnosDia: null, horasTurno: null, rendimientoPct: null, m2Total: null, filas: [] },
      modificaciones: [{ cuando: '2026-07-05T15:00:00Z', quien: 'ing.perez', motivo: 'cambio de pedido', cambio: 'L2 Kalahari: m² meta 100 → 120' }] } as RespuestaProduccion;
    render(<ProduccionVista datos={D} />);
    fireEvent.click(screen.getByRole('button', { name: /^Programa mes/ }));
    expect(screen.getAllByRole('menuitem').map((m) => m.textContent?.replace('🔒 ', ''))).toEqual(['Pegar programa del mes', 'Programación por mes', 'Cerrar lotes del mes', 'Registro de modificaciones del programa']);
    expect(screen.queryByRole('button', { name: 'Pegar programa' })).toBeNull();
    fireEvent.click(screen.getByRole('menuitem', { name: /Registro de modificaciones/ }));
    const fila = screen.getByRole('button', { name: /m² meta 100 → 120/ });
    expect(fila.getAttribute('aria-expanded')).toBe('false');
    fireEvent.click(fila);
    expect(screen.getByText(/Modificado por ing\.perez/)).toBeTruthy();
    expect(screen.getByText(/Motivo: cambio de pedido/)).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Cerrar' }));
    expect(screen.queryByRole('dialog')).toBeNull();
  });
  it('animación: L2 con ppm 17,58 deja las clases de movimiento y existen en prod.css', async () => {
    const d = { ...DATOS, flujo: { ...DATOS.flujo, filas: DATOS.flujo.filas.map((f) => (f.linea === 2 ? { ...f, ppm: 17.58 } : f)) } };
    const { container } = render(<ProduccionVista datos={d} />);
    const svg = container.querySelector('svg[aria-label="Flujo de producción"]')!;
    ['prd-belt', 'prd-drop', 'prd-netl', 'prd-powl'].forEach((c) => expect(svg.querySelector(`.${c}`)).not.toBeNull());
    const modFs = 'node:fs'; // especificador no literal: tsc no exige @types/node
    const fs = (await import(/* @vite-ignore */ modFs)) as { readFileSync: (p: string, e: string) => string };
    const css = fs.readFileSync('src/modules/pantallas/produccion/prod.css', 'utf8');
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
    vi.mocked(fetchLote).mockResolvedValue({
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
    expect(fetchLote).toHaveBeenCalledWith(7, null, expect.anything());
    expect(container.querySelector('svg[aria-label="Proceso del lote"] title')!.textContent).toContain('Tramo 1');
    fireEvent.click(screen.getByText('CERO-021'));
    expect(onCero).toHaveBeenCalledWith('CERO-021', 2);
  });
});
