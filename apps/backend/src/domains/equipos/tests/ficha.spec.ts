import { beforeEach, describe, expect, it, vi } from 'vitest';

const { buscarCero, leerFichaRepo } = vi.hoisted(() => ({ buscarCero: vi.fn(), leerFichaRepo: vi.fn() }));
vi.mock('../ficha.repository', () => ({ buscarCero, leerFicha: leerFichaRepo }));

import { leerFicha } from '../ficha.service';

const AHORA = new Date('2026-12-10T15:00:00Z');
const D = (s: string) => new Date(s);
const CERO = { equipo_id: 'EQ-1', codigo: 'CERO-011', equipo_num: 11, tiene_postdata: 1 };
const vacio = () => ({
  rol: null, motores: [], sondas: [], tomas: [], baliza: null, lugarVigente: null, lugarHistorial: [], tomaHistorial: [],
  senales: { ventanas: 0, frec_hz: null, corr_a: null, pot_kw: null, temp_c: null, bus_v: null, energia_wh: null, seg_marcha: null, ultima_llegada: null },
  serie: [], mantenimiento: null, ultimaOrden: null, componentes: [],
});

beforeEach(() => {
  buscarCero.mockReset().mockResolvedValue(CERO);
  leerFichaRepo.mockReset().mockResolvedValue(vacio());
});

describe('leerFicha', () => {
  it('CERO inexistente: 404', async () => {
    buscarCero.mockResolvedValue(null);
    await expect(leerFicha('CERO-999', {}, AHORA)).rejects.toMatchObject({ status: 404 });
    expect(leerFichaRepo).not.toHaveBeenCalled();
  });

  it('sin periodo = ultimas 24 h; sin lecturas = senales nulas y serie []', async () => {
    const r = await leerFicha('CERO-011', {}, AHORA);
    expect(leerFichaRepo).toHaveBeenCalledWith(CERO, D('2026-12-09T15:00:00Z'), AHORA, false);
    expect(r.senales).toEqual({ frecuenciaHz: null, corrienteA: null, potenciaKw: null, temperaturaC: null, busDcV: null, energiaKwh: null, horasMarcha: null, ultimaLectura: null });
    expect(r.serie).toEqual([]);
    expect(r.motores).toEqual([]);
    expect(r.componentes).toEqual([]);
    expect(r.baliza).toBeNull();
    expect(r.lugar).toEqual({ vigente: null, historial: [] });
    expect(r.mantenimiento).toEqual({ plan: null, ultimaOrden: null, horasDesdeMant: null });
    expect(r.cero).toEqual({ equipoId: 'EQ-1', codigo: 'CERO-011', num: 11, tienePostdata: true, rol: null });
  });

  it('periodo: solo uno de los dos = 400; mas de 32 dias = 400; invertido = 400', async () => {
    await expect(leerFicha('CERO-011', { desde: '2026-12-01T00:00:00Z' }, AHORA)).rejects.toMatchObject({ status: 400 });
    await expect(leerFicha('CERO-011', { hasta: '2026-12-01T00:00:00Z' }, AHORA)).rejects.toMatchObject({ status: 400 });
    await expect(leerFicha('CERO-011', { desde: '2026-10-01T00:00:00Z', hasta: '2026-12-01T00:00:00Z' }, AHORA)).rejects.toMatchObject({ status: 400 });
    await expect(leerFicha('CERO-011', { desde: '2026-12-02T00:00:00Z', hasta: '2026-12-01T00:00:00Z' }, AHORA)).rejects.toMatchObject({ status: 400 });
    expect(buscarCero).not.toHaveBeenCalled();
  });

  it('vigencias: motor con sonda y toma por motor_id/funcion; motor sin sonda ni toma = null', async () => {
    const motor = (id: string, fn: number, nombre: string) => ({
      motor_id: id, funcion_motor_id: fn, funcion: nombre, codigo: `M-${id}`, modelo: 'X', marca: null, fabricante: 'WEG',
      potencia_kw: 5.5, corriente_nominal_a: null, voltaje_nominal_v: null, frecuencia_nominal_hz: null, rpm_nominal: null,
      placa_verificada: 0, desde: D('2026-11-01T00:00:00Z'),
    });
    leerFichaRepo.mockResolvedValue({
      ...vacio(),
      rol: 'PRINCIPAL',
      motores: [motor('a', 1, 'GIRO'), motor('b', 2, 'ELEVACION')],
      sondas: [{ funcion_motor_id: 1, rom: 'AABB', alias: 'S-01', desde: D('2026-11-02T00:00:00Z') }],
      tomas: [{ motor_id: 'a', funcion_motor_id: 1, caja_codigo: 'L1-C01', linea_codigo: 'L1', toma: 3, inversor_modelo: 'V1000', inversor_serie: 'SN1', desde: D('2026-11-03T00:00:00Z') }],
      lugarVigente: { lugar: 'Linea 1', desde: D('2026-11-03T00:00:00Z') },
    });
    const r = await leerFicha('11', {}, AHORA);
    expect(r.cero.rol).toBe('PRINCIPAL');
    expect(r.motores[0]).toMatchObject({ funcion: 'GIRO', marca: 'WEG', placa: '5.5 kW', placaVerificada: false });
    expect(r.motores[0]!.sonda).toEqual({ codigo: 'S-01', desde: '2026-11-02T00:00:00.000Z' });
    expect(r.motores[0]!.toma).toMatchObject({ cajaCodigo: 'L1-C01', toma: 3, inversor: { modelo: 'V1000', serie: 'SN1' } });
    expect(r.motores[1]!.sonda).toBeNull();
    expect(r.motores[1]!.toma).toBeNull();
    expect(r.lugar.vigente).toEqual({ lugar: 'Linea 1', linea: 'L1', cajaCodigo: 'L1-C01', desde: '2026-11-03T00:00:00.000Z' });
  });

  it('senales con lecturas: unidades convertidas y horas = seg/3600', async () => {
    leerFichaRepo.mockResolvedValue({
      ...vacio(),
      senales: { ventanas: 12, frec_hz: 59.987, corr_a: 8.123, pot_kw: 3.4567, temp_c: 61.04, bus_v: 310.4, energia_wh: 4200, seg_marcha: 5400, ultima_llegada: D('2026-12-10T14:55:00Z') },
      mantenimiento: { cada_horas: 500, cada_dias: 90, horas_ciclo: 120.456 },
      ultimaOrden: { codigo: 'OT-1', fecha: D('2026-11-20T00:00:00Z'), tipo: 'PREVENTIVO' },
    });
    const r = await leerFicha('CERO-011', {}, AHORA);
    expect(r.senales).toEqual({ frecuenciaHz: 59.99, corrienteA: 8.12, potenciaKw: 3.457, temperaturaC: 61, busDcV: 310, energiaKwh: 4.2, horasMarcha: 1.5, ultimaLectura: '2026-12-10T14:55:00.000Z' });
    expect(r.mantenimiento).toEqual({ plan: { horasPlan: 500, diasPlan: 90 }, ultimaOrden: { codigo: 'OT-1', fecha: '2026-11-20T00:00:00.000Z', tipo: 'PREVENTIVO' }, horasDesdeMant: 120.46 });
  });

  it('agregacion: hasta 7 dias = ventanas de 5 min; mas = por hora', async () => {
    await leerFicha('CERO-011', { desde: '2026-12-03T00:00:00Z', hasta: '2026-12-10T00:00:00Z' }, AHORA);
    expect(leerFichaRepo.mock.calls[0]![3]).toBe(false);
    await leerFicha('CERO-011', { desde: '2026-12-02T23:00:00Z', hasta: '2026-12-10T00:00:00Z' }, AHORA);
    expect(leerFichaRepo.mock.calls[1]![3]).toBe(true);
    await leerFicha('CERO-011', { desde: '2026-11-10T00:00:00Z', hasta: '2026-12-10T00:00:00Z' }, AHORA);
    expect(leerFichaRepo.mock.calls[2]![3]).toBe(true);
  });
});
