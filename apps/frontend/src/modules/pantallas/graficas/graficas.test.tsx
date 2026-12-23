import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import type { ObjetosGraficas, SeriesGraficas, VistaGuardada } from '../../../contracts/graficas';
import { construirPermisos, ContextoPermisos } from '../../auth/permisos';
import { GraficasConsola, GraficasCol, GraficasProvider } from '../GraficasConsola';
import { SeleccionProvider, SIN_SELECCION } from '../seleccion';
import { gCSV, gT, construirSeries, gCorr } from './graficasSvg';

vi.mock('./graficas.service', () => ({ fetchObjetos: vi.fn(), fetchSeries: vi.fn(), fetchVistas: vi.fn(), guardarVista: vi.fn(), borrarVista: vi.fn() }));
import { borrarVista, fetchObjetos, fetchSeries, fetchVistas, guardarVista } from './graficas.service';

const OBJ: ObjetosGraficas = {
  mes: { desde: '2026-07-01', hasta: '2026-07-31' },
  objetos: {
    C: [{ codigo: 'CERO-021', linea: 2 }, { codigo: 'CERO-022', linea: 2 }],
    K: [{ codigo: 'L2-C01', linea: 2 }],
    L: [{ codigo: 'Línea 2', linea: 2 }],
    P: [{ codigo: 'Planta Cúcuta', linea: null }],
    T: [{ codigo: 'L2-T01', linea: 2 }],
  },
};
// 01/07 00:00 Colombia = 05:00Z
const SER: SeriesGraficas = {
  amb: 'C', obj: 'CERO-021', agr: 'h', desde: '2026-07-01T05:00:00Z', hasta: '2026-07-01T09:00:00Z', nota: null, noAplican: [],
  puntos: [
    { t: '2026-07-01T05:00:00Z', v: { corr: 3, temp: 40 } },
    { t: '2026-07-01T06:00:00Z', v: { corr: 5, temp: null } },
    { t: '2026-07-01T07:00:00Z', v: { corr: null, temp: null } },
    { t: '2026-07-01T08:00:00Z', v: { corr: 7, temp: 52 } },
  ],
  bandas: { lotes: [], paros: [{ inicio: '2026-07-01T06:00:00Z', fin: '2026-07-01T07:00:00Z', texto: 'Paro · ATASCAMIENTO' }], cortes: [{ inicio: '2026-07-01T08:00:00Z', fin: null, texto: 'Corte de energía · planta' }] },
};
const VISTA: VistaGuardada = { id: 5, nombre: 'Mi vista', j: { v: ['corr', 'temp'], amb: 'C', obj: 'CERO-021', agr: 'h', doble: true, eje: { corr: 'I', temp: 'D' } }, desde: '2026-07-02', hasta: '2026-07-03', creada: '2026-07-04T15:00:00Z' };

function montar(cero: string | null = null, edita = true) {
  return render(
    <ContextoPermisos.Provider value={construirPermisos({ esAdmin: false, verCostos: true, niveles: { GRAFICAS: edita ? 'EDITAR' : 'VER' } })}>
    <SeleccionProvider inicial={{ ...SIN_SELECCION, cero }}>
      <GraficasProvider activo>
        <GraficasCol />
        <GraficasConsola />
      </GraficasProvider>
    </SeleccionProvider>
    </ContextoPermisos.Provider>,
  );
}
const esperar = async () => { await waitFor(() => expect(document.querySelector('#gSvg')).not.toBeNull()); };

beforeEach(() => {
  vi.mocked(fetchObjetos).mockResolvedValue(OBJ);
  vi.mocked(fetchSeries).mockResolvedValue(SER);
  vi.mocked(fetchVistas).mockResolvedValue([]);
});
afterEach(() => { cleanup(); vi.clearAllMocks(); });

describe('Gráficas (boceto con datos reales)', () => {
  it('render: pide el mes con datos, primer CERO, corr+temp en hora, dibuja línea, bandas y chip de variables', async () => {
    montar();
    await esperar();
    expect(vi.mocked(fetchSeries)).toHaveBeenCalledWith(expect.objectContaining({ amb: 'C', obj: 'CERO-021', vars: ['corr', 'temp'], desde: '2026-07-01', hasta: '2026-07-31', agr: 'h' }), expect.anything());
    const d = document.querySelector<HTMLInputElement>('#gDesde')!;
    expect(d.value).toBe('01/07/2026');
    expect(document.querySelector<HTMLInputElement>('#gHasta')!.value).toBe('31/07/2026');
    expect(document.querySelectorAll('.gchip')).toHaveLength(2);
    expect(document.querySelector('.gparo')).not.toBeNull();
    expect(document.querySelector('.gcorte')).not.toBeNull();
    expect(document.body.textContent).toContain('Solo el mes en curso (01/07 → 31/07');
    expect(screen.getByTestId('graf-catalogo').textContent).toContain('Variables · 2 de 2–4');
  });

  it('null → hueco en la línea, «—» en el hover y en la tabla; puntos cuenta solo los que tienen dato', async () => {
    montar();
    await esperar();
    const tit = [...document.querySelectorAll('.ghov title')].map((t) => t.textContent);
    expect(tit[1]).toContain('Temperatura del motor: — °C');
    expect(tit[2]).toContain('Corriente: — A');
    const paths = [...document.querySelectorAll('#gSvg path[stroke-width="1.8"]')].map((p) => p.getAttribute('d')!);
    expect(paths[0].match(/M/g)).toHaveLength(2); // corriente: hueco en el tercer punto
    expect(paths[1].match(/M/g)).toHaveLength(2); // temp: hueco 2–3
    const filas = document.querySelectorAll('tbody tr');
    expect(filas[0].textContent).toContain('Corriente');
    expect(filas[0].querySelectorAll('td')[6].textContent).toBe('3');
    expect(filas[1].querySelectorAll('td')[6].textContent).toBe('2');
  });

  it('variable sin ningún dato → «—» en mín, prom y máx', async () => {
    vi.mocked(fetchSeries).mockResolvedValue({ ...SER, puntos: SER.puntos.map((p) => ({ ...p, v: { corr: 3, temp: null } })) });
    montar();
    await esperar();
    const td = document.querySelectorAll('tbody tr')[1].querySelectorAll('td');
    expect([td[2].textContent, td[3].textContent, td[4].textContent, td[6].textContent]).toEqual(['—', '—', '—', '0']);
  });

  it('CERO elegido en el árbol es el objeto inicial', async () => {
    montar('CERO-022');
    await esperar();
    expect(vi.mocked(fetchSeries).mock.calls[0][0].obj).toBe('CERO-022');
  });

  it('cambio de ámbito: pide el primer objeto del ámbito; la lista de objetos sale de /objetos', async () => {
    montar();
    await esperar();
    fireEvent.click(screen.getByText('Línea'));
    await waitFor(() => expect(vi.mocked(fetchSeries).mock.calls.some((c) => c[0].amb === 'L' && c[0].obj === 'Línea 2')).toBe(true));
    expect((document.querySelector('#gObj') as HTMLSelectElement).value).toBe('Línea 2');
    expect(screen.getByText('Lotes').hasAttribute('disabled')).toBe(false);
    fireEvent.click(screen.getByText('Caja'));
    await waitFor(() => expect(vi.mocked(fetchSeries).mock.calls.some((c) => c[0].amb === 'K' && c[0].obj === 'L2-C01')).toBe(true));
    expect(screen.getByText('Lotes').hasAttribute('disabled')).toBe(true);
  });

  it('cruce sugerido con objeto inexistente usa el primero del ámbito; variable que no aplica queda marcada', async () => {
    montar();
    await esperar();
    fireEvent.click(screen.getByText('Corriente vs temperatura del motor'));
    fireEvent.click(screen.getByText(/Horas de marcha vs días SAP/));
    await waitFor(() => expect(vi.mocked(fetchSeries).mock.calls.some((c) => c[0].vars.join() === 'hmar,hcal' && c[0].agr === 'd' && c[0].obj === 'CERO-021')).toBe(true));
    expect(document.body.textContent).toContain('Qué buscar · Horas de marcha vs días SAP (2.160 h)');
    fireEvent.click(screen.getByText('Línea'));
    await waitFor(() => expect(document.body.textContent).toContain('Ninguna variable elegida aplica en este ámbito.'));
    expect(document.querySelectorAll('.gchip.na')).toHaveLength(2);
    expect(document.body.textContent).toContain('no aplica en Línea');
  });

  it('2 a 4 variables con los avisos del boceto; las de eje doble se cambian de lado', async () => {
    montar();
    await esperar();
    const cat = within(screen.getByTestId('graf-catalogo'));
    fireEvent.click(cat.getByTitle(/^Potencia/));
    fireEvent.click(cat.getByTitle(/^Voltaje de salida/));
    expect(screen.getByTestId('graf-catalogo').textContent).toContain('Variables · 4 de 2–4');
    fireEvent.click(cat.getByTitle(/^Par ·/));
    expect(screen.getByRole('status').textContent).toBe('Máximo 4 variables: quita una primero.');
    fireEvent.click(screen.getByLabelText('Quitar Potencia'));
    fireEvent.click(screen.getByLabelText('Quitar Voltaje de salida'));
    fireEvent.click(screen.getByLabelText('Quitar Corriente'));
    expect(screen.getByRole('status').textContent).toBe('Mínimo 2 variables para cruzar.');
    const b = document.querySelector('[data-geje="temp"]') as HTMLElement;
    expect(b.textContent).toBe('Der ◨');
    fireEvent.click(b);
    expect(document.querySelector('[data-geje="temp"]')!.textContent).toBe('◧ Izq');
  });

  it('variable estimada lleva chip «estimada»', async () => {
    vi.mocked(fetchSeries).mockResolvedValue({ ...SER, puntos: SER.puntos.map((p) => ({ ...p, v: { corr: 1, anom: 0.2 } })) });
    montar();
    await esperar();
    fireEvent.click(within(screen.getByTestId('graf-catalogo')).getByTitle(/^Índice de anomalía/));
    await waitFor(() => expect(document.querySelectorAll('tbody tr').length).toBeGreaterThan(0));
    expect(document.querySelector('.gchip')!.parentElement!.textContent).toContain('estimada');
    await waitFor(() => expect(document.querySelector('.lista tbody')!.textContent).toContain('estimada'));
  });

  it('período fuera del mes: aviso y no pide series', async () => {
    montar();
    await esperar();
    vi.mocked(fetchSeries).mockClear();
    fireEvent.change(document.querySelector('#gHasta')!, { target: { value: '02/08/2026' } });
    expect(document.body.textContent).toContain('El período debe estar dentro del mes con datos');
    expect(vi.mocked(fetchSeries)).not.toHaveBeenCalled();
  });

  it('lectura: correlación y retraso sobre los datos reales', () => {
    expect(gCorr([[0, 1], [1, 2], [2, 3]], [[0, 2], [1, 4], [2, 6]])).toBeCloseTo(1, 5);
    expect(gCorr([[0, 1], [1, null], [2, 3]], [[0, 2], [1, 4], [2, 6]])).toBeNull();
  });

  it('guardar: POST con j, mes y reemplazo por nombre; abrir aplica j y rango; borrar con DELETE', async () => {
    vi.mocked(fetchVistas).mockResolvedValue([VISTA]);
    vi.mocked(guardarVista).mockResolvedValue({ ...VISTA, id: 6, nombre: 'mi VISTA' });
    vi.mocked(borrarVista).mockResolvedValue();
    montar();
    await esperar();
    await screen.findByText('Mi vista');
    fireEvent.click(screen.getByText('Guardar vista'));
    expect(screen.getByRole('status').textContent).toBe('Escribe un nombre para la vista.');
    fireEvent.change(document.querySelector('#gNom')!, { target: { value: 'mi VISTA' } });
    fireEvent.click(screen.getByText('Guardar vista'));
    await waitFor(() => expect(vi.mocked(guardarVista)).toHaveBeenCalled());
    expect(vi.mocked(guardarVista).mock.calls[0][0]).toEqual({ nombre: 'mi VISTA', desde: '2026-07-01', hasta: '2026-07-31', j: { v: ['corr', 'temp'], amb: 'C', obj: 'CERO-021', agr: 'h', doble: true, eje: { corr: 'I', temp: 'D' } } });
    await waitFor(() => expect(screen.getByRole('status').textContent).toBe('Vista «mi VISTA» reemplazada.'));
    expect(document.querySelectorAll('[data-vista]')).toHaveLength(1); // reemplazó, no duplicó
    // abrir
    vi.mocked(guardarVista).mockResolvedValue(VISTA);
    fireEvent.change(document.querySelector('#gNom')!, { target: { value: 'Mi vista' } });
    fireEvent.click(screen.getByText('Guardar vista'));
    await waitFor(() => expect(document.querySelector('[data-vista="5"]')).not.toBeNull());
    fireEvent.click(screen.getByText('Línea'));
    fireEvent.click(document.querySelector('[data-gabrir="5"]')!);
    await waitFor(() => expect((document.querySelector('#gDesde') as HTMLInputElement).value).toBe('02/07/2026'));
    expect((document.querySelector('#gHasta') as HTMLInputElement).value).toBe('03/07/2026');
    expect((document.querySelector('#gObj') as HTMLSelectElement).value).toBe('CERO-021');
    // borrar
    fireEvent.click(screen.getByLabelText('Borrar Mi vista'));
    await waitFor(() => expect(vi.mocked(borrarVista)).toHaveBeenCalledWith(5));
    await waitFor(() => expect(document.body.textContent).toContain('Sin vistas guardadas.'));
  });

  it('CSV: separador «;», coma decimal, BOM y hora de Colombia', () => {
    const ser = construirSeries(SER, ['corr', 'temp'], 'C', ['#1', '#2']);
    const csv = gCSV(ser);
    expect(csv.charCodeAt(0)).toBe(0xfeff);
    const l = csv.slice(1).split('\r\n');
    expect(l[0]).toBe('instante (hora de Colombia);Corriente (A) [LecturasInversor5min.corr_prom_ca];Temperatura del motor (°C) [LecturasInversor5min.temp_motor_max_dc]');
    expect(l[1]).toBe('2026-07-01 00:00;3;40');
    expect(l[2]).toBe('2026-07-01 01:00;5;');
    expect(gT(Date.parse('2026-07-01T05:00:00Z'))).toBe('01/07 00:00');
    expect(gCSV(construirSeries({ ...SER, puntos: [{ t: SER.puntos[0].t, v: { corr: 2.5, temp: 1 } }] }, ['corr', 'temp'], 'C', ['#1', '#2'])).split('\r\n')[1]).toBe('2026-07-01 00:00;2,5;1');
  });

  it('Exportar CSV y SVG descargan archivos', async () => {
    const blobs: Blob[] = [];
    const crear = vi.fn((b: Blob) => { blobs.push(b); return 'blob:x'; });
    Object.assign(URL, { createObjectURL: crear, revokeObjectURL: vi.fn() });
    const clic = vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});
    montar();
    await esperar();
    fireEvent.click(screen.getByText('Exportar CSV'));
    fireEvent.click(screen.getByText('Exportar SVG'));
    expect(crear).toHaveBeenCalledTimes(2);
    expect(blobs[0].type).toContain('text/csv');
    expect(blobs[1].type).toContain('image/svg+xml');
    expect(clic).toHaveBeenCalledTimes(2);
    clic.mockRestore();
  });
});
