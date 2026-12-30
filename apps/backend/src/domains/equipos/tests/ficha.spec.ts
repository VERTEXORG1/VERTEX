import { beforeEach, describe, expect, it, vi } from 'vitest';

const { buscarCero, leerFichaRepo } = vi.hoisted(() => ({ buscarCero: vi.fn(), leerFichaRepo: vi.fn() }));
vi.mock('../ficha.repository', () => ({ buscarCero, leerFicha: leerFichaRepo }));
const { cicloDeCero } = vi.hoisted(() => ({ cicloDeCero: vi.fn() }));
vi.mock('../../mantenimiento/mantenimiento.service', () => ({ cicloDeCero }));

import { leerFicha } from '../ficha.service';

const AHORA = new Date('2026-12-10T15:00:00Z');
const D = (s: string) => new Date(s);
const CERO = { codigo: 'CERO-011', equipo_num: 11, tiene_postdata: 1 };
const vacio = () => ({
  rol: null, motores: [], sondas: [], puntos: [], baliza: null, lugarVigente: null, lugarHistorial: [], puntoHistorial: [],
  senales: { ventanas: 0, frec_hz: null, corr_a: null, pot_kw: null, temp_c: null, bus_v: null, energia_wh: null, seg_marcha: null, ultima_llegada: null },
  serie: [], mantenimiento: null, ultimaOrden: null, componentes: [],
});

beforeEach(() => {
  buscarCero.mockReset().mockResolvedValue(CERO);
  leerFichaRepo.mockReset().mockResolvedValue(vacio());
  cicloDeCero.mockReset().mockResolvedValue({ horasCiclo: null, diasCiclo: null });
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
    expect(r.mantenimiento).toEqual({ plan: null, ultimaOrden: null, horasDesdeMant: null, diasCiclo: null });
    expect(r.ultimaMarcha).toBeNull();
    expect(r.cero).toEqual({ equipoNum: 11, codigo: 'CERO-011', tienePostdata: true, rol: null });
  });

  it('periodo: solo uno de los dos = 400; mas de 366 dias = 400; invertido = 400', async () => {
    await expect(leerFicha('CERO-011', { desde: '2026-12-01T00:00:00Z' }, AHORA)).rejects.toMatchObject({ status: 400 });
    await expect(leerFicha('CERO-011', { hasta: '2026-12-01T00:00:00Z' }, AHORA)).rejects.toMatchObject({ status: 400 });
    await expect(leerFicha('CERO-011', { desde: '2025-11-01T00:00:00Z', hasta: '2026-12-01T00:00:00Z' }, AHORA)).rejects.toMatchObject({ status: 400 });
    await expect(leerFicha('CERO-011', { desde: '2026-12-02T00:00:00Z', hasta: '2026-12-01T00:00:00Z' }, AHORA)).rejects.toMatchObject({ status: 400 });
    expect(buscarCero).not.toHaveBeenCalled();
  });

  it('vigencias: motor con sonda y punto por motor_id/funcion; motor sin sonda ni punto = null', async () => {
    const motor = (id: number, fn: number, nombre: string) => ({
      motor_id: id, funcion_motor_id: fn, funcion: nombre, codigo: `M-${id}`, modelo: 'X', marca: null, fabricante: 'WEG',
      potencia_kw: 5.5, corriente_nominal_a: null, voltaje_nominal_v: null, frecuencia_nominal_hz: null, rpm_nominal: null,
      placa_verificada: 0, desde: D('2026-11-01T00:00:00Z'),
    });
    leerFichaRepo.mockResolvedValue({
      ...vacio(),
      rol: 'PRINCIPAL',
      motores: [motor(1, 1, 'GIRO'), motor(2, 2, 'ELEVACION')],
      sondas: [{ funcion_motor_id: 1, rom: 'AABB', alias: 'S-01', desde: D('2026-11-02T00:00:00Z') }],
      puntos: [{ motor_id: 1, funcion_motor_id: 1, caja_codigo: 'L1-C01', sistema_codigo: 'L1', inversor_num: 5, punto: 3, inversor_modelo: 'V1000', inversor_serie: 'SN1', desde: D('2026-11-03T00:00:00Z') }],
      lugarVigente: { lugar: 'Linea 1', desde: D('2026-11-03T00:00:00Z') },
    });
    const r = await leerFicha('11', {}, AHORA);
    expect(r.cero.rol).toBe('PRINCIPAL');
    expect(r.motores[0]).toMatchObject({ funcion: 'GIRO', marca: 'WEG', placa: '5.5 kW', placaVerificada: false });
    expect(r.motores[0]!.sonda).toEqual({ codigo: 'S-01', desde: '2026-11-02T00:00:00.000Z' });
    expect(r.motores[0]!.punto).toMatchObject({ cajaCodigo: 'L1-C01', inversorNum: 5, punto: 3, inversor: { modelo: 'V1000', serie: 'SN1' } });
    expect(r.motores[1]!.sonda).toBeNull();
    expect(r.motores[1]!.punto).toBeNull();
    expect(r.lugar.vigente).toEqual({ lugar: 'Linea 1', sistema: 'L1', cajaCodigo: 'L1-C01', desde: '2026-11-03T00:00:00.000Z' });
  });

  it('senales con lecturas: unidades convertidas y horas = seg/3600', async () => {
    leerFichaRepo.mockResolvedValue({
      ...vacio(),
      senales: { ventanas: 12, frec_hz: 59.987, corr_a: 8.123, pot_kw: 3.4567, temp_c: 61.04, bus_v: 310.4, energia_wh: 4200, seg_marcha: 5400, ultima_llegada: D('2026-12-10T14:55:00Z') },
      mantenimiento: { cada_horas: 500, cada_dias: 90 },
      ultimaMarcha: D('2026-12-05T10:05:00Z'),
      ultimaOrden: { codigo: 'OT-1', fecha: D('2026-11-20T00:00:00Z'), tipo: 'PREVENTIVO' },
    });
    cicloDeCero.mockResolvedValue({ horasCiclo: 120.456, diasCiclo: 85 });
    const r = await leerFicha('CERO-011', {}, AHORA);
    expect(cicloDeCero).toHaveBeenCalledWith(11, AHORA, AHORA);
    expect(r.ultimaMarcha).toBe('2026-12-05T10:05:00.000Z');
    expect(r.senales).toEqual({ frecuenciaHz: 59.99, corrienteA: 8.12, potenciaKw: 3.457, temperaturaC: 61, busDcV: 310, energiaKwh: 4.2, horasMarcha: 1.5, ultimaLectura: '2026-12-10T14:55:00.000Z' });
    expect(r.mantenimiento).toEqual({ plan: { horasPlan: 500, diasPlan: 90 }, ultimaOrden: { codigo: 'OT-1', fecha: '2026-11-20T00:00:00.000Z', tipo: 'PREVENTIVO' }, horasDesdeMant: 120.46, diasCiclo: 85 });
  });

  it('seriesMotor: una entrada por motor con los mismos nombres y orden que ultimas; serie queda igual', async () => {
    const motor = (id: number, fn: number, nombre: string) => ({
      motor_id: id, funcion_motor_id: fn, funcion: nombre, codigo: `M-${id}`, modelo: null, marca: null, fabricante: null,
      potencia_kw: null, corriente_nominal_a: null, voltaje_nominal_v: null, frecuencia_nominal_hz: null, rpm_nominal: null, placa_verificada: 1, desde: D('2026-11-01T00:00:00Z'),
    });
    const punto = (inv: number, motorId: number, fn: number) => ({ motor_id: motorId, funcion_motor_id: fn, caja_codigo: 'L1-C01', sistema_codigo: 'L1', inversor_num: inv, punto: inv, inversor_modelo: null, inversor_serie: null, desde: D('2026-11-03T00:00:00Z') });
    const u = (inv: number) => ({ inversor_num: inv, instante: D('2026-12-10T14:55:00Z'), seg_marcha: 300, frec_hz: 50, corr_a: 1, pot_kw: 1, temp_c: 40 });
    const pt = (t: string, inv: number, f: number, seg: number) => ({ inversor_num: inv, t: D(t), frec_hz: f, corr_a: 2.345, pot_kw: 1.2345, temp_c: 50.04, seg_marcha: seg });
    leerFichaRepo.mockResolvedValue({
      ...vacio(),
      motores: [motor(1, 1, 'GIRO'), motor(2, 2, 'ELEVACION')],
      puntos: [punto(5, 1, 1), punto(4, 2, 2)],
      ultimas: [u(4), u(5)],
      serie: [{ t: D('2026-12-10T14:00:00Z'), frec_hz: 50, corr_a: 2, pot_kw: 1, temp_c: 50, seg_marcha: 300 }],
      serieMotor: [pt('2026-12-10T14:00:00Z', 4, 49.999, 300), pt('2026-12-10T14:05:00Z', 4, 50, 0), pt('2026-12-10T14:00:00Z', 5, 51, 280)],
    });
    const r = await leerFicha('CERO-011', {}, AHORA);
    expect(r.ultimas.map((x) => x.motor)).toEqual(['ELEVACION', 'GIRO']);
    expect(r.seriesMotor.map((x) => x.motor)).toEqual(['ELEVACION', 'GIRO']);
    expect(r.seriesMotor[0]!.puntos).toEqual([
      { t: '2026-12-10T14:00:00.000Z', frecuenciaHz: 50, corrienteA: 2.35, potenciaKw: 1.235, temperaturaC: 50, segMarcha: 300 },
      { t: '2026-12-10T14:05:00.000Z', frecuenciaHz: 50, corrienteA: 2.35, potenciaKw: 1.235, temperaturaC: 50, segMarcha: 0 },
    ]);
    expect(r.seriesMotor[1]!.puntos).toHaveLength(1);
    expect(r.serie).toEqual([{ t: '2026-12-10T14:00:00.000Z', frecuenciaHz: 50, corrienteA: 2, potenciaKw: 1, temperaturaC: 50, segMarcha: 300 }]);
  });

  it('seriesMotor: sin punto conocido, «Motor n» con varios y «Motor» con uno; sin lecturas = []', async () => {
    const pt = (inv: number) => ({ inversor_num: inv, t: D('2026-12-10T14:00:00Z'), frec_hz: null, corr_a: null, pot_kw: null, temp_c: null, seg_marcha: null });
    leerFichaRepo.mockResolvedValue({ ...vacio(), serieMotor: [pt(9), pt(7)] });
    const r = await leerFicha('CERO-011', {}, AHORA);
    expect(r.seriesMotor.map((x) => x.motor)).toEqual(['Motor 1', 'Motor 2']);
    expect(r.seriesMotor[0]!.puntos[0]).toMatchObject({ frecuenciaHz: null, segMarcha: 0 });
    leerFichaRepo.mockResolvedValue({ ...vacio(), serieMotor: [pt(9)] });
    expect((await leerFicha('CERO-011', {}, AHORA)).seriesMotor.map((x) => x.motor)).toEqual(['Motor']);
    leerFichaRepo.mockResolvedValue(vacio());
    expect((await leerFicha('CERO-011', {}, AHORA)).seriesMotor).toEqual([]);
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
