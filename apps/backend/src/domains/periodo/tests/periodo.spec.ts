import { beforeEach, describe, expect, it, vi } from 'vitest';

const { buscarLinea, leerMomento: leerRepo } = vi.hoisted(() => ({ buscarLinea: vi.fn(), leerMomento: vi.fn() }));
vi.mock('../periodo.repository', () => ({ buscarLinea, leerMomento: leerRepo }));

import { resolverPeriodoFicha } from '../../equipos/ficha.service';
import { leerMomento, resolverPeriodo } from '../periodo.service';

const AHORA = new Date('2026-12-10T15:00:00Z');
const D = (s: string) => new Date(s);
const cero = (codigo: string, cajaNum: number | null, marcha: number, extra: object = {}) => ({
  equipo_num: Number(codigo.slice(5)), codigo, caja_num: cajaNum, caja_codigo: cajaNum ? `L1-C0${cajaNum}` : null,
  ventanas: marcha, ventanas_marcha: marcha, seg_marcha: marcha * 300,
  ultima_llegada: marcha ? D('2026-12-10T14:58:00Z') : null, ...extra,
});
const base = () => ({
  calendario: [],
  cajas: [
    { caja_num: 1, codigo: 'L1-C01', posicion: 1, es_sensor_piezas: 0 },
    { caja_num: 2, codigo: 'L1-C02', posicion: 2, es_sensor_piezas: 1 },
    { caja_num: 3, codigo: 'L1-C03', posicion: 3, es_sensor_piezas: 0 },
  ],
  ceros: [cero('CERO-001', 1, 3), cero('CERO-002', 1, 2), cero('CERO-003', 2, 0)],
  lotes: [{ codigo: 'LT-00001', producto: 'Mármol', inicio_real: D('2026-12-10T10:00:00Z'), fin_real: null }],
});

beforeEach(() => {
  buscarLinea.mockReset().mockResolvedValue({ sistema_id: 7, codigo: 'L1' });
  leerRepo.mockReset().mockResolvedValue(base());
});

describe('leerMomento', () => {
  it('sin periodo = ahora: ventana de 15 min terminando en ahora', async () => {
    const r = await leerMomento({ linea: 'L1' }, AHORA);
    expect(r.periodo).toEqual({ desde: '2026-12-10T14:45:00.000Z', hasta: '2026-12-10T15:00:00.000Z', esAhora: true });
    expect(leerRepo).toHaveBeenCalledWith(7, D('2026-12-10T14:45:00Z'), AHORA);
  });

  it('CERO activo (con marcha) e inactivo (sin lecturas en marcha)', async () => {
    const r = await leerMomento({ linea: 'L1' }, AHORA);
    const por = Object.fromEntries(r.ceros.map((c) => [c.codigo, c]));
    expect(por['CERO-001'].activoEnPeriodo).toBe(true);
    expect(por['CERO-003'].activoEnPeriodo).toBe(false);
    expect(por['CERO-003'].lote).toBeNull();
    expect(por['CERO-001'].horasEnMarcha).toBe(0.25);
    expect(r.ceros).toHaveLength(3);
  });

  it('enMarchaAlCierre: trabajo en el periodo pero parado al cierre = activo y no en marcha', async () => {
    leerRepo.mockResolvedValue({ ...base(), ceros: [cero('CERO-058', 1, 5, { en_marcha_cierre: 0 }), cero('CERO-059', 1, 5, { en_marcha_cierre: 1 }), cero('CERO-060', 1, 0)] });
    const r = await leerMomento({ linea: 'L1' }, AHORA);
    const por = Object.fromEntries(r.ceros.map((c) => [c.codigo, c]));
    expect([por['CERO-058'].activoEnPeriodo, por['CERO-058'].enMarchaAlCierre]).toEqual([true, false]);
    expect(por['CERO-059'].enMarchaAlCierre).toBe(true);
    expect(por['CERO-060'].enMarchaAlCierre).toBe(false);
  });

  it('CERO con lecturas pero sin marcha = inactivo', async () => {
    leerRepo.mockResolvedValue({ ...base(), ceros: [cero('CERO-009', 1, 0, { ventanas: 3 })] });
    const r = await leerMomento({ linea: 'L1' }, AHORA);
    expect(r.ceros[0].activoEnPeriodo).toBe(false);
  });

  it('caja activa con 2 CEROS; caja con inactivo y caja sin CEROS no activas', async () => {
    const r = await leerMomento({ linea: 'L1' }, AHORA);
    expect(r.cajas[0]).toMatchObject({ codigo: 'L1-C01', orden: 1, activaEnPeriodo: true, cerosActivos: 2, esSensorPiezas: false });
    expect(r.cajas[1]).toMatchObject({ activaEnPeriodo: false, cerosActivos: 0, esSensorPiezas: true });
    expect(r.cajas[2]).toMatchObject({ activaEnPeriodo: false, cerosActivos: 0 });
  });

  it('lote con fin NULL (abierto) se entrega con fin null', async () => {
    const r = await leerMomento({ linea: 'L1' }, AHORA);
    expect(r.lote).toEqual({ codigo: 'LT-00001', producto: 'Mármol', inicio: '2026-12-10T10:00:00.000Z', fin: null });
    expect(r.ceros[0].lote).toEqual(r.lote);
  });

  it('varios lotes: el de mayor solape y la lista completa', async () => {
    leerRepo.mockResolvedValue({
      ...base(),
      lotes: [
        { codigo: 'LT-A', producto: 'A', inicio_real: D('2026-12-09T00:00:00Z'), fin_real: D('2026-12-10T01:00:00Z') },
        { codigo: 'LT-B', producto: 'B', inicio_real: D('2026-12-10T01:00:00Z'), fin_real: null },
      ],
    });
    const r = await leerMomento({ linea: 'L1', desde: '2026-12-10T00:00:00Z', hasta: '2026-12-10T12:00:00Z' }, AHORA);
    expect(r.lote?.codigo).toBe('LT-B');
    expect(r.lotes.map((l) => l.codigo)).toEqual(['LT-A', 'LT-B']);
    expect(r.periodo.esAhora).toBe(false);
  });

  it('sin lote cruzado: lote null', async () => {
    leerRepo.mockResolvedValue({ ...base(), lotes: [] });
    const r = await leerMomento({ linea: 'L1' }, AHORA);
    expect(r.lote).toBeNull();
    expect(r.ceros[0].lote).toBeNull();
  });

  it('calendario: sin filas = activa; apagada cubriendo todo = no; apagada parcial = sí', async () => {
    expect((await leerMomento({ linea: 'L1' }, AHORA)).linea.activaPorCalendario).toBe(true);
    leerRepo.mockResolvedValue({ ...base(), calendario: [{ desde: D('2026-12-01T00:00:00Z'), hasta: null, estado: 'APAGADA_PROGRAMA' }] });
    expect((await leerMomento({ linea: 'L1' }, AHORA)).linea.activaPorCalendario).toBe(false);
    leerRepo.mockResolvedValue({ ...base(), calendario: [{ desde: D('2026-12-10T14:50:00Z'), hasta: null, estado: 'PARO_PROGRAMADO' }] });
    expect((await leerMomento({ linea: 'L1' }, AHORA)).linea.activaPorCalendario).toBe(true);
    leerRepo.mockResolvedValue({ ...base(), calendario: [{ desde: D('2026-12-01T00:00:00Z'), hasta: null, estado: 'ACTIVA' }] });
    expect((await leerMomento({ linea: 'L1' }, AHORA)).linea.activaPorCalendario).toBe(true);
  });

  it('la línea apagada por calendario no depende de los CEROS en marcha', async () => {
    leerRepo.mockResolvedValue({ ...base(), calendario: [{ desde: D('2026-12-01T00:00:00Z'), hasta: D('2026-12-20T00:00:00Z'), estado: 'APAGADA_PROGRAMA' }] });
    const r = await leerMomento({ linea: 'L1' }, AHORA);
    expect(r.linea.activaPorCalendario).toBe(false);
    expect(r.ceros[0].activoEnPeriodo).toBe(true);
  });

  it('validaciones: línea faltante, desde sin hasta, rango inválido, periodo largo, línea inexistente', async () => {
    await expect(leerMomento({}, AHORA)).rejects.toMatchObject({ status: 400 });
    await expect(leerMomento({ linea: 'L1', desde: '2026-12-01T00:00:00Z' }, AHORA)).rejects.toMatchObject({ status: 400 });
    await expect(leerMomento({ linea: 'L1', desde: '2026-12-02T00:00:00Z', hasta: '2026-12-01T00:00:00Z' }, AHORA)).rejects.toMatchObject({ status: 400 });
    // El momento admite hasta 366 días (Dashboard y Equipos con varios meses), y la ficha de Equipos también
    await expect(leerMomento({ linea: 'L1', desde: '2025-11-01T00:00:00Z', hasta: '2026-12-01T00:00:00Z' }, AHORA)).rejects.toMatchObject({ status: 400 });
    expect(() => resolverPeriodo({ desde: '2026-07-01T00:00:00Z', hasta: '2026-12-01T00:00:00Z' }, AHORA)).not.toThrow();
    expect(() => resolverPeriodoFicha({ desde: '2026-07-01T00:00:00Z', hasta: '2026-12-01T00:00:00Z' }, AHORA)).not.toThrow();
    expect(() => resolverPeriodoFicha({ desde: '2025-11-01T00:00:00Z', hasta: '2026-12-01T00:00:00Z' }, AHORA)).toThrow(/366 días/);
    await expect(leerMomento({ linea: 'L1', desde: 'basura', hasta: '2026-12-01T00:00:00Z' }, AHORA)).rejects.toMatchObject({ status: 400 });
    buscarLinea.mockResolvedValue(null);
    await expect(leerMomento({ linea: 'L9' }, AHORA)).rejects.toMatchObject({ status: 404 });
  });
});
