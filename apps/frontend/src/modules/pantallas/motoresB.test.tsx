import { afterAll, afterEach, beforeAll, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { ArbolData } from '../../contracts/arbol';
import type { RespuestaEnergia } from '../../contracts/energia';
import type { CasoBandeja, RespuestaBandeja } from '../../contracts/bandeja';
import type { ObjetosGraficas, SeriesGraficas } from '../../contracts/graficas';
import type { RespuestaProduccion } from '../../contracts/produccion';

vi.mock('./produccion/prod.service', () => ({ fetchProduccion: vi.fn(), fetchLote: vi.fn() }));
vi.mock('../consola/produccion/produccion.service', () => ({ validarPrograma: vi.fn(), cargarPrograma: vi.fn(), accionLote: vi.fn() }));
vi.mock('./graficas/graficas.service', () => ({ fetchObjetos: vi.fn(), fetchSeries: vi.fn(), fetchVistas: vi.fn(), guardarVista: vi.fn(), borrarVista: vi.fn() }));
import { fetchLote } from './produccion/prod.service';
import { fetchObjetos, fetchSeries, fetchVistas } from './graficas/graficas.service';
import { publicarMotores } from './motores';
import { ProduccionVista } from './PantallaProduccion';
import { EnergiaVista } from './PantallaEnergia';
import { BandejaVista } from './PantallaBandeja';
import { GraficasConsola, GraficasCol, GraficasProvider } from './GraficasConsola';
import { FranjaProvider, RanuraFranja } from './franja';
import { SeleccionProvider } from './seleccion';
import { SIN_SELECCION } from './seleccion';

const cz = (n: number, motores: number) => ({ codigo: `CERO-0${n}`, motores, caja_codigo: null, nodo_mac: null, estado: null, lote: null, rssi: null, rssi_ts: null });
const ARBOL = { actualizado: '2026-07-31T15:00:00Z', lineas: [{ numero: 2, nombre: 'Línea 2', ceros: [cz(21, 2), cz(15, 1)], tramos: [] }], fuera: [] } as unknown as ArbolData;
const VACIO = { actualizado: '2026-07-31T15:00:00Z', lineas: [], fuera: [] } as ArbolData;

beforeAll(() => { publicarMotores(ARBOL); });
afterEach(() => { cleanup(); vi.clearAllMocks(); });
afterEach(() => { publicarMotores(ARBOL); });
afterAll(() => { publicarMotores(VACIO); });

describe('Marca 1M / 2M en las pestañas', () => {
  it('Producción: la tabla de CEROS del lote lleva «2M»', async () => {
    vi.mocked(fetchLote).mockResolvedValue({
      lote: { loteId: 7, codigo: 'L2-2607-01', producto: 'K', formato: '60×60', estado: 'EN_PROCESO', avancePct: 10, ceros: [], linea: 2, inicio: null, fin: null, m2Programados: null },
      tramos: [], ceros: [{ cero: 'CERO-021', caja: 'L2-C01', kwh: 1, horas: 1, arranques: 1 }], dias: [],
    } as never);
    const fila = { linea: 2, estadoCalendario: 'ACTIVA', activa: true, ppm: 1, formato: null, lote: { loteId: 7, codigo: 'L2-2607-01', producto: 'K', formato: '60×60', estado: 'EN_PROCESO', avancePct: 10, ceros: [] }, m2: null, m2Total: null, kwh: null, kwhPorM2: null };
    const vacia = (n: number) => ({ ...fila, linea: n, activa: false, estadoCalendario: 'APAGADA_PROGRAMA', lote: null });
    const datos = {
      desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T04:59:59Z', meses: ['2026-07'],
      flujo: { filas: [vacia(1), fila, vacia(3), vacia(4), vacia(5), vacia(6)], m2Total: 0, kwhTotal: 0, kwhPorM2Prom: null, mesCerrado: false },
      calendario: { mes: '2026-07', diasMes: 31, tramos: [] }, lotes: [], programa: null, modificaciones: [],
    } as unknown as RespuestaProduccion;
    render(<FranjaProvider><RanuraFranja /><ProduccionVista datos={datos} linea={2} loteSel={7} /></FranjaProvider>);
    fireEvent.click(screen.getByRole('button', { name: 'Flujo' }));
    await waitFor(() => expect(screen.getByLabelText('CEROS del lote').textContent).toContain('CERO-021 2M'));
  });

  it('Energía: el ventilador del CERO lleva «2M» en el dibujo', () => {
    const ceros = [{ cero: 'CERO-021', linea: 2, caja: 'C1', kwh: 5, horas: 1, enMarcha: false }];
    const BASE = {
      desde: '2026-12-01T05:00:00Z', hasta: '2026-12-04T15:00:00Z', modo: 'mes', loteId: null, soloLinea: null, verCostos: true, tarifaVigente: 812,
      flujo: { totalKwh: 5, lineas: [1, 2, 3, 4, 5, 6].map((n) => ({ linea: n, kwh: n === 2 ? 5 : null, pct: null, activa: n === 2 })), ceros },
      lotes: [], medidores: [], precios: { tarifas: [], productos: [] }, oportunidad: [], informe: [],
    } as unknown as RespuestaEnergia;
    const { container } = render(<FranjaProvider><RanuraFranja /><EnergiaVista datos={BASE} modo="mes" loteSel={null} lotes={[]} /></FranjaProvider>);
    expect(container.querySelector('.ene-ven')!.textContent).toContain('2M');
  });

  it('Bandeja: el título y el equipo del caso llevan la marca', () => {
    const c = { id: 'PA:1', origen: 'PARO', tipo: 'paro', grupo: 'paro', grafica: 'arranque', instante: '2026-07-10T15:05:00Z', fin: null, titulo: 'Paro sin causa: CERO-015', detalle: 'x', cabecera: 'Sobrecorriente', linea: 2, caja: null, cero: 'CERO-015', posicion_en_caja: null, inversor_num: null, rol: 'BOMBA', resuelto: false, prioridad: null, minutosParo: 1, causaSugeridaId: null, causaId: null, refuerzos: null, frecuencia: null, lote: null, costo: { m2Perdidos: null, precioM2: null, total: null } } as CasoBandeja;
    const datos = { periodo: { desde: null, hasta: null }, causas: [], casos: [c], pareto: [], verCostos: true } as RespuestaBandeja;
    const { container } = render(<FranjaProvider><RanuraFranja /><BandejaVista arbol={ARBOL} equipos={[]} datos={datos} /></FranjaProvider>);
    expect(container.textContent).toContain('Paro sin causa: CERO-015 1M');
  });

  it('Gráficas: el selector «Objeto» muestra «2M» y el value no cambia', async () => {
    vi.mocked(fetchObjetos).mockResolvedValue({ mes: { desde: '2026-07-01', hasta: '2026-07-31' }, objetos: { C: [{ codigo: 'CERO-021', linea: 2 }], K: [], L: [], P: [], T: [] } } as ObjetosGraficas);
    vi.mocked(fetchSeries).mockResolvedValue({ amb: 'C', obj: 'CERO-021', agr: 'h', desde: '2026-07-01T05:00:00Z', hasta: '2026-07-01T09:00:00Z', nota: null, noAplican: [], puntos: [], bandas: { lotes: [], paros: [], cortes: [] } } as unknown as SeriesGraficas);
    vi.mocked(fetchVistas).mockResolvedValue([]);
    render(<SeleccionProvider inicial={{ ...SIN_SELECCION, cero: null }}><GraficasProvider activo><GraficasCol /><GraficasConsola /></GraficasProvider></SeleccionProvider>);
    await waitFor(() => expect(screen.getByRole('option', { name: 'CERO-021 2M' })).toBeTruthy());
    expect((screen.getByRole('option', { name: 'CERO-021 2M' }) as HTMLOptionElement).value).toBe('CERO-021');
    publicarMotores(VACIO);
  });
});
