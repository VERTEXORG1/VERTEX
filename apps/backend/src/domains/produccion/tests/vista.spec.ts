import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';

const repo = vi.hoisted(() => ({
  leerLotes: vi.fn(), leerLotesPrograma: vi.fn(), leerLotesHeredados: vi.fn(), leerLoteMes: vi.fn(), leerCierres: vi.fn(), leerTramosM2: vi.fn(), leerM2Abiertos: vi.fn(), leerM2Corridas: vi.fn(),
  leerInicioUltimoLote: vi.fn(), leerLote: vi.fn(), leerLecturasPeriodo: vi.fn(), leerHuellaLotes: vi.fn(async () => 'x'), leerTramosLote: vi.fn(), leerDetalleCeros: vi.fn(),
  leerDiasPiezas: vi.fn(), leerPiezasLote: vi.fn(), leerCalendario: vi.fn(), leerPiezas: vi.fn(), leerPrograma: vi.fn(), mesCerrado: vi.fn(), leerCatalogo: vi.fn(), leerSiguientesMes: vi.fn(),
}));
vi.mock('../vista.repository', () => repo);
const energiaRepo = vi.hoisted(() => ({ leerEnergia: vi.fn(), leerEnergiaLotes: vi.fn() }));
vi.mock('../../energia/energia.repository', async (importOriginal) => ({ ...(await importOriginal<object>()), ...energiaRepo }));

import { vaciarLecturas } from '../lecturasMemoria';
import { createApp } from '../../../app';
import { m2DelLote, cerosDe, estadoDominante, leerDetalleLote, leerProduccion, recortarCalendario, repartirM2, resolverPeriodo, unirCeros, ventanaDe } from '../vista.service';

const D = (s: string) => new Date(s);
const AHORA = D('2026-07-15T12:00:00Z');
const DESDE = '2026-07-01T05:00:00Z';
const HASTA = '2026-08-01T05:00:00Z';
const lote = (extra: object = {}) => ({
  lote_id: 158, codigo: 'L2-2607-01', linea: 2, producto: 'Itria gris', formato: '60×60', estado: 'TERMINADO',
  inicio_prog: D('2026-07-01T19:00:00Z'), fin_prog: D('2026-07-21T13:02:00Z'), inicio_real: D('2026-07-01T19:05:00Z'), fin_real: D('2026-07-21T13:00:00Z'),
  m2_programados: 180000, fin_tentativo: D('2026-07-21T13:02:00Z'), m2_stock: 9000, umbral_pct: 10, m2_esperados: 198000, duracion_estimada_h: 474.04,
  tramo_abierto_id: null, ...extra,
});
const mes = { lote_id: 158, mes: D('2026-07-01T00:00:00Z'), m2: 180000, kwh: 2435.803 };
const cierre = {
  lote_id: 158, version: 1, corrige_motivo: null,
  m2_censado: 180000,
  m2_digitado_primera: 162000, m2_digitado_segunda: 16200, m2_digitado_rotura: 1800,
  kwh_ceros: 2435.803, cerrado_en: D('2026-07-21T14:00:00Z'),
};
const cal = (linea: number, estado: string, desde = '2026-07-01T05:00:00Z', hasta: string | null = null) =>
  ({ linea, desde: D(desde), hasta: hasta ? D(hasta) : null, estado, motivo: null });

const CEROS_LOTE = [
  { lote_id: 158, cero: 'CERO-033', kwh: 395.369, seg_marcha: 7200 }, { lote_id: 158, cero: 'CERO-010', kwh: 442.591, seg_marcha: 3600 },
  { lote_id: 158, cero: 'CERO-099', kwh: null, seg_marcha: null },
  { lote_id: 158, cero: 'CERO-098', kwh: 0, seg_marcha: 0 },
];
const lecturasCon = (lotes: { lote_id: number; kwh: number }[]) => ({ lineas: [{ linea: 2, kwh: 2500 }], lotes, ceros: CEROS_LOTE });

beforeEach(() => {
  Object.values(repo).forEach((m) => m.mockReset());
  repo.leerLotes.mockResolvedValue([lote()]);
  repo.leerLotesPrograma.mockResolvedValue([lote()]);
  repo.leerSiguientesMes.mockResolvedValue([]);
  repo.leerLotesHeredados.mockResolvedValue([]);
  repo.leerCatalogo.mockResolvedValue({ productos: [{ id: 1, nombre: 'P', formatos: [2] }], formatos: [{ id: 2, nombre: '60x60', area: 0.36 }] });
  repo.leerLoteMes.mockResolvedValue([mes]);
  repo.leerCierres.mockResolvedValue([cierre]);
  repo.leerTramosM2.mockResolvedValue([]);
  repo.leerM2Abiertos.mockResolvedValue([]);
  repo.leerCalendario.mockResolvedValue([cal(1, 'APAGADA_PROGRAMA'), cal(2, 'ACTIVA'), cal(4, 'APAGADA_PROGRAMA')]);
  repo.leerPiezas.mockResolvedValue([{ linea: 2, piezas: 1000, lecturas_con_piezas: 100 }]);
  repo.leerPrograma.mockResolvedValue({
    programa_id: 25, mes: D('2026-07-01T00:00:00Z'), estado: 'CONFIRMADO', confirmado_en: D('2026-06-26T17:00:00Z'),
    fecha_lanzamiento: D('2026-06-26T00:00:00Z'), turnos_dia: 3, horas_turno: 8, rendimiento_pct: 85, m2_total: 180000,
  });
  repo.mesCerrado.mockResolvedValue(false);
  repo.leerInicioUltimoLote.mockResolvedValue(null);
  repo.leerLote.mockResolvedValue(lote());
  repo.leerPiezasLote.mockResolvedValue({ piezas_lote: 1000, piezas_ventana: 400, lecturas_ventana: 10 });
  // Línea 2 en julio: CEROS 2400 + tramos 100 = 2500 kWh; el lote 158 tiene 2435,803 dentro
  energiaRepo.leerEnergia.mockReset();
  energiaRepo.leerEnergia.mockResolvedValue({ ceros: [{ linea: 2, equipo_num: 1, codigo: 'CERO-010', kwh: 2400, seg_marcha: 1, ventanas: 1 }], otros: [{ linea: 2, equipo_num: 2, kwh: 100 }] });
  energiaRepo.leerEnergiaLotes.mockReset();
  energiaRepo.leerEnergiaLotes.mockResolvedValue([{ lote_id: 158, kwh: 2435.803 }]);
  // Período alineado a meses: los mismos kWh de línea y de lote, más los CEROS, en una sola consulta
  vaciarLecturas();
  repo.leerLecturasPeriodo.mockImplementation(async () => lecturasCon([{ lote_id: 158, kwh: 2435.803 }]));
  repo.leerTramosLote.mockResolvedValue([{ numero: 1, formato: '60×60', inicio_real: D('2026-07-01T19:05:00Z'), fin_real: null }]);
  repo.leerDetalleCeros.mockResolvedValue({
    cerosLote: [
      { lote_id: 158, cero: 'CERO-033', kwh: 395.369, seg_marcha: 7200 }, { lote_id: 158, cero: 'CERO-010', kwh: 442.591, seg_marcha: 3600 },
      { lote_id: 158, cero: 'CERO-099', kwh: null, seg_marcha: null },
    ],
    ceros: [
      { cero: 'CERO-A', caja: 'L2-C01', energia_wh: 1000, seg_marcha: 7200, arranques: 2 }, { cero: 'CERO-B', caja: null, energia_wh: 5000, seg_marcha: null, arranques: null },
    ],
    diasKwh: [{ dia: '2026-07-01', energia_wh: 2000 }, { dia: '2026-07-02', energia_wh: 500 }],
  });
  repo.leerDiasPiezas.mockResolvedValue([{ dia: '2026-07-01', piezas: 100, lecturas_con_piezas: 10, m2: 36 }, { dia: '2026-07-03', piezas: 50, lecturas_con_piezas: 0, m2: 18 }]);
});

describe('validación del período', () => {
  it('sin período = mes en curso de Colombia', () => {
    expect(resolverPeriodo({}, AHORA)).toEqual({ desde: D(DESDE), hasta: D(HASTA) });
    // 1 de julio 02:00 UTC todavía es 30 de junio en Colombia
    expect(resolverPeriodo({}, D('2026-07-01T02:00:00Z')).desde).toEqual(D('2026-06-01T05:00:00Z'));
  });
  it.each([
    [{ desde: 'x', hasta: HASTA }, /ISO/],
    [{ desde: DESDE }, /juntos/],
    [{ desde: HASTA, hasta: DESDE }, /posterior/],
    [{ desde: '2026-05-01T00:00:00Z', hasta: '2026-08-01T00:00:00Z' }, /62/],
    [{ desde: '2026-02-31T00:00:00Z', hasta: HASTA }, /válida/],
  ])('400 con mensaje en español %#', async (e, msg) => {
    await expect(leerProduccion(e, AHORA)).rejects.toMatchObject({ status: 400, message: expect.stringMatching(msg) });
  });
});

describe('cálculos', () => {
  it('fila L2 de julio: m2 del cierre, kwh, kwh/m2, ppm y avance', async () => {
    const r = await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA);
    expect(r.meses).toEqual(['2026-07']);
    const l2 = r.flujo.filas[1];
    expect(l2).toMatchObject({ linea: 2, activa: true, estadoCalendario: 'ACTIVA', formato: '60×60', m2: [162000, 16200, 1800], m2Total: 180000, kwh: 2500, ppm: 2 });
    expect(l2.kwhPorM2).toBeCloseTo(2500 / 180000, 8);
    expect(l2.lote).toMatchObject({ loteId: 158, avancePct: 100, producto: 'Itria gris' });
    expect(r.flujo.filas).toHaveLength(6);
    expect(r.flujo.filas[0]).toMatchObject({ estadoCalendario: 'APAGADA_PROGRAMA', activa: false, lote: null, m2: null, m2Total: null, kwh: null, kwhPorM2: null, ppm: null });
    expect(r.flujo.filas[2]).toMatchObject({ estadoCalendario: 'ACTIVA', lote: null });
    expect(r.flujo.m2Total).toBe(180000);
    expect(r.flujo.kwhPorM2Prom).toBeCloseTo(2500 / 180000, 8);
    expect(r.flujo.mesCerrado).toBe(false);
    expect(r.modificaciones).toEqual([]);
  });

  it('sin cierre: tramos; sin tramos: m2 de LoteMes; avance acotado; programados 0 -> null', async () => {
    repo.leerCierres.mockResolvedValue([]);
    repo.leerTramosM2.mockResolvedValue([{ lote_id: 158, primera: 100, segunda: 50, rotura: null }]);
    let l2 = (await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA)).flujo.filas[1];
    expect(l2.m2).toEqual([100, 50, null]);
    expect(l2.m2Total).toBe(150);
    repo.leerTramosM2.mockResolvedValue([]);
    l2 = (await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA)).flujo.filas[1];
    expect(l2.m2).toEqual([180000, null, null]);
    // Terminado dentro del período = 100 aunque no tenga m² programados; si sigue, sin programados no hay avance
    repo.leerLotes.mockResolvedValue([lote({ m2_programados: 0 })]);
    l2 = (await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA)).flujo.filas[1];
    expect(l2.lote?.avancePct).toBe(100);
    repo.leerLotes.mockResolvedValue([lote({ m2_programados: 0, fin_real: null })]);
    l2 = (await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA)).flujo.filas[1];
    expect(l2.lote?.avancePct).toBeNull();
    repo.leerLoteMes.mockResolvedValue([]);
    l2 = (await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA)).flujo.filas[1];
    expect(l2).toMatchObject({ m2: [null, null, null], m2Total: null, kwhPorM2: null });
  });

  it('kwhPorM2 null si m2Total = 0; ppm null sin lecturas', async () => {
    repo.leerLoteMes.mockResolvedValue([{ ...mes, m2: 0 }]);
    repo.leerCierres.mockResolvedValue([]);
    repo.leerPiezas.mockResolvedValue([]);
    const l2 = (await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA)).flujo.filas[1];
    expect(l2).toMatchObject({ m2Total: 0, kwhPorM2: null, ppm: null });
  });

  it('mes cerrado solo si todos los meses del período lo están; período de dos meses', async () => {
    repo.mesCerrado.mockResolvedValueOnce(true).mockResolvedValueOnce(false);
    const r = await leerProduccion({ desde: '2026-07-10T00:00:00Z', hasta: '2026-08-10T00:00:00Z' }, AHORA);
    expect(r.meses).toEqual(['2026-07', '2026-08']);
    expect(r.flujo.mesCerrado).toBe(false);
  });

  it('catálogo con formatos por producto y siguientesMes (mes siguiente, todas las líneas)', async () => {
    repo.leerSiguientesMes.mockResolvedValue([lote({ lote_id: 200, codigo: 'L-200', linea: 3, estado: 'PROGRAMADO', inicio_vigente: D('2026-08-02T00:00:00Z'), inicio_prog: D('2026-08-05T00:00:00Z') })]);
    const r = await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA);
    expect(r.catalogo.productos[0]).toEqual({ id: 1, nombre: 'P', formatos: [2] });
    expect(r.siguientesMes).toEqual([{ loteId: 200, codigo: 'L-200', linea: 3, producto: expect.any(String), formato: expect.any(String), desde: '2026-08-02T00:00:00.000Z' }]);
    const [ini, fin] = repo.leerSiguientesMes.mock.calls[0] as Date[];
    expect([ini.toISOString(), fin.toISOString()]).toEqual(['2026-08-01T05:00:00.000Z', '2026-09-01T05:00:00.000Z']);
    repo.leerSiguientesMes.mockResolvedValue([]);
    repo.leerLotesHeredados.mockResolvedValue([]);
    expect((await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA)).siguientesMes).toEqual([]);
  });

  it('lote de «Lotes y cierre» y programa', async () => {
    const r = await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA);
    expect(r.lotes[0]).toMatchObject({ loteId: 158, linea: 2, m2Censados: 180000, m2Digitados: 180000, censado: 180000, digitado: [162000, 16200, 1800], version: 1, kwhCeros: 2435.803 });
    expect(r.programa).toMatchObject({ programaId: 25, mes: '2026-07', fechaLanzamiento: '2026-06-26', turnosDia: 3 });
    expect(r.programa?.filas[0]).toMatchObject({ loteId: 158, m2Meta: 180000, ppm: null });
    repo.leerPrograma.mockResolvedValue(null);
    expect((await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA)).programa).toBeNull();
  });

  it('m² de primera, segunda y rotura del cierre en lotes y programa (null sin cierre)', async () => {
    const r = await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA);
    expect(r.lotes[0]).toMatchObject({ m2Primera: 162000, m2Segunda: 16200, m2Rotura: 1800 });
    expect(r.programa?.filas[0]).toMatchObject({ m2Primera: 162000, m2Segunda: 16200, m2Rotura: 1800, m2Esperados: 198000, umbralPct: 10 });
    repo.leerCierres.mockResolvedValue([]);
    const s = await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA);
    expect(s.lotes[0]).toMatchObject({ m2Primera: null, m2Segunda: null, m2Rotura: null });
    expect(s.programa?.filas[0]).toMatchObject({ m2Primera: null, m2Segunda: null, m2Rotura: null });    repo.leerM2Corridas.mockResolvedValue([{ lote_id: s.programa!.filas[0].loteId, primera: 65000, segunda: 680, rotura: 0 }]);
    const t = await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA);
    expect(t.programa?.filas[0]).toMatchObject({ m2Primera: 65000, m2Segunda: 680, m2Rotura: 0 });
    repo.leerM2Corridas.mockResolvedValue([]);
  });
});

describe('m² del lote en curso (D-18)', () => {
  const mes = [{ lote_id: 1, mes: new Date('2026-12-01T00:00:00Z'), m2: 23439.06, kwh: null }];
  it('usa las piezas desde la hora de inicio, no los días completos', () => {
    expect(m2DelLote(undefined, undefined, mes, 21305.34)).toEqual([21305.34, null, null]);
    expect(m2DelLote(undefined, undefined, mes)).toEqual([23439.06, null, null]);
  });
  it('lo registrado en los tramos manda sobre el cálculo', () => {
    expect(m2DelLote(undefined, { lote_id: 1, primera: 100, segunda: 5, rotura: null }, mes, 21305.34)).toEqual([100, 5, null]);
  });
});

describe('calendario', () => {
  const desde = D(DESDE);
  const hasta = D(HASTA);
  it('estado dominante por tiempo cubierto; sin filas = ACTIVA', () => {
    const filas = [cal(3, 'PARO_PROGRAMADO', '2026-07-01T05:00:00Z', '2026-07-10T05:00:00Z'), cal(3, 'ACTIVA', '2026-07-10T05:00:00Z')];
    expect(estadoDominante(filas, 3, desde, hasta)).toBe('ACTIVA');
    expect(estadoDominante([cal(3, 'PARO_PROGRAMADO', '2026-07-01T05:00:00Z', '2026-07-20T05:00:00Z'), cal(3, 'ACTIVA', '2026-07-20T05:00:00Z')], 3, desde, hasta)).toBe('PARO_PROGRAMADO');
    expect(estadoDominante([], 5, desde, hasta)).toBe('ACTIVA');
  });
  it('recorta al mes de hasta; hasta NULL = fin del mes; diasMes', async () => {
    const t = recortarCalendario([cal(1, 'APAGADA_PROGRAMA', '2026-06-15T05:00:00Z', null), cal(2, 'ACTIVA', '2026-07-05T05:00:00Z', '2026-09-01T05:00:00Z')], desde, hasta);
    expect(t[0]).toMatchObject({ linea: 1, desde: D(DESDE).toISOString(), hasta: D(HASTA).toISOString() });
    expect(t[1]).toMatchObject({ linea: 2, desde: '2026-07-05T05:00:00.000Z', hasta: '2026-08-01T05:00:00.000Z' });
    const r = await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA);
    expect(r.calendario).toMatchObject({ mes: '2026-07', diasMes: 31 });
    expect(r.calendario.tramos).toHaveLength(3);
  });
});

describe('GET /api/produccion/vista', () => {
  const app = createApp();
  const token = (rol: string[]) =>
    `Bearer ${jwt.sign({ userId: '11111111-1111-1111-1111-111111111111', username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`;
  it('sin sesión 401; con cualquier rol autenticado 200; período inválido 400', async () => {
    expect((await request(app).get('/api/produccion/vista')).status).toBe(401);
    const ok = await request(app).get('/api/produccion/vista').query({ desde: DESDE, hasta: HASTA }).set('Authorization', token(['GERENTE']));
    expect(ok.status).toBe(200);
    expect(ok.body.flujo.filas).toHaveLength(6);
    const mal = await request(app).get('/api/produccion/vista').query({ desde: HASTA, hasta: DESDE }).set('Authorization', token(['GERENTE']));
    expect(mal.status).toBe(400);
    expect(mal.body.error).toMatch(/posterior/);
  });
});

describe('período por defecto y ceros', () => {
  it('sin período: mes del último lote; sin lotes, el mes en curso', async () => {
    expect(resolverPeriodo({}, D('2026-12-10T12:00:00Z'), D('2026-07-01T19:05:00Z'))).toEqual({ desde: D(DESDE), hasta: D(HASTA) });
    repo.leerInicioUltimoLote.mockResolvedValue(D('2026-07-21T00:00:00Z'));
    expect((await leerProduccion({}, D('2026-12-10T12:00:00Z'))).meses).toEqual(['2026-07']);
    repo.leerInicioUltimoLote.mockResolvedValue(null);
    expect((await leerProduccion({}, D('2026-12-10T12:00:00Z'))).meses).toEqual(['2026-12']);
  });
  it('ceros del lote que marcharon (sin 0 h ni nulos), por kWh desc, horas = seg/3600', async () => {
    expect(cerosDe(CEROS_LOTE, 158)).toEqual([
      { cero: 'CERO-010', kwh: 442.591, horas: 1 }, { cero: 'CERO-033', kwh: 395.369, horas: 2 },
    ]);
    const l2 = (await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA)).flujo.filas[1];
    expect(l2.lote?.ceros.map((c) => c.cero)).toEqual(['CERO-010', 'CERO-033']);
  });
  it('la lista pide los CEROS solo de los lotes elegidos por línea', async () => {
    await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA);
    expect(repo.leerLecturasPeriodo).toHaveBeenCalledTimes(1);
    expect(repo.leerLecturasPeriodo).toHaveBeenCalledWith(D(DESDE), D(HASTA), AHORA, [158]);
    // La energía ya viene ahí: no se recorren las lecturas otra vez
    expect(energiaRepo.leerEnergia).not.toHaveBeenCalled();
    expect(energiaRepo.leerEnergiaLotes).not.toHaveBeenCalled();
  });
});

describe('kWh de CEROS del mes y traslado entre meses', () => {
  const SEP_D = '2026-09-01T05:00:00Z';
  const SEP_H = '2026-10-01T05:00:00Z';
  const cruzado = lote({
    lote_id: 210, codigo: 'L2-2608-04', inicio_prog: D('2026-08-30T11:45:00Z'), fin_prog: D('2026-09-07T11:45:00Z'),
    inicio_real: D('2026-08-30T11:45:00Z'), fin_real: D('2026-09-07T11:45:00Z'),
  });
  const cierre210 = { ...cierre, lote_id: 210, kwh_ceros: 925.906 };
  const cerosSep = [
    { lote_id: 210, cero: 'CERO-029', kwh: 181.933, seg_marcha: 1 }, { lote_id: 210, cero: 'CERO-053', kwh: 213.972, seg_marcha: 1 },
    { lote_id: 210, cero: 'CERO-060', kwh: 139.872, seg_marcha: 1 }, { lote_id: 210, cero: 'CERO-069', kwh: 178.166, seg_marcha: 1 },
  ];
  it('lote de un solo mes: kwhMes = Σ CEROS; sin traslado', async () => {
    const l = (await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA)).lotes[0];
    expect(l.kwhMes).toBeCloseTo(837.96, 3);
    expect(l.kwhTraslado).toBeNull();
    expect(l.trasladoMeses).toEqual([]);
  });
  it('lote que cruza de mes con cierre: kwhMes + kwhTraslado = kwh_ceros, y mes anterior', async () => {
    repo.leerLotes.mockResolvedValue([cruzado]);
    repo.leerCierres.mockResolvedValue([cierre210]);
    repo.leerLecturasPeriodo.mockResolvedValue({ lineas: [{ linea: 2, kwh: 3000 }], lotes: [{ lote_id: 210, kwh: 3229.039 }], ceros: cerosSep });
    const l = (await leerProduccion({ desde: SEP_D, hasta: SEP_H }, AHORA)).lotes[0];
    expect(l.kwhMes).toBeCloseTo(713.943, 3);
    expect(l.kwhTraslado).toBeCloseTo(211.963, 3);
    expect(l.kwhMes! + l.kwhTraslado!).toBeCloseTo(925.906, 3);
    expect(l.trasladoMeses).toEqual(['2026-08']);
    expect(repo.leerLecturasPeriodo).toHaveBeenCalledTimes(1);
    expect(repo.leerDetalleCeros).not.toHaveBeenCalled();
  });
  it('CERO con lectura y 0 h no se lista ni cambia kwhMes/kwhTraslado', async () => {
    repo.leerLotes.mockResolvedValue([cruzado]);
    repo.leerCierres.mockResolvedValue([cierre210]);
    const conCero = [...cerosSep, { lote_id: 210, cero: 'CERO-001', kwh: 0, seg_marcha: 0 }];
    repo.leerLecturasPeriodo.mockResolvedValue({ lineas: [{ linea: 2, kwh: 3000 }], lotes: [{ lote_id: 210, kwh: 3229.039 }], ceros: conCero });
    const l = (await leerProduccion({ desde: SEP_D, hasta: SEP_H }, AHORA)).lotes[0];
    expect(l.kwhMes).toBeCloseTo(713.943, 3);
    expect(l.kwhTraslado).toBeCloseTo(211.963, 3);
    const fila = (await leerProduccion({ desde: SEP_D, hasta: SEP_H }, AHORA)).flujo.filas.find((f) => f.lote?.codigo === 'L2-2608-04');
    if (fila) expect(fila.lote!.ceros.map((c) => c.cero)).not.toContain('CERO-001');
  });
  it('lote que cruza sin cierre: el total sale de lote_equipo_mes (una consulta por ese lote)', async () => {
    repo.leerLotes.mockResolvedValue([{ ...cruzado, estado: 'EN_CURSO', fin_real: null }]);
    repo.leerCierres.mockResolvedValue([]);
    repo.leerLecturasPeriodo.mockResolvedValue({ lineas: [], lotes: [], ceros: cerosSep });
    repo.leerDetalleCeros.mockResolvedValue({ cerosLote: [{ lote_id: 210, cero: 'X', kwh: 900, seg_marcha: 1 }], ceros: [], diasKwh: [] });
    const l = (await leerProduccion({ desde: SEP_D, hasta: SEP_H }, D('2026-09-05T12:00:00Z'))).lotes[0];
    expect(l.kwhTraslado).toBeCloseTo(900 - 713.943, 3);
    expect(l.trasladoMeses).toEqual(['2026-08']);
    expect(l.kwhCeros).toBeNull();
  });
});

describe('detalle de lote', () => {
  it('tramos, ceros, días (kWh = Wh/1000, ppm)', async () => {
    const d = await leerDetalleLote('158', { desde: DESDE, hasta: HASTA }, AHORA);
    expect(d.lote).toMatchObject({ loteId: 158, linea: 2, inicio: '2026-07-01T19:05:00.000Z', m2Programados: 180000, avancePct: 100 });
    expect(d.tramos).toEqual([{ numero: 1, formato: '60×60', inicio: '2026-07-01T19:05:00.000Z', fin: null }]);
    // CERO-B no tiene horas de marcha: no se lista (solo cuentan los CEROS que marcharon)
    expect(d.ceros).toEqual([{ cero: 'CERO-A', caja: 'L2-C01', kwh: 1, horas: 2, arranques: 2 }]);
    expect(d.dias).toEqual([
      { dia: '2026-07-01', piezas: 100, m2: 36, kwh: 2, ppm: 2 },
      { dia: '2026-07-02', piezas: null, m2: null, kwh: 0.5, ppm: null },
      { dia: '2026-07-03', piezas: 50, m2: 18, kwh: null, ppm: null },
    ]);
    // ventana = período ∩ lote
    expect(repo.leerDiasPiezas).toHaveBeenCalledWith(158, 2, D('2026-07-01T19:05:00Z'), D('2026-07-21T13:00:00Z'));
    // una sola evaluación de las funciones de SQL para los tres resultados de CEROS
    expect(repo.leerDetalleCeros).toHaveBeenCalledTimes(1);
    expect(repo.leerDetalleCeros.mock.calls[0][5]).toEqual({ desde: D('2026-07-01T19:05:00Z'), hasta: D('2026-07-21T13:00:00Z') });
    expect(d.lote.ceros.map((c) => c.cero)).toEqual(['CERO-010', 'CERO-033']);
  });
  it('404 sin lote; 400 con id o período inválido; lote fuera del período sin días', async () => {
    repo.leerLote.mockResolvedValue(null);
    await expect(leerDetalleLote('9', { desde: DESDE, hasta: HASTA }, AHORA)).rejects.toMatchObject({ status: 404 });
    await expect(leerDetalleLote('abc', {}, AHORA)).rejects.toMatchObject({ status: 400 });
    await expect(leerDetalleLote('158', { desde: HASTA, hasta: DESDE }, AHORA)).rejects.toMatchObject({ status: 400 });
    repo.leerLote.mockResolvedValue(lote());
    repo.leerDetalleCeros.mockResolvedValue({ cerosLote: [], ceros: [], diasKwh: [] }); // sin ventana el SQL (@hay = 0) devuelve vacío
    const d = await leerDetalleLote('158', { desde: '2026-09-01T05:00:00Z', hasta: '2026-10-01T05:00:00Z' }, AHORA);
    expect(d.dias).toEqual([]);
    expect(repo.leerDiasPiezas).not.toHaveBeenCalled();
    expect(repo.leerDetalleCeros.mock.calls[0][5]).toBeNull();
  });
  it('HTTP: 200 y 404', async () => {
    const app = createApp();
    const tk = `Bearer ${jwt.sign({ userId: '11111111-1111-1111-1111-111111111111', username: 'u', email: null, rol: ['GERENTE'] }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`;
    expect((await request(app).get('/api/produccion/vista/lote/158').query({ desde: DESDE, hasta: HASTA }).set('Authorization', tk)).status).toBe(200);
    repo.leerLote.mockResolvedValue(null);
    expect((await request(app).get('/api/produccion/vista/lote/158').set('Authorization', tk)).status).toBe(404);
  });
});

describe('lotes del período, m² repartidos y kWh de la línea', () => {
  const AHORA2 = D('2026-07-25T12:00:00Z');
  const lote159 = lote({
    lote_id: 159, codigo: 'L2-2607-02', producto: 'Itria beige', inicio_prog: D('2026-07-21T13:00:00Z'), inicio_real: D('2026-07-21T13:00:00Z'),
    fin_prog: D('2026-08-10T00:00:00Z'), fin_real: null, estado: 'EN_CURSO', m2_programados: 100000,
  });
  const mes159 = { lote_id: 159, mes: D('2026-07-01T00:00:00Z'), m2: 40000, kwh: 500 };
  beforeEach(() => {
    repo.leerLotes.mockResolvedValue([lote(), lote159]);
    repo.leerLoteMes.mockResolvedValue([mes, mes159]);
    repo.leerLote.mockImplementation(async (id: number) => ([lote(), lote159].find((l) => l.lote_id === id) ?? null));
    energiaRepo.leerEnergiaLotes.mockResolvedValue([{ lote_id: 158, kwh: 2435.803 }, { lote_id: 159, kwh: 400 }]);
    repo.leerLecturasPeriodo.mockResolvedValue(lecturasCon([{ lote_id: 158, kwh: 2435.803 }, { lote_id: 159, kwh: 400 }]));
  });

  it('lote entero: factor 1 exacto y sin consultar piezas; suma de la línea, sinLoteKwh y lote nombrado = el primero', async () => {
    const r = await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA2);
    const l2 = r.flujo.filas[1];
    expect(l2.lotesMes.map((x) => x.loteId)).toEqual([158, 159]);
    expect(l2.lotesMes[0]).toMatchObject({ m2: [162000, 16200, 1800], m2Total: 180000, kwh: 2435.803, avance: 100, desde: '2026-07-01T19:05:00.000Z', hasta: '2026-07-21T13:00:00.000Z' });
    expect(l2.lotesMes[1]).toMatchObject({ m2: [40000, null, null], m2Total: 40000, kwh: 400, avance: 40, hasta: '2026-08-01T05:00:00.000Z' });
    expect(repo.leerPiezasLote).not.toHaveBeenCalled();
    expect(l2.lote).toMatchObject({ loteId: 158, avancePct: 100 });
    expect(l2).toMatchObject({ m2Total: 220000, kwh: 2500, loteElegidoId: null });
    expect(l2.m2).toEqual([202000, 16200, 1800]);
    expect(l2.kwhPorM2).toBeCloseTo(2500 / 220000, 8);
    expect(l2.sinLoteKwh).toBeCloseTo(2500 - 2435.803 - 400, 6); // -335,803: la línea es menor que la suma de sus lotes
    expect(r.flujo.m2Total).toBe(220000);
    expect(r.flujo.kwhTotal).toBe(2500);
  });

  it('sinLoteKwh: |x| < 0,05 → 0; sin energía de la línea → null', async () => {
    repo.leerLecturasPeriodo.mockResolvedValue(lecturasCon([{ lote_id: 158, kwh: 2000 }, { lote_id: 159, kwh: 499.98 }]));
    expect((await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA2)).flujo.filas[1].sinLoteKwh).toBe(0);
    expect((await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA2)).flujo.filas[0].sinLoteKwh).toBeNull();
  });

  it('lote cruzado: m² del cierre × piezas dentro ÷ piezas del lote (igual en primera, segunda y rotura)', async () => {
    // Período 1–11 de julio: el lote 158 tiene el 40 % de sus piezas ahí
    const r = await leerProduccion({ desde: DESDE, hasta: '2026-07-11T05:00:00Z' }, AHORA2);
    const x = r.flujo.filas[1].lotesMes.find((l) => l.loteId === 158)!;
    expect(x.m2[0]).toBeCloseTo(64800, 6);
    expect(x.m2[1]).toBeCloseTo(6480, 6);
    expect(x.m2[2]).toBeCloseTo(720, 6);
    expect(x.m2Total).toBeCloseTo(72000, 6);
    expect(x).toMatchObject({ desde: '2026-07-01T19:05:00.000Z', hasta: '2026-07-11T05:00:00.000Z' });
    const [lid, linea, ini, , desde, hasta] = repo.leerPiezasLote.mock.calls[0];
    expect([lid, linea, ini, desde, hasta]).toEqual([158, 2, D('2026-07-01T19:05:00Z'), D('2026-07-01T19:05:00Z'), D('2026-07-11T05:00:00Z')]);
  });

  it('el reparto cierra: lo de dos períodos seguidos suma el cierre', async () => {
    repo.leerPiezasLote.mockImplementation(async (_i: number, _l: number, _a: Date, _b: Date, _d: Date, hasta: Date) =>
      hasta.getTime() === D('2026-07-11T05:00:00Z').getTime() ? { piezas_lote: 1000, piezas_ventana: 300, lecturas_ventana: 5 } : { piezas_lote: 1000, piezas_ventana: 700, lecturas_ventana: 5 });
    const corte = '2026-07-11T05:00:00Z';
    const a = await leerProduccion({ desde: DESDE, hasta: corte }, AHORA2);
    const b = await leerProduccion({ desde: corte, hasta: HASTA }, AHORA2);
    const t = (r: typeof a) => r.flujo.filas[1].lotesMes.find((l) => l.loteId === 158)!.m2Total!;
    expect(t(a) + t(b)).toBeCloseTo(180000, 6);
  });

  it('sin piezas con qué repartir: por tiempo', async () => {
    repo.leerPiezasLote.mockResolvedValue({ piezas_lote: null, piezas_ventana: null, lecturas_ventana: null });
    const r = await leerProduccion({ desde: DESDE, hasta: '2026-07-11T05:00:00Z' }, AHORA2);
    const x = r.flujo.filas[1].lotesMes.find((l) => l.loteId === 158)!;
    const f = (D('2026-07-11T05:00:00Z').getTime() - D('2026-07-01T19:05:00Z').getTime()) / (D('2026-07-21T13:00:00Z').getTime() - D('2026-07-01T19:05:00Z').getTime());
    expect(x.m2Total).toBeCloseTo(180000 * f, 4);
  });

  it('lote elegido: la fila es de ese lote recortado; las demás filas y flujo.m2Total no cambian', async () => {
    const sin = await leerProduccion({ desde: DESDE, hasta: HASTA }, AHORA2);
    const con = await leerProduccion({ desde: DESDE, hasta: HASTA, lote: '159' }, AHORA2);
    const l2 = con.flujo.filas[1];
    expect(l2).toMatchObject({ loteElegidoId: 159, m2: [40000, null, null], m2Total: 40000, kwh: 400, formato: '60×60' });
    expect(l2.lote).toMatchObject({ loteId: 159, codigo: 'L2-2607-02', avancePct: 40 });
    expect(l2.kwhPorM2).toBeCloseTo(400 / 40000, 8);
    expect(l2.lotesMes).toHaveLength(2);
    expect(l2.sinLoteKwh).toBe(sin.flujo.filas[1].sinLoteKwh);
    expect(con.flujo.m2Total).toBe(sin.flujo.m2Total);
    expect(con.flujo.kwhTotal).toBe(sin.flujo.kwhTotal);
    expect(con.flujo.filas.filter((f) => f.linea !== 2)).toEqual(sin.flujo.filas.filter((f) => f.linea !== 2));
    expect(con.flujo.filas.filter((f) => f.loteElegidoId !== null)).toHaveLength(1);
    // Período alineado a meses: CEROS por lote y mes (los del lote elegido); si no, ventana exacta de lecturas
    expect(repo.leerLecturasPeriodo.mock.calls.at(-1)?.[3]).toContain(159);
    expect(repo.leerDetalleCeros).not.toHaveBeenCalled();
    const parcial = await leerProduccion({ desde: '2026-07-22T05:00:00Z', hasta: '2026-07-30T05:00:00Z', lote: '159' }, AHORA2);
    expect(repo.leerDetalleCeros).toHaveBeenCalledWith(159, expect.anything(), expect.anything(), expect.anything(), expect.anything(), { desde: D('2026-07-22T05:00:00Z'), hasta: D('2026-07-30T05:00:00Z') });
    expect(parcial.flujo.filas[1].lote?.ceros.map((c) => c.cero)).toEqual(['CERO-A']);
  });

  it('lote: 400 si no es entero válido o no se cruza con el período; 404 si no existe', async () => {
    await expect(leerProduccion({ desde: DESDE, hasta: HASTA, lote: 'abc' }, AHORA2)).rejects.toMatchObject({ status: 400 });
    await expect(leerProduccion({ desde: DESDE, hasta: HASTA, lote: '1.5' }, AHORA2)).rejects.toMatchObject({ status: 400 });
    await expect(leerProduccion({ desde: DESDE, hasta: HASTA, lote: '999' }, AHORA2)).rejects.toMatchObject({ status: 404 });
    await expect(leerProduccion({ desde: '2026-09-01T05:00:00Z', hasta: '2026-10-01T05:00:00Z', lote: '158' }, AHORA2)).rejects.toMatchObject({ status: 400 });
    const app = createApp();
    const tk = `Bearer ${jwt.sign({ userId: '11111111-1111-1111-1111-111111111111', username: 'u', email: null, rol: ['GERENTE'] }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`;
    const r = await request(app).get('/api/produccion/vista').query({ desde: DESDE, hasta: HASTA, lote: '999' }).set('Authorization', tk);
    expect(r.status).toBe(404);
    expect((await request(app).get('/api/produccion/vista').query({ desde: DESDE, hasta: HASTA, lote: 'x' }).set('Authorization', tk)).status).toBe(400);
  });

  it('auxiliares: ventanaDe, repartirM2 y unirCeros', () => {
    expect(ventanaDe(lote() as never, D('2026-07-10T00:00:00Z'), D('2026-07-12T00:00:00Z'))).toEqual({ a: D('2026-07-10T00:00:00Z'), b: D('2026-07-12T00:00:00Z') });
    expect(ventanaDe(lote() as never, D('2026-08-01T00:00:00Z'), D('2026-08-02T00:00:00Z'))).toBeNull();
    const m: [number | null, number | null, number | null] = [100, null, 10];
    expect(repartirM2(m, 1)).toBe(m);
    expect(repartirM2(m, 0.5)).toEqual([50, null, 5]);
    expect(unirCeros([[{ cero: 'A', kwh: 1, horas: 1 }, { cero: 'B', kwh: null, horas: null }], [{ cero: 'A', kwh: 2, horas: null }, { cero: 'C', kwh: 5, horas: 2 }]]))
      .toEqual([{ cero: 'C', kwh: 5, horas: 2 }, { cero: 'A', kwh: 3, horas: 1 }, { cero: 'B', kwh: null, horas: null }]);
  });
});
