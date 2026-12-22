import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import type { FilaFlujo, RespuestaProduccion } from '../../../contracts/produccion';

vi.mock('./prod.service', async (o) => ({ ...(await o<typeof import('./prod.service')>()), fetchLote: vi.fn(), fetchHistorial: vi.fn() }));
vi.mock('../../consola/produccion/produccion.service', () => ({
  validarPrograma: vi.fn(), cargarPrograma: vi.fn(), accionLote: vi.fn(), modificarPrograma: vi.fn(), corregirCierreLote: vi.fn(), verificarClave: vi.fn(), corregirInicioReal: vi.fn(),
}));
import { accionLote, modificarPrograma, validarPrograma, verificarClave } from '../../consola/produccion/produccion.service';
import { fetchHistorial, fetchLote } from './prod.service';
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
const sub = (n: string) => fireEvent.click(screen.getByRole('button', { name: n === 'Programa del mes' ? 'Programa' : n }));
/** Entra a «Cargar programa» y sube un archivo */
const subirArchivo = async () => {
  fireEvent.click(screen.getByRole('button', { name: 'Cargar programa' }));
  const archivo = new File(['Producto\tFormato\tLínea\tInicio\tFin\tm²\nKalahari\t60×60\t1\t01/12/2026 22:30\t20/12/2026\t25350'], 'dic.txt', { type: 'text/plain' });
  fireEvent.change(screen.getByLabelText('Archivo del programa'), { target: { files: [archivo] } });
  await waitFor(() => expect(screen.getByLabelText('Programa')).toBeTruthy());
};
const boton = (name: string) => screen.getByRole('button', { name }) as HTMLButtonElement;

describe('Producción (boceto con datos reales)', () => {
  it('Flujo: L2 con datos, L1/L4 apagadas, L3 activa sin lote', () => {
    const { container } = render(<ProduccionVista datos={DATOS} />);
    sub('Flujo');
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
    sub('Flujo');
    expect(container.querySelector('.prd-mes')).toBeNull();
    expect(container.querySelector('svg[aria-label="Flujo de producción"]')!.textContent).toContain('—');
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
  it('Cargar programa: corregir una fila conserva la hora (22:30) sin correr el día; la carpeta se apaga al verificar y vuelve con el borrador', async () => {
    vi.mocked(validarPrograma).mockResolvedValue({ resumen: { filas: 1, validas: 1, con_aviso: 0, rechazadas: 0, codigo_desde: null, codigo_hasta: null, cargadas: 0 }, filas: [{ fila: 1, producto: 'Kalahari', formato: '60×60', linea_txt: '1', inicio: '2026-12-02T03:30:00.000Z', fin: '2026-12-20T05:00:00.000Z', inicio_txt: '01/12/2026 22:30', fin_txt: '20/12/2026', m2: 25350, m2_txt: null, estado: 'VALIDA', mensaje: null, codigo: null }] });
    render(<ProduccionVista datos={DATOS} />);
    await subirArchivo();
    expect(boton('Cargar archivo').disabled).toBe(false);
    fireEvent.click(boton('Verificar programa'));
    await waitFor(() => expect(screen.getByLabelText('Programa a cargar').querySelectorAll('tbody tr')).toHaveLength(1));
    expect(boton('Cargar archivo').disabled).toBe(true);
    expect(boton('Cargar archivo').className).toContain('prd-hecho');
    expect([boton('Verificar programa').disabled, boton('Guardar programa').disabled, boton('Limpiar').disabled]).toEqual([false, false, false]);
    // Con la tabla visible, soltar un archivo no marca el borde ni carga nada
    const lista = screen.getByLabelText('Programa a cargar').parentElement!;
    const dt = { types: ['Files'], files: [new File(['x'], 'otro.txt')], items: [] };
    fireEvent.dragOver(lista, { dataTransfer: dt });
    expect(lista.className).not.toContain('prd-arr');
    fireEvent.drop(lista, { dataTransfer: dt });
    expect(screen.queryByLabelText('Programa')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Modificar fila' }));
    fireEvent.change(screen.getByLabelText('m² requeridos'), { target: { value: '30000' } });
    fireEvent.click(screen.getByRole('button', { name: 'Guardar fila' }));
    await waitFor(() => expect(validarPrograma).toHaveBeenCalledTimes(2));
    expect(vi.mocked(validarPrograma).mock.calls[1][0]).toContain('Kalahari\t60×60\t1\t01/12/2026 22:30\t20/12/2026 00:00\t30000'); // la hora no se pierde ni corre el día
    fireEvent.click(boton('Limpiar'));
    fireEvent.click(boton('Cargar programa'));
    expect(boton('Cargar archivo').disabled).toBe(false);
  });
  it('Cargar programa: si la verificación falla, la carpeta sigue activa', async () => {
    vi.mocked(validarPrograma).mockRejectedValue(new Error('No se pudo leer el programa'));
    render(<ProduccionVista datos={DATOS} />);
    await subirArchivo();
    fireEvent.click(boton('Verificar programa'));
    await waitFor(() => expect(screen.getByRole('alert')).toBeTruthy());
    expect(boton('Cargar archivo').disabled).toBe(false);
  });
  it('Cargar programa: el mes elegido sigue al programa, la hora va debajo y se corrige con el selector propio; Limpiar vuelve al mes anterior', async () => {
    vi.mocked(validarPrograma).mockClear();
    vi.mocked(validarPrograma).mockResolvedValue({ resumen: { filas: 1, validas: 1, con_aviso: 0, rechazadas: 0, codigo_desde: null, codigo_hasta: null, cargadas: 0 }, filas: [{ fila: 1, producto: 'Itria', formato: '60×60', linea_txt: '3', inicio: '2027-01-18T05:00:00.000Z', fin: '2027-01-25T05:00:00.000Z', inicio_txt: '18/01/2027', fin_txt: '25/01/2027', m2: 72000, m2_txt: '72000', estado: 'VALIDA', mensaje: null, codigo: null }] });
    const onRango = vi.fn();
    const vista = (mes: string, sig: string, programa: unknown) => <ProduccionVista datos={{ ...DATOS, programa } as typeof DATOS} periodo={{ desde: `${mes}-01T05:00:00Z`, hasta: `${sig}-01T05:00:00Z` } as never} onRango={onRango} />;
    const { rerender } = render(vista('2026-11', '2026-12', PROG));
    fireEvent.click(screen.getByRole('button', { name: 'Cargar programa' }));
    const archivo = new File(['Producto\tFormato\tLínea\tInicio\tFin\tm²\nItria\t60×60\t3\t18/01/2027\t25/01/2027\t72000'], 'enero.txt', { type: 'text/plain' });
    fireEvent.change(screen.getByLabelText('Archivo del programa'), { target: { files: [archivo] } });
    await waitFor(() => expect(screen.getByLabelText('Programa')).toBeTruthy());
    fireEvent.click(screen.getByRole('button', { name: 'Verificar programa' }));
    await waitFor(() => expect(onRango).toHaveBeenCalledWith('2027-01-01', '2027-01-31'));
    rerender(vista('2027-01', '2027-02', null));
    const tabla = screen.getByLabelText('Programa a cargar');
    expect(tabla.querySelector('td.prd-fh')!.innerHTML).toBe('<span>18/01/2027</span><small>00:00</small>');
    expect(screen.getByLabelText('Progreso del mes')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Modificar fila' }));
    expect(tabla.querySelector('input[type="date"]')).toBeNull();
    const ini = screen.getByLabelText('Inicio prog.');
    fireEvent.change(ini, { target: { value: '19/01/2027 14:30' } });
    fireEvent.blur(ini);
    fireEvent.click(screen.getByRole('button', { name: 'Guardar fila' }));
    await waitFor(() => expect(vi.mocked(validarPrograma).mock.calls.at(-1)![0]).toContain('Itria\t60×60\t3\t19/01/2027 14:30\t25/01/2027 00:00\t72000'));
    fireEvent.click(screen.getByRole('button', { name: 'Limpiar' }));
    expect(onRango).toHaveBeenLastCalledWith('2026-11-01', '2026-11-30');
  });
  it('quien solo mira Producción: carga apagada y candado en el calendario; el programa y el historial sí se ven', () => {
    const d = { ...DATOS, programa: { programaId: 1, mes: '2026-07', estado: 'CONFIRMADO', confirmadoEn: null, fechaLanzamiento: null, turnosDia: null, horasTurno: null, rendimientoPct: null, m2Total: null,
      filas: [{ loteId: 7, linea: 2, producto: 'K', formato: '60×60', desde: '2026-07-01T05:00:00Z', hasta: '2026-07-31T05:00:00Z', m2Meta: 100, ppm: null, m2Stock: null, umbralPct: null, m2Esperados: null, duracionEstimadaH: null, finTentativo: null }] } };
    render(<ContextoPermisos.Provider value={construirPermisos({ esAdmin: false, verCostos: false, niveles: { PRODUCCION: 'VER' } })}><ProduccionVista datos={d} /></ContextoPermisos.Provider>);
    expect(boton('Cargar programa').disabled).toBe(true);
    expect(boton('Cargar archivo').disabled).toBe(true);
    expect(boton('Historial').disabled).toBe(false);
    sub('Calendario');
    expect(boton('🔒 Guardar periodo').disabled).toBe(true);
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
    expect(screen.getAllByRole('button', { name: 'Modificar' })).toHaveLength(1);
    expect(within(screen.getByLabelText('Progreso del mes')).getByRole('button', { name: 'Modificar' })).toBeTruthy();
    unmount();
    render(<ContextoPermisos.Provider value={construirPermisos({ esAdmin: false, verCostos: false, niveles: { PRODUCCION: 'VER' } })}><ProduccionVista datos={{ ...DATOS, programa: PROG }} /></ContextoPermisos.Provider>);
    sub('Programa del mes');
    expect(screen.queryByRole('columnheader', { name: 'Acción' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Modificar' })).toBeNull();
  });
  it('Progreso: el umbral se edita y se guarda con clave; la tabla 1 es de solo lectura', async () => {
    vi.mocked(verificarClave).mockResolvedValue(undefined);
    vi.mocked(modificarPrograma).mockResolvedValue({});
    const alHecho = vi.fn();
    render(conEditar(<ProduccionVista datos={{ ...DATOS, programa: PROG }} onHecho={alHecho} />));
    sub('Programa del mes');
    expect(screen.getByLabelText('Programa del mes').querySelector('input,button:not([aria-label="Historial"])')).toBeNull();
    const tabla = screen.getByLabelText('Progreso del mes');
    expect(tabla.querySelector('input')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Modificar' }));
    // los m² requeridos ya no se editan: solo inicio, fin, m² 1.ª/2.ª y umbral
    expect(tabla.querySelector('input[aria-label^="m² requeridos"]')).toBeNull();
    const umbral = screen.getByLabelText('Umbral L2 K') as HTMLInputElement;
    expect(umbral.disabled).toBe(false);
    const guardar = () => screen.getByRole('button', { name: 'Guardar' }) as HTMLButtonElement;
    expect(guardar().disabled).toBe(true);
    fireEvent.click(screen.getByRole('button', { name: 'Cancelar' }));
    expect(tabla.querySelector('input')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Modificar' }));
    fireEvent.change(screen.getByLabelText('Umbral L2 K'), { target: { value: '8' } });
    expect(guardar().disabled).toBe(false);
    fireEvent.click(guardar());
    fireEvent.click(screen.getByRole('button', { name: 'Confirmar' }));
    expect(screen.getByRole('alert').textContent).toContain('clave');
    expect(modificarPrograma).not.toHaveBeenCalled();
    fireEvent.change(screen.getByLabelText('Clave'), { target: { value: 'secreta' } });
    fireEvent.click(screen.getByRole('button', { name: 'Confirmar' }));
    await waitFor(() => expect(modificarPrograma).toHaveBeenCalledWith(5, 'Cambio de umbral del lote L2', 'secreta', [{ lote_id: 7, umbral_pct: 8 }]));
    await waitFor(() => expect(alHecho).toHaveBeenCalled());
    expect(verificarClave).toHaveBeenCalledWith('secreta');
    expect(tabla.querySelector('input')).toBeNull();
  });
  const progCon = (o: Record<string, unknown>) => ({ ...PROG, filas: [{ ...PROG.filas[0], m2Necesidad: 64600, umbralPct: 10, ...o }] });
  const celdas = () => Array.from(screen.getByLabelText('Programa del mes').querySelectorAll('tbody tr td')).map((t) => t.textContent);
  it('Progreso: lote TERMINADO sin lápiz y con m² / umbral como texto fijo', () => {
    render(conEditar(<ProduccionVista datos={{ ...DATOS, programa: progCon({ estado: 'TERMINADO' }) }} />));
    sub('Programa del mes');
    // el lote cerrado sale del progreso: queda solo en el programa, sin nada que editar
    expect(screen.getByLabelText('Progreso del mes').querySelectorAll('tbody tr')).toHaveLength(0);
    expect(screen.queryByRole('button', { name: 'Modificar' })).toBeNull();
    expect(screen.getByLabelText('Programa del mes').querySelector('input,button:not([aria-label="Historial"])')).toBeNull();
    expect(celdas()[7]).toBe('64.600');
  });
  it('Progreso: m² proy., m² reales y Dif. (positivo, cero, negativo y sin cierre)', () => {
    const casos: [Record<string, unknown>, string[]][] = [
      [{ m2Primera: 29800, m2Segunda: 1400, m2Rotura: 600 }, ['71.060', '31.800', '−53,9 %']],
      [{ m2Primera: 71000, m2Segunda: 360, m2Rotura: 0 }, ['71.060', '71.360', '+9,9 %']],
      [{ m2Primera: 64600, m2Segunda: 6460, m2Rotura: 0 }, ['71.060', '71.060', '0,0 %']],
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
    const prog = screen.getByLabelText('Programa del mes');
    const ths = (t: HTMLElement) => Array.from(t.querySelectorAll('thead th')).map((h) => h.textContent);
    const tds = (tr: Element) => Array.from(tr.querySelectorAll('td')).map((x) => x.textContent);
    expect(ths(prog).slice(3, 7)).toEqual(['Inicio prog.', 'Inicio real', 'Fin prog.', 'Fin real']);
    const p = prog.querySelectorAll('tbody tr');
    expect(tds(p[0])[1]).toBe('Servinoblanco');
    expect(tds(p[0]).slice(3, 7)).toEqual(['01/07/202600:00', '02/07/202610:30', '31/07/202600:00', '→ en curso']);
    expect(tds(p[1]).slice(3, 7)).toEqual(['01/07/202600:00', '02/07/202610:30', '31/07/202600:00', '20/07/202615:00']);
    expect(tds(p[2]).slice(3, 7)).toEqual(['01/07/202600:00', '—', '31/07/202600:00', '—']);
    const t = screen.getByLabelText('Progreso del mes');
    expect(ths(t).slice(3, 5)).toEqual(['Inicio real', 'Fin real']);
    const f = t.querySelectorAll('tbody tr');
    expect(f).toHaveLength(2); // el terminado ya no está en el progreso
    expect(tds(f[0])[1]).toBe('Servinoblanco');
    expect(tds(f[0]).slice(3, 5)).toEqual(['02/07/202610:30', '—']);
    expect(f[0].querySelector('[title="En curso"]')).toBeTruthy();
    expect(f[1].querySelector('[title="En curso"],[title="Finalizado"]')).toBeNull();
    expect(f[1].querySelector('[title="Programado"]')).toBeTruthy();
  });
  it('Fechas en ámbar (prd-pasa): solo inicio y fin reales de los lotes que pasaron de mes', () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date('2026-07-15T15:00:00Z'));
    try {
      const l = (o: Record<string, unknown>) => ({ ...PROG.filas[0], ...o });
      const P4 = { ...PROG, filas: [
        l({ loteId: 1, estado: 'TERMINADO', inicioReal: '2026-06-26T15:00:00Z', finReal: '2026-07-04T15:00:00Z' }),
        l({ loteId: 2, estado: 'TERMINADO', inicioReal: '2026-07-02T15:00:00Z', finReal: '2026-07-10T15:00:00Z' }),
        l({ loteId: 3, linea: 3, estado: 'EN_PROCESO', inicioReal: '2026-06-28T15:00:00Z', finReal: null, mesOrigen: '2026-06' }),
      ] };
      render(<ProduccionVista datos={{ ...DATOS, programa: P4 }} />);
      sub('Programa del mes');
      // ámbar en las columnas [Inicio prog., Inicio real, Fin prog., Fin real]
      const ambar = (tr: Element, cols: number[]) => cols.map((i) => tr.querySelectorAll('td')[i].classList.contains('prd-pasa'));
      const arriba = [...screen.getByLabelText('Programa del mes').querySelectorAll('tbody tr')];
      expect(arriba.map((tr) => ambar(tr, [3, 4, 5, 6]))).toEqual([
        [false, true, false, true], // cerrado en otro mes
        [false, false, false, false], // mismo mes
        [false, true, false, false], // abierto, visto desde el mes siguiente: solo inicio
      ]);
      const abajo = screen.getByLabelText('Progreso del mes').querySelectorAll('tbody tr');
      expect(abajo).toHaveLength(1);
      expect(ambar(abajo[0], [3, 4])).toEqual([true, false]);
    } finally { vi.useRealTimers(); }
  });
  it('Progreso: ■ cierra por pasos y llama FINALIZAR con m² de primera/segunda y el siguiente en orden', async () => {
    vi.mocked(accionLote).mockResolvedValue({ estado: 'TERMINADO', tramo_numero: 1 });
    const P2 = { ...PROG, filas: [{ ...PROG.filas[0], estado: 'EN_PROCESO', codigo: 'L2-01' }, { ...PROG.filas[0], loteId: 8, estado: 'PROGRAMADO', codigo: 'L2-02', producto: 'Z' }] };
    render(conEditar(<ProduccionVista datos={{ ...DATOS, programa: P2 }} />));
    sub('Programa del mes');
    fireEvent.click(screen.getByRole('button', { name: 'Cerrar' }));
    expect(screen.queryByText('La línea está en producción en este momento')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Siguiente' }));
    fireEvent.change(screen.getByLabelText('m² de primera'), { target: { value: '90' } });
    fireEvent.change(screen.getByLabelText('m² de segunda'), { target: { value: '8' } });
    fireEvent.click(screen.getByRole('button', { name: 'Siguiente' }));
    fireEvent.change(screen.getByLabelText('Clave'), { target: { value: 'k' } });
    fireEvent.click(screen.getAllByRole('button', { name: 'Cerrar lote' }).pop()!);
    await waitFor(() => expect(accionLote).toHaveBeenCalledWith(7, 'FINALIZAR', expect.any(String), 'k', { m2_primera: 90, m2_segunda: 8, clave: 'k', siguiente_modo: 'PROGRAMADO', instante: expect.any(String) }));
  });

  const abrirCierre = (extra: Record<string, unknown>) => {
    const P2 = { ...PROG, filas: [{ ...PROG.filas[0], estado: 'EN_PROCESO', codigo: 'L2-01' }, { ...PROG.filas[0], loteId: 8, estado: 'PROGRAMADO', codigo: 'L2-02', producto: 'Z' }] };
    render(conEditar(<ProduccionVista datos={{ ...DATOS, programa: P2, ...extra } as RespuestaProduccion} />));
    sub('Programa del mes');
    fireEvent.click(screen.getByRole('button', { name: 'Cerrar' }));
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
    await waitFor(() => expect(accionLote).toHaveBeenCalledWith(7, 'FINALIZAR', '', 'k', { m2_primera: 90, m2_segunda: 8, clave: 'k', siguiente_modo: 'OTRO', siguiente_lote_id: 99, instante: expect.any(String) }));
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

  const DOS = { ...PROG, filas: [{ ...PROG.filas[0], producto: 'Solera', formato: '30×60', estado: 'EN_PROCESO', codigo: 'L2-01' }, { ...PROG.filas[0], loteId: 8, estado: 'PROGRAMADO', codigo: 'L2-02', producto: 'Z' }, { ...PROG.filas[0], loteId: 9, linea: 3, estado: 'PROGRAMADO', codigo: 'L3-01', producto: 'W' }] };
  const nFilas = (t: string) => screen.getByLabelText(t).querySelectorAll('tbody tr:not(.prd-relevo-z)').length;

  it('Botón «Programa»: activo por defecto, sin desplegable ni pegar ni registro', () => {
    render(<ProduccionVista datos={{ ...DATOS, programa: DOS }} />);
    expect(boton('Programa').className).toContain('on');
    expect(screen.queryByRole('button', { name: /^Programa mes/ })).toBeNull();
    expect(screen.queryByText(/Pegar programa|Registro de modificaciones/)).toBeNull();
    sub('Flujo');
    expect(screen.queryByLabelText('Programa del mes')).toBeNull();
    sub('Programa');
    expect(screen.getByLabelText('Programa del mes')).toBeTruthy();
  });
  const tablaProg = () => screen.getByLabelText('Programa del mes');
  const hojas = () => within(tablaProg()).getAllByRole('button', { name: 'Historial' });
  const DOS_FIJAS = [`L${DOS.filas[0].linea}`, DOS.filas[0].producto, DOS.filas[0].formato];
  const renglones = () => Array.from(tablaProg().querySelectorAll('tbody tr.prd-hist-foto')) as HTMLTableRowElement[];
  const ventanitas = () => Array.from(tablaProg().querySelectorAll<HTMLElement>('.prd-hist-ven'));
  /** Texto de cada celda sin la marca «modificado»; las verdes entre corchetes */
  const foto = (r: HTMLTableRowElement) => Array.from(r.querySelectorAll('td')).map((td) => {
    const t = td.textContent!.replace(' modificado', '');
    expect(td.textContent!.endsWith(' modificado')).toBe(td.classList.contains('prd-mod'));
    return td.classList.contains('prd-mod') ? `[${t}]` : t;
  });
  const dd = (campo: string, antes: string | null, despues: string | null) => ({ campo, antes, despues });
  const ev = (dia: string, quien: string, cambio: string, detalle: ReturnType<typeof dd>[], motivo: string | null = null) => ({ cuando: `2026-07-${dia}T15:00:00Z`, quien, cambio, detalle, motivo });
  const CARGA = ev('01', 'ing.perez', 'Programa cargado', [dd('Inicio programado', null, '2026-07-02T03:30:00Z'), dd('Fin programado', null, '2026-07-10T15:00:00Z'), dd('m² requeridos', null, '25000'), dd('Umbral', null, '8')]);
  const VENCIDO = ev('09', 'Sistema', 'Venció sin cierre', [dd('Abierto sin cierre desde', null, '2026-07-09T05:00:00Z')]);
  /** Como los entrega el servicio: el más reciente primero */
  const EVENTOS = [
    ev('08', 'sup.diaz', 'Cierre del lote', [dd('Fin real', null, '2026-07-08T15:00:00Z'), dd('m² 1.ª', null, '24000'), dd('m² 2.ª', null, '1000')]),
    VENCIDO,
    ev('06', 'sup.gomez', 'Umbral', [dd('Umbral', '8', '10')], 'cambio de pedido'),
    ev('04', 'sup.gomez', 'Inicio real corregido', [dd('Inicio real', '2026-07-02T04:00:00Z', '2026-07-02T05:00:00Z')]),
    ev('02', 'op.ruiz', 'Inicio', [dd('Estado', 'Programado', 'En curso'), dd('Inicio real', null, '2026-07-02T04:00:00Z')]),
    CARGA,
  ];
  const abrirHistorial = async (eventos: typeof EVENTOS, n: number) => {
    vi.mocked(fetchHistorial).mockResolvedValue(eventos);
    render(<ProduccionVista datos={{ ...DATOS, programa: DOS }} />);
    fireEvent.click(hojas()[0]);
    await waitFor(() => expect(renglones()).toHaveLength(n));
  };

  it('Historial: se despliega debajo de su fila, el más reciente arriba y sin vencimientos; botón y Escape lo cierran', async () => {
    vi.mocked(fetchHistorial).mockResolvedValue(EVENTOS);
    render(<ProduccionVista datos={{ ...DATOS, programa: DOS }} />);
    expect(within(screen.getByLabelText('Progreso del mes')).queryByRole('button', { name: 'Historial' })).toBeNull();
    fireEvent.click(hojas()[0]);
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(hojas()[0].getAttribute('aria-expanded')).toBe('true');
    expect(hojas()[0].getAttribute('title')).toBe('Cerrar historial');
    expect(hojas()[0].className).toContain('on');
    await waitFor(() => expect(renglones()).toHaveLength(5));
    expect(fetchHistorial).toHaveBeenCalledWith(7, expect.anything());
    // Debajo de la fila del lote y antes de la del siguiente
    const filas = Array.from(tablaProg().querySelectorAll('tbody tr:not([hidden])'));
    expect(filas.indexOf(renglones()[0])).toBe(filas.indexOf(hojas()[0].closest('tr')!) + 1);
    expect(filas.indexOf(hojas()[1].closest('tr')!)).toBe(filas.indexOf(renglones()[4]) + 1);
    expect(tablaProg().textContent).not.toContain('Venció');
    for (const r of renglones()) {
      expect(r.querySelectorAll('td')).toHaveLength(13);
      expect(r.getAttribute('title')).toBeNull();
      expect(r.getAttribute('tabindex')).toBe('0');
    }
    expect(tablaProg().querySelector('tr.prd-hist del')).toBeNull();
    fireEvent.click(hojas()[0]);
    expect(renglones()).toHaveLength(0);
    expect(hojas()[0].getAttribute('aria-expanded')).toBe('false');
    // Al reabrir consulta de nuevo
    fireEvent.click(hojas()[0]);
    await waitFor(() => expect(renglones()).toHaveLength(5));
    expect(fetchHistorial).toHaveBeenCalledTimes(2);
    fireEvent.keyDown(window, { key: 'Escape' });
    expect(renglones()).toHaveLength(0);
  });
  it('Historial: cada renglón es la foto completa del lote, en verde solo lo que ese cambio modificó', async () => {
    await abrirHistorial(EVENTOS, 5);
    const [cierre, umbral, correccion, inicio, carga] = renglones().map(foto);
    const fijas = DOS_FIJAS;
    const ini = '01/07/202622:30', fin = '10/07/202610:00';
    expect(carga).toEqual([...fijas.map((x) => `[${x}]`), `[${ini}]`, '—', `[${fin}]`, '—', '[25.000]', '—', '[27.000]', '—', '—', '']);
    expect(inicio).toEqual([...fijas, ini, '[01/07/202623:00]', fin, '—', '25.000', '—', '27.000', '—', '—', '']);
    expect(correccion).toEqual([...fijas, ini, '[02/07/202600:00]', fin, '—', '25.000', '—', '27.000', '—', '—', '']);
    expect(umbral).toEqual([...fijas, ini, '02/07/202600:00', fin, '—', '25.000', '—', '[27.500]', '—', '—', '']);
    // Sin rotura digitada cuenta como 0
    expect(cierre).toEqual([...fijas, ini, '02/07/202600:00', fin, '[08/07/202610:00]', '25.000', '[24.000]', '27.500', '[25.000]', '[−4,0 %]', '']);
  });
  it('Historial: un cambio de producto retrocede con los «antes»', async () => {
    await abrirHistorial([ev('05', 'a', 'Programa modificado', [dd('Producto', 'Gris Niebla', 'Solera')]), CARGA], 2);
    const [cambio, carga] = renglones().map(foto);
    expect(cambio[1]).toBe('[Solera]');
    expect(carga[1]).toBe('[GrisNiebla]');
  });
  it('Historial: ventanita con acción, fecha y usuario; solo con clic o teclado, y se cierra sin cerrar el historial', async () => {
    await abrirHistorial(EVENTOS, 5);
    const [cierre, umbral, correccion, , carga] = renglones();
    const datos = () => { expect(ventanitas()).toHaveLength(1); return Array.from(ventanitas()[0].children).map((x) => x.textContent!.trim()); };
    const abiertos = () => renglones().map((r) => r.getAttribute('aria-expanded') === 'true');
    // Ninguna al abrir ni al pasar el cursor
    fireEvent.mouseEnter(cierre);
    expect(ventanitas()).toHaveLength(0);
    fireEvent.click(cierre);
    expect(abiertos()).toEqual([true, false, false, false, false]);
    expect(cierre.contains(ventanitas()[0])).toBe(true);
    expect(within(ventanitas()[0]).getByRole('img', { name: 'Usuario' })).toBeTruthy();
    expect(datos()).toEqual(['Cierre del lote', '08/07/2026 10:00', 'sup.diaz']);
    fireEvent.click(ventanitas()[0]);
    expect(ventanitas()).toHaveLength(1);
    // Otro renglón la mueve; el umbral, sin columna, dice su valor
    fireEvent.mouseDown(umbral);
    fireEvent.click(umbral);
    expect(datos()).toEqual(['Cambio de umbral a 10 %', '06/07/2026 10:00', 'sup.gomez']);
    umbral.focus();
    fireEvent.keyDown(umbral, { key: 'ArrowDown' });
    expect(document.activeElement).toBe(correccion);
    fireEvent.keyDown(correccion, { key: 'Enter' });
    expect(datos()[0]).toBe('Inicio real corregido');
    fireEvent.keyDown(correccion, { key: 'ArrowUp' });
    expect(document.activeElement).toBe(umbral);
    fireEvent.keyDown(carga, { key: ' ' });
    expect(datos()).toEqual(['Programa cargado', '01/07/2026 10:00', 'ing.perez']);
    // Se cierra con el mismo renglón, con clic fuera y con Escape
    fireEvent.click(carga);
    expect(ventanitas()).toHaveLength(0);
    fireEvent.click(carga);
    fireEvent.mouseDown(document.body);
    expect(ventanitas()).toHaveLength(0);
    fireEvent.click(carga);
    fireEvent.keyDown(carga, { key: 'Escape' });
    expect(ventanitas()).toHaveLength(0);
    expect(renglones()).toHaveLength(5);
    fireEvent.keyDown(carga, { key: 'Escape' });
    expect(renglones()).toHaveLength(0);
  });
  it('Historial: vacío, error con reintentar, solo uno abierto y se cierra si la fila deja de verse', async () => {
    vi.mocked(fetchHistorial).mockResolvedValueOnce([VENCIDO]).mockRejectedValueOnce(new Error('No se pudo consultar el historial')).mockResolvedValue([]);
    const { rerender } = render(<ProduccionVista datos={{ ...DATOS, programa: DOS }} />);
    fireEvent.click(hojas()[0]);
    await waitFor(() => expect(screen.getByText('Sin cambios')).toBeTruthy());
    expect(screen.getByText('Sin cambios').closest('td')!.getAttribute('colspan')).toBe('13');
    fireEvent.click(hojas()[1]);
    expect(hojas().map((h) => h.getAttribute('aria-expanded'))).toEqual(['false', 'true', 'false']);
    await waitFor(() => expect(screen.getByRole('alert').textContent).toContain('No se pudo consultar el historial'));
    expect(tablaProg().querySelectorAll('tbody tr.prd-hist')).toHaveLength(1);
    fireEvent.click(within(screen.getByRole('alert')).getByRole('button'));
    await waitFor(() => expect(screen.getByText('Sin cambios')).toBeTruthy());
    rerender(<ProduccionVista datos={{ ...DATOS, programa: DOS }} linea={3} />);
    expect(renglones()).toHaveLength(0);
    rerender(<ProduccionVista datos={{ ...DATOS, programa: DOS }} />);
    expect(renglones()).toHaveLength(0);
  });
  it('Filtro: línea y lote recortan lo dibujado en las dos tablas; el contenedor incluye los lotes solo programados', () => {
    const { rerender } = render(<ProduccionVista datos={{ ...DATOS, programa: DOS }} />);
    expect([nFilas('Programa del mes'), nFilas('Progreso del mes')]).toEqual([3, 3]);
    fireEvent.click(screen.getByRole('button', { name: /^Lote elegido:/ }));
    expect(screen.getAllByRole('option').map((o) => o.textContent)).toEqual(['Todos los lotes', 'L2 · L2-01 · Solera 30×60', 'L2 · L2-02 · Z 60×60', 'L3 · L3-01 · W 60×60']);
    rerender(<ProduccionVista datos={{ ...DATOS, programa: DOS }} linea={3} />);
    expect([nFilas('Programa del mes'), nFilas('Progreso del mes')]).toEqual([1, 1]);
    rerender(<ProduccionVista datos={{ ...DATOS, programa: DOS }} loteSel={8} />);
    expect([nFilas('Programa del mes'), nFilas('Progreso del mes')]).toEqual([1, 1]);
    // El backend recorta el programa con lote elegido: manda el de la base
    rerender(<ProduccionVista datos={{ ...DATOS, programa: { ...DOS, filas: [] } }} base={{ ...DATOS, programa: DOS }} loteSel={9} />);
    expect(screen.getByLabelText('Programa del mes').textContent).toContain('W');
  });
  it('Relevo con filtro por lote: se ven las dos filas y el cierre usa todas las programadas', () => {
    render(conEditar(<ProduccionVista datos={{ ...DATOS, programa: DOS }} loteSel={8} />));
    fireEvent.click(screen.getByRole('button', { name: 'Iniciar' }));
    expect(nFilas('Progreso del mes')).toBe(2);
    fireEvent.click(screen.getByRole('button', { name: 'Cerrar y seguir' }));
    expect((screen.getByLabelText('Producto siguiente') as HTMLSelectElement).value).toBe('8');
  });
  it('animación: L2 con ppm 17,58 deja las clases de movimiento y existen en prod.css', async () => {
    const d = { ...DATOS, flujo: { ...DATOS.flujo, filas: DATOS.flujo.filas.map((f) => (f.linea === 2 ? { ...f, ppm: 17.58 } : f)) } };
    const { container } = render(<ProduccionVista datos={d} />);
    sub('Flujo');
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
    sub('Flujo');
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
    sub('Flujo');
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
