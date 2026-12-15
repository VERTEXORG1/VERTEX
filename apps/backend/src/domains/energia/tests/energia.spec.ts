import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';

const repo = vi.hoisted(() => ({
  leerEnergia: vi.fn(), leerEquipos: vi.fn(), leerCajas: vi.fn(), leerUltimasLecturas: vi.fn(), leerConectados: vi.fn(), leerCalendario: vi.fn(),
  leerLotes: vi.fn(), leerLote: vi.fn(), leerUltimoLote: vi.fn(), leerTarifas: vi.fn(), leerPrecios: vi.fn(), leerMedidores: vi.fn(),
  leerLecturasMedidor: vi.fn(), leerOportunidad: vi.fn(), leerHorasTecnico: vi.fn(), leerRepuestos: vi.fn(), leerPrecioHora: vi.fn(), leerUltimoInstante: vi.fn(), leerEnergiaLotes: vi.fn(),
}));
vi.mock('../energia.repository', () => repo);

import { leerEnergiaC3, medidorPorMes, puedeVerCostos, segmentosPorMes, tarifaDelDia } from '../energia.service';

const D = (s: string) => new Date(s);
const AHORA = D('2026-12-10T12:00:00Z');
const JUL = { desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z' };
const e = (linea: number, equipo_num: number, codigo: string, kwh: number, seg: number) => ({ linea, equipo_num, codigo, kwh, seg_marcha: seg, ventanas: 10 });
const lote = { lote_id: 158, codigo: 'L2-2607-01', linea: 2, producto: 'Gris', formato: '60x60', inicio_real: D('2026-07-01T19:05:00Z'), fin_real: D('2026-07-21T13:00:00Z'), inicio_prog: null, fin_prog: null };

beforeEach(() => {
  Object.values(repo).forEach((m) => m.mockReset());
  repo.leerEnergia.mockResolvedValue({ ceros: [e(1, 11, 'CERO-011', 100, 3600 * 10), e(2, 10, 'CERO-010', 300, 3600 * 20)], otros: [{ equipo_num: 200, kwh: 12.5 }] });
  repo.leerEquipos.mockResolvedValue([
    { equipo_num: 10, codigo: 'CERO-010', nombre: 'CERO 10', tipo: 'CERO', linea: null },
    { equipo_num: 11, codigo: 'CERO-011', nombre: 'CERO 11', tipo: 'CERO', linea: null },
    { equipo_num: 99, codigo: 'CERO-099', nombre: 'CERO 99', tipo: 'CERO', linea: null },
    { equipo_num: 200, codigo: 'MT-001', nombre: 'Motor tramo 1', tipo: 'MOTOR_TRAMO_CORREA', linea: 1 },
    { equipo_num: 201, codigo: 'MT-002', nombre: 'Motor tramo 2', tipo: 'MOTOR_TRAMO_CORREA', linea: 1 },
    { equipo_num: 300, codigo: 'BOMBA-1', nombre: 'Bomba', tipo: 'BOMBA', linea: null },
  ]);
  repo.leerCajas.mockResolvedValue([{ linea: 2, caja: 'L2-C02', equipo_num: 10, ventanas: 10 }, { linea: 1, caja: 'L1-C01', equipo_num: 11, ventanas: 10 }]);
  repo.leerUltimasLecturas.mockResolvedValue([{ equipo_num: 10, seg_marcha: 300 }, { equipo_num: 11, seg_marcha: 0 }]);
  repo.leerConectados.mockResolvedValue([{ equipo_num: 12, codigo: 'CERO-012', linea: 3, caja: 'L3-C01' }]);
  repo.leerCalendario.mockResolvedValue([{ linea: 4, desde: D('2026-06-01T00:00:00Z'), hasta: null, estado: 'APAGADA_PROGRAMA' }]);
  repo.leerLotes.mockResolvedValue([lote]);
  repo.leerLote.mockResolvedValue(null);
  repo.leerUltimoLote.mockResolvedValue(lote);
  repo.leerTarifas.mockResolvedValue([{ desde: D('2026-07-01T00:00:00Z'), hasta: null, cop_kwh: 650, es_estimado: 1, fuente: 'x' }]);
  repo.leerPrecios.mockResolvedValue([]);
  repo.leerMedidores.mockResolvedValue([{ codigo: 'MED-L1', alcance: 'LINEA', linea: 1 }]);
  repo.leerLecturasMedidor.mockResolvedValue([]);
  repo.leerOportunidad.mockResolvedValue([]);
  repo.leerHorasTecnico.mockResolvedValue([]);
  repo.leerRepuestos.mockResolvedValue([]);
  repo.leerPrecioHora.mockResolvedValue(null);
  repo.leerUltimoInstante.mockResolvedValue(D('2026-08-01T04:58:00Z'));
  repo.leerEnergiaLotes.mockResolvedValue([]);
});

describe('leerEnergiaC3 (mes)', () => {
  it('totales, pct, ceros ordenados y líneas 1-6', async () => {
    const r = await leerEnergiaC3(JUL, true, AHORA);
    expect(r).toMatchObject({ modo: 'mes', loteId: null, soloLinea: null, verCostos: true, tarifaVigente: 650, desde: '2026-07-01T05:00:00.000Z' });
    expect(r.flujo.totalKwh).toBe(400);
    expect(r.flujo.lineas.map((l) => l.linea)).toEqual([1, 2, 3, 4, 5, 6]);
    expect(r.flujo.lineas[0]).toMatchObject({ kwh: 100, pct: 25, activa: true });
    expect(r.flujo.lineas[1]).toMatchObject({ kwh: 300, pct: 75 });
    expect(r.flujo.lineas[2]).toMatchObject({ kwh: null, pct: null });
    expect(r.flujo.lineas[3].activa).toBe(false);
    expect(r.flujo.ceros.map((c) => c.cero)).toEqual(['CERO-011', 'CERO-010', 'CERO-012']);
    expect(r.flujo.ceros[1]).toMatchObject({ linea: 2, caja: 'L2-C02', kwh: 300, horas: 20, enMarcha: true });
    expect(r.flujo.ceros[0].enMarcha).toBe(false);
    expect(r.flujo.ceros[2]).toMatchObject({ linea: 3, caja: 'L3-C01', kwh: null, horas: null });
    expect(r.informe[1]).toMatchObject({ kwh: 300, energiaCop: 195000, horasTecnico: null, manoObraCop: null, repuestosCop: null });
    expect(r.medidores[0]).toMatchObject({ codigo: 'MED-L1', lecturas: [] });
    expect(r.precios.productos).toEqual([]);
    expect(r.oportunidad).toHaveLength(6);
    expect(r.oportunidad[1].lote).toBe('L2-2607-01 · Gris');
    expect(r.oportunidad[1].cop).toBeNull();
    expect(r.lotes[0]).toMatchObject({ loteId: 158, hasta: '2026-07-21T13:00:00.000Z' });
  });

  it('equipos: todos los activos por tipo; sin corriente minada kwh null y no se excluye', async () => {
    const r = await leerEnergiaC3(JUL, true, AHORA);
    expect(r.equipos).toEqual([
      { tipo: 'CERO', codigo: 'CERO-010', nombre: 'CERO 10', linea: 2, kwh: 300, horas: 20, porLinea: [{ linea: 2, kwh: 300, horas: 20 }] },
      { tipo: 'CERO', codigo: 'CERO-011', nombre: 'CERO 11', linea: 1, kwh: 100, horas: 10, porLinea: [{ linea: 1, kwh: 100, horas: 10 }] },
      { tipo: 'CERO', codigo: 'CERO-099', nombre: 'CERO 99', linea: null, kwh: null, horas: null, porLinea: [] },
      { tipo: 'TRAMO', codigo: 'MT-001', nombre: 'Motor tramo 1', linea: 1, kwh: 12.5, horas: 0, porLinea: [{ linea: 0, kwh: 12.5, horas: 0 }] },
      { tipo: 'TRAMO', codigo: 'MT-002', nombre: 'Motor tramo 2', linea: 1, kwh: null, horas: null, porLinea: [] },
      { tipo: 'OTRO', codigo: 'BOMBA-1', nombre: 'Bomba', linea: null, kwh: null, horas: null, porLinea: [] },
    ]);
  });

  it('sin VER_COSTOS todo COP va en null', async () => {
    repo.leerOportunidad.mockResolvedValue([{ linea: 2, minutos: 60, piezas_min: 10, area_m2: 0.36, m2_perdidos: 216, cop: 1000, formato: '60x60' }]);
    repo.leerPrecioHora.mockResolvedValue(20000);
    repo.leerHorasTecnico.mockResolvedValue([{ linea: 2, horas: 2 }]);
    const r = await leerEnergiaC3(JUL, false, AHORA);
    expect(r.verCostos).toBe(false);
    expect(r.tarifaVigente).toBeNull();
    expect(r.precios.tarifas[0].copKwh).toBeNull();
    expect(r.informe[1]).toMatchObject({ kwh: 300, energiaCop: null, manoObraCop: null, repuestosCop: null, oportunidadCop: null, horasTecnico: 2 });
    expect(r.oportunidad[1]).toMatchObject({ m2Perdidos: 216, cop: null, copM2: null });
  });

  it('con costos: oportunidad y mano de obra', async () => {
    repo.leerOportunidad.mockResolvedValue([{ linea: 2, minutos: 60, piezas_min: 10, area_m2: 0.36, m2_perdidos: 200, cop: 1000, formato: '60x60' }]);
    repo.leerPrecioHora.mockResolvedValue(20000);
    repo.leerHorasTecnico.mockResolvedValue([{ linea: 2, horas: 2 }]);
    const r = await leerEnergiaC3(JUL, true, AHORA);
    expect(r.oportunidad[1]).toMatchObject({ minParados: 60, cop: 1000, copM2: 5 });
    expect(r.informe[1]).toMatchObject({ manoObraCop: 40000, oportunidadCop: 1000 });
  });

  it('sin período = mes del último lote; sin lotes = mes en curso', async () => {
    const r = await leerEnergiaC3({}, true, AHORA);
    expect(r.desde).toBe('2026-07-01T05:00:00.000Z');
    expect(r.hasta).toBe('2026-08-01T05:00:00.000Z');
    repo.leerUltimoLote.mockResolvedValue(null);
    expect((await leerEnergiaC3({}, true, AHORA)).desde).toBe('2026-12-01T05:00:00.000Z');
  });

  it('tarifa por mes: período a caballo de dos meses', async () => {
    repo.leerTarifas.mockResolvedValue([
      { desde: D('2026-07-01T00:00:00Z'), hasta: D('2026-07-31T00:00:00Z'), cop_kwh: 650, es_estimado: 0, fuente: null },
      { desde: D('2026-08-01T00:00:00Z'), hasta: null, cop_kwh: 700, es_estimado: 0, fuente: null },
    ]);
    repo.leerEnergia.mockResolvedValue({ ceros: [e(2, 10, 'CERO-010', 100, 3600)], otros: [] });
    const r = await leerEnergiaC3({ desde: '2026-07-15T05:00:00Z', hasta: '2026-08-15T05:00:00Z' }, true, AHORA);
    expect(repo.leerEnergia).toHaveBeenCalledTimes(2);
    expect(r.informe[1].kwh).toBe(200);
    expect(r.informe[1].energiaCop).toBe(100 * 650 + 100 * 700);
    expect(r.tarifaVigente).toBe(700);
  });
});

describe('horas, porLinea y horasPeriodo', () => {
  it('tramo con seg 300 y energía de 20 min: horas ×4; CERO sin factor', async () => {
    // 100 lecturas × 300 s = 8,33 h; potencia 1000 W en 300 s = 83,33 Wh por lectura (wh_ventana 8333); energía real 4× (20 min) = 33,33 kWh
    repo.leerEnergia.mockResolvedValue({
      ceros: [{ ...e(2, 10, 'CERO-010', 100, 3600), wh_ventana: 25000 }], // CERO con wh_ventana menor: no se corrige
      otros: [{ linea: 1, equipo_num: 200, kwh: 33.3333, seg_marcha: 30000, wh_ventana: 8333.3333 }],
    });
    const r = await leerEnergiaC3(JUL, true, AHORA);
    const mt = r.equipos!.find((q) => q.codigo === 'MT-001')!;
    expect(mt.horas).toBe(33.33);
    expect(mt.porLinea).toEqual([{ linea: 1, kwh: 33.333, horas: 33.33 }]);
    expect(r.equipos!.find((q) => q.codigo === 'CERO-010')).toMatchObject({ horas: 1, kwh: 100 });
  });
  it('factor nunca baja de 1 y wh_ventana 0 = factor 1', async () => {
    repo.leerEnergia.mockResolvedValue({ ceros: [], otros: [
      { linea: 1, equipo_num: 200, kwh: 1, seg_marcha: 3600, wh_ventana: 5000 },
      { linea: 1, equipo_num: 201, kwh: 50, seg_marcha: 3600, wh_ventana: 0 },
    ] });
    const r = await leerEnergiaC3(JUL, true, AHORA);
    expect(r.equipos!.find((q) => q.codigo === 'MT-001')!.horas).toBe(1);
    expect(r.equipos!.find((q) => q.codigo === 'MT-002')!.horas).toBe(1);
  });
  it('porLinea: un CERO en dos líneas', async () => {
    repo.leerEnergia.mockResolvedValue({ ceros: [e(1, 10, 'CERO-010', 40, 3600 * 5), e(2, 10, 'CERO-010', 60, 3600 * 7)], otros: [] });
    const r = await leerEnergiaC3(JUL, true, AHORA);
    const c = r.equipos!.find((q) => q.codigo === 'CERO-010')!;
    expect(c).toMatchObject({ kwh: 100, horas: 12 });
    expect(c.porLinea).toEqual([{ linea: 1, kwh: 40, horas: 5 }, { linea: 2, kwh: 60, horas: 7 }]);
  });
  it('horasPeriodo: mes cerrado completo y mes en curso recortado', async () => {
    expect((await leerEnergiaC3(JUL, true, AHORA)).flujo.horasPeriodo).toBe(744);
    repo.leerUltimoInstante.mockResolvedValue(D('2026-12-10T11:00:00Z'));
    const r = await leerEnergiaC3({ desde: '2026-12-01T05:00:00Z', hasta: '2027-01-01T05:00:00Z' }, true, AHORA);
    expect(r.flujo.horasPeriodo).toBe(222.08);
    repo.leerUltimoInstante.mockResolvedValue(null);
    expect((await leerEnergiaC3(JUL, true, AHORA)).flujo.horasPeriodo).toBeNull();
  });
});

describe('modo lote', () => {
  it('período del lote y solo su línea', async () => {
    repo.leerLote.mockResolvedValue(lote);
    const r = await leerEnergiaC3({ lote: '158' }, true, AHORA);
    expect(r).toMatchObject({ modo: 'lote', loteId: 158, soloLinea: 2, desde: '2026-07-01T19:05:00.000Z', hasta: '2026-07-21T13:00:00.000Z' });
    expect(repo.leerEnergia).toHaveBeenCalledWith(expect.any(Date), expect.any(Date), 2);
  });
  it('lote en curso termina ahora', async () => {
    repo.leerLote.mockResolvedValue({ ...lote, fin_real: null });
    expect((await leerEnergiaC3({ lote: '158' }, true, AHORA)).hasta).toBe(AHORA.toISOString());
  });
  it('lote inexistente 404 y no numérico 400', async () => {
    await expect(leerEnergiaC3({ lote: '999' }, true, AHORA)).rejects.toMatchObject({ status: 404 });
    await expect(leerEnergiaC3({ lote: 'abc' }, true, AHORA)).rejects.toMatchObject({ status: 400 });
  });
});

describe('lote recortado por período y sinLote', () => {
  it('lote con desde/hasta: [max(inicio,desde), min(fin,hasta)], modo lote y su línea', async () => {
    repo.leerLote.mockResolvedValue({ ...lote, inicio_real: D('2026-07-25T10:00:00Z'), fin_real: D('2026-08-10T10:00:00Z') });
    const r = await leerEnergiaC3({ lote: '158', desde: '2026-08-01T05:00:00Z', hasta: '2026-09-01T05:00:00Z' }, true, AHORA);
    expect(r).toMatchObject({ modo: 'lote', loteId: 158, soloLinea: 2, desde: '2026-08-01T05:00:00.000Z', hasta: '2026-08-10T10:00:00.000Z' });
    expect(r.sinLote).toBeUndefined();
    expect(repo.leerEnergiaLotes).not.toHaveBeenCalled();
    // el lote entero cabe dentro del período: no se recorta
    repo.leerLote.mockResolvedValue(lote);
    const r2 = await leerEnergiaC3({ lote: '158', desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z' }, true, AHORA);
    expect(r2).toMatchObject({ desde: '2026-07-01T19:05:00.000Z', hasta: '2026-07-21T13:00:00.000Z' });
  });
  it('intersección vacía 400 y desde sin hasta 400', async () => {
    repo.leerLote.mockResolvedValue(lote);
    await expect(leerEnergiaC3({ lote: '158', desde: '2026-08-01T05:00:00Z', hasta: '2026-09-01T05:00:00Z' }, true, AHORA)).rejects.toMatchObject({ status: 400, message: expect.stringMatching(/dentro del período/) });
    await expect(leerEnergiaC3({ lote: '158', desde: '2026-07-01T05:00:00Z' }, true, AHORA)).rejects.toMatchObject({ status: 400 });
  });
  it('kwhPeriodo por lote y sinLote: Σ lotes + sinLote = total de la línea', async () => {
    repo.leerEnergia.mockResolvedValue({ ceros: [e(2, 10, 'CERO-010', 300, 3600), e(1, 11, 'CERO-011', 100, 3600)], otros: [{ linea: 2, equipo_num: 200, kwh: 12.5 }] });
    repo.leerLotes.mockResolvedValue([lote, { ...lote, lote_id: 159, codigo: 'L2-2607-02', inicio_real: D('2026-07-22T00:00:00Z'), fin_real: D('2026-07-30T00:00:00Z') }]);
    repo.leerEnergiaLotes.mockResolvedValue([{ lote_id: 158, kwh: 200.123 }, { lote_id: 159, kwh: 100 }]);
    const r = await leerEnergiaC3(JUL, true, AHORA);
    expect(repo.leerEnergiaLotes).toHaveBeenCalledTimes(1);
    expect(r.lotes.map((l) => l.kwhPeriodo)).toEqual([200.123, 100]);
    expect(r.sinLote).toEqual([{ linea: 1, kwh: 100 }, { linea: 2, kwh: 12.377 }]);
    const total2 = r.equipos!.flatMap((q) => q.porLinea.filter((p) => p.linea === 2)).reduce((a, p) => a + p.kwh, 0);
    expect(200.123 + 100 + r.sinLote![1].kwh!).toBeCloseTo(total2, 3);
  });
  it('lote sin cruce con el período: kwhPeriodo null; diferencia de redondeo < 0,05 = 0', async () => {
    repo.leerEnergia.mockResolvedValue({ ceros: [e(2, 10, 'CERO-010', 300, 3600)], otros: [] });
    repo.leerLotes.mockResolvedValue([lote, { ...lote, lote_id: 160, linea: 2 }]);
    repo.leerEnergiaLotes.mockResolvedValue([{ lote_id: 158, kwh: 299.98 }]);
    const r = await leerEnergiaC3(JUL, true, AHORA);
    expect(r.lotes.map((l) => l.kwhPeriodo)).toEqual([299.98, null]);
    expect(r.sinLote).toEqual([{ linea: 2, kwh: 0 }]);
  });
});

describe('validación', () => {
  it.each([
    [{ desde: 'hoy', hasta: '2026-08-01' }],
    [{ desde: '2026-07-01' }],
    [{ desde: '2026-08-01', hasta: '2026-07-01' }],
    [{ desde: '2026-05-01', hasta: '2026-08-01' }],
    [{ desde: '2026-02-31', hasta: '2026-03-10' }],
  ])('400 %j', async (q) => {
    await expect(leerEnergiaC3(q, true, AHORA)).rejects.toMatchObject({ status: 400 });
  });
  it('helpers', () => {
    expect(puedeVerCostos(['X'])).toBe(true);
    expect(puedeVerCostos(undefined)).toBe(false);
    expect(segmentosPorMes(D('2026-07-01T05:00:00Z'), D('2026-08-01T05:00:00Z'))).toHaveLength(1);
    expect(tarifaDelDia([], D('2026-07-01'))).toBeNull();
  });
});

describe('HTTP', () => {
  const app = createApp();
  const token = jwt.sign({ userId: '11111111-1111-1111-1111-111111111111', username: 'u', email: null, rol: ['TECNICO'] }, process.env.JWT_SECRET as string, { expiresIn: '1h' });
  it('401 sin sesión', async () => {
    expect((await request(app).get('/api/energia/c3')).status).toBe(401);
  });
  it('200, 400 y 404 con sesión', async () => {
    const ok = await request(app).get('/api/energia/c3').query(JUL).set('Authorization', `Bearer ${token}`);
    expect(ok.status).toBe(200);
    expect(ok.body.flujo.totalKwh).toBe(400);
    const mal = await request(app).get('/api/energia/c3').query({ desde: 'x', hasta: 'y' }).set('Authorization', `Bearer ${token}`);
    expect(mal.status).toBe(400);
    expect(mal.body.error).toMatch(/ISO/);
    expect((await request(app).get('/api/energia/c3').query({ lote: '999' }).set('Authorization', `Bearer ${token}`)).status).toBe(404);
  });
});

describe('medidorPorMes', () => {
  const D = (x: string) => new Date(`${x}T00:00:00Z`);
  it('suma las semanas del mes y reparte por días la que cruza; fuera de los meses pedidos no cuenta', () => {
    const r = medidorPorMes([
      { desde: D('2026-07-01'), hasta: D('2026-07-28'), kwh: 2700 },
      { desde: D('2026-07-28'), hasta: D('2026-08-04'), kwh: 700 },
      { desde: D('2026-08-04'), hasta: D('2026-09-01'), kwh: 2800 },
      { desde: D('2026-09-01'), hasta: D('2026-09-08'), kwh: 999 },
    ], '2026-07', '2026-08');
    expect(r).toEqual([{ mes: '2026-07', kwh: 3100 }, { mes: '2026-08', kwh: 3100 }]);
  });
  it('lectura sin kWh o sin días no cuenta', () => {
    expect(medidorPorMes([{ desde: D('2026-07-01'), hasta: D('2026-07-08'), kwh: null }, { desde: D('2026-07-08'), hasta: D('2026-07-08'), kwh: 5 }], '2026-07', '2026-07')).toEqual([]);
  });
});
