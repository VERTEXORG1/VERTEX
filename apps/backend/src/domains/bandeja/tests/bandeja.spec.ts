import { beforeEach, describe, expect, it, vi } from 'vitest';

const repo = vi.hoisted(() => ({
  listarCasos: vi.fn(),
  listarCausas: vi.fn(),
  buscarCaso: vi.fn(),
  leerSerie: vi.fn(),
  corrienteNominal: vi.fn(),
}));
vi.mock('../bandeja.repository', () => repo);

import { leerBandeja, leerSerie } from '../bandeja.service';

const AHORA = new Date('2026-12-10T15:00:00Z');
const D = (s: string) => new Date(s);
const fila = (extra: object = {}) => ({
  origen: 'CAMBIO_ESTADO', clave: '6EA0483E-F36B-1410-8D9B-00DC4E3E9560', instante: D('2026-07-21T13:00:00Z'), fin: null,
  tipo_raw: 'SIN_DATOS', estado_raw: 'PENDIENTE', resuelto: 0, prioridad: 'ALTA', detalle: 'Dejo de enviar', causa_id: null,
  causa_sugerida_id: null, causa_codigo: null, refuerzos: null, valor_antes: null, valor_despues: null, origen_frecuencia: null,
  motivo: null, caudal_lh: null, falla_sigla: null, falla_descripcion: null, equipo_num: 165, toma_num: null, inversor_num: null,
  cero: 'CERO-013', caja_id: 'CJ1', caja: 'L1-C01', linea: 1, toma: 2, rol: 'BOMBA', lote_codigo: null, producto: null,
  formato: null, precio_m2: null, piezas_min: null, area_m2: null, ...extra,
});
const causas = [
  { causa_id: 5, codigo: 'FALLA_MECANICA', nombre: 'Falla mecánica' },
  { causa_id: 8, codigo: 'CORTE_ENERGIA', nombre: 'Corte de energía' },
];

beforeEach(() => {
  Object.values(repo).forEach((m) => m.mockReset());
  repo.listarCasos.mockResolvedValue([]);
  repo.listarCausas.mockResolvedValue(causas);
});

describe('leerBandeja: mapeo', () => {
  it('Cambio de estado SIN_DATOS pendiente -> red / adv / nodo', async () => {
    repo.listarCasos.mockResolvedValue([fila()]);
    const r = await leerBandeja({}, AHORA);
    expect(r.casos[0]).toMatchObject({
      id: 'CE:6EA0483E-F36B-1410-8D9B-00DC4E3E9560', origen: 'CAMBIO_ESTADO', tipo: 'red', grupo: 'adv', grafica: 'nodo',
      titulo: 'Sin datos: CERO-013', detalle: 'Dejo de enviar', resuelto: false, caja: 'L1-C01', toma: 2, rol: 'BOMBA',
      instante: '2026-07-21T13:00:00.000Z',
    });
    expect(r.causas[0]).toEqual({ id: 5, codigo: 'FALLA_MECANICA', nombre: 'Falla mecánica' });
  });

  it('resuelto cuando el estado no es PENDIENTE (el SQL lo calcula) y otros tipos futuros', async () => {
    repo.listarCasos.mockResolvedValue([
      fila({ resuelto: 1, estado_raw: 'CLASIFICADO', causa_id: 5 }),
      fila({ clave: 'a', tipo_raw: 'FALLA' }),
      fila({ clave: 'b', tipo_raw: 'TEMPERATURA' }),
      fila({ clave: 'c', tipo_raw: 'CORRIENTE' }),
      fila({ clave: 'd', tipo_raw: 'REVISAR' }),
    ]);
    const c = (await leerBandeja({}, AHORA)).casos;
    const por = (k: string) => c.find((x) => x.id.endsWith(k))!;
    expect(c.find((x) => x.causaId === 5)!.resuelto).toBe(true);
    expect(por('a')).toMatchObject({ tipo: 'paro', grupo: 'paro' });
    expect(por('b')).toMatchObject({ tipo: 'adv', grafica: 'temp' });
    expect(por('c')).toMatchObject({ tipo: 'adv', grafica: 'corriente' });
    expect(por('d')).toMatchObject({ tipo: 'rev', grupo: 'adv' });
  });

  it('eventos del inversor: frecuencia, arranque, sobrecarga y alarma', async () => {
    const ev = (extra: object) => fila({ origen: 'EVENTO_INVERSOR', clave: String(Math.random()).slice(2, 8), estado_raw: null, ...extra });
    repo.listarCasos.mockResolvedValue([
      ev({ clave: '1', tipo_raw: 'CAMBIO_FRECUENCIA', valor_antes: 5200, valor_despues: 4850, origen_frecuencia: 'DESCONOCIDO', motivo: 'Gramaje', caudal_lh: 12.5 }),
      ev({ clave: '2', tipo_raw: 'ARRANQUE' }),
      ev({ clave: '3', tipo_raw: 'SOBRECARGA' }),
      ev({ clave: '4', tipo_raw: 'ALARMA', falla_sigla: 'oH2', falla_descripcion: 'Alarma de sobretemperatura externa' }),
    ]);
    const c = Object.fromEntries((await leerBandeja({}, AHORA)).casos.map((x) => [x.id, x]));
    expect(c['EV:1']).toMatchObject({
      tipo: 'frec', grafica: 'frec', titulo: 'Cambio de frecuencia: CERO-013', detalle: '52,0 → 48,5 Hz · L1-C01 · origen DESCONOCIDO',
      frecuencia: { antesHz: 52, despuesHz: 48.5, origen: 'DESCONOCIDO', motivo: 'Gramaje', caudalLh: 12.5 },
    });
    expect(c['EV:2']).toMatchObject({ tipo: 'adv', grafica: 'arranque', frecuencia: null });
    expect(c['EV:3']).toMatchObject({ tipo: 'adv', grafica: 'corriente', titulo: 'Corriente alta en CERO-013' });
    expect(c['EV:4']).toMatchObject({ tipo: 'paro', grupo: 'paro', grafica: 'corriente' });
    expect(c['EV:4'].detalle).toContain('oH2');
  });

  it('aviso huérfano: sin CERO, título con caja y toma, resuelto por estado', async () => {
    repo.listarCasos.mockResolvedValue([
      fila({ origen: 'AVISO_SIN_IDENTIFICAR', clave: '60', tipo_raw: 'HUERFANA', cero: null, equipo_num: null, resuelto: 1, estado_raw: 'RESUELTO' }),
    ]);
    const [c] = (await leerBandeja({}, AHORA)).casos;
    expect(c).toMatchObject({ id: 'AV:60', tipo: 'huerf', grafica: 'huerf', cero: null, resuelto: true, titulo: 'Sesión huérfana en L1-C01 · toma 2' });
  });

  it('paro: tipo por causa, minutos y costo (null si falta un dato)', async () => {
    const paro = (extra: object) => fila({ origen: 'PARO', clave: '1', tipo_raw: 'LINEA', estado_raw: 'CONFIRMADO', resuelto: 1, instante: D('2026-07-21T10:00:00Z'), fin: D('2026-07-21T10:30:00Z'), ...extra });
    repo.listarCasos.mockResolvedValue([
      paro({ clave: '1', causa_codigo: 'CORTE_ENERGIA', causa_id: 8, causa_sugerida_id: 8, piezas_min: 10, area_m2: 0.36, precio_m2: 20000 }),
      paro({ clave: '2', causa_codigo: 'BAJON_TENSION' }),
      paro({ clave: '3', causa_codigo: 'FALLA_MECANICA', piezas_min: 10, area_m2: 0.36 }),
    ]);
    const c = Object.fromEntries((await leerBandeja({}, AHORA)).casos.map((x) => [x.id, x]));
    expect(c['PA:1']).toMatchObject({ tipo: 'corte', grafica: 'corte', grupo: 'paro', minutosParo: 30, causaSugeridaId: 8, causaId: 8 });
    expect(c['PA:1'].costo).toEqual({ m2Perdidos: 108, precioM2: 20000, total: 2_160_000 });
    expect(c['PA:2'].tipo).toBe('tension');
    expect(c['PA:2'].costo).toEqual({ m2Perdidos: null, precioM2: null, total: null });
    expect(c['PA:3'].tipo).toBe('paro');
    expect(c['PA:3'].costo).toEqual({ m2Perdidos: 108, precioM2: null, total: null });
  });
});

describe('leerBandeja: pareto, filtros y periodo', () => {
  it('pareto suma minutos por causa, descarta DESCARTADO y paros abiertos, orden descendente', async () => {
    const p = (clave: string, min: number, extra: object = {}) =>
      fila({ origen: 'PARO', clave, estado_raw: 'CONFIRMADO', resuelto: 1, instante: D('2026-07-21T10:00:00Z'), fin: new Date(D('2026-07-21T10:00:00Z').getTime() + min * 60_000), ...extra });
    repo.listarCasos.mockResolvedValue([
      p('1', 10, { causa_id: 5 }), p('2', 20, { causa_id: 5 }), p('3', 45, { causa_id: 8 }), p('4', 7, { causa_id: null }),
      p('5', 99, { causa_id: 8, estado_raw: 'DESCARTADO' }), p('6', 0, { causa_id: 5, fin: null }),
    ]);
    const r = await leerBandeja({ desde: '2026-07-01', hasta: '2026-08-01' }, AHORA);
    expect(r.pareto).toEqual([
      { causa: 'Corte de energía', minutos: 45 },
      { causa: 'Falla mecánica', minutos: 30 },
      { causa: 'Sin clasificar', minutos: 7 },
    ]);
  });

  it('sin periodo = últimos 15 min; la línea llega al repositorio como número', async () => {
    await leerBandeja({ linea: '2' }, AHORA);
    expect(repo.listarCasos).toHaveBeenCalledWith(D('2026-12-10T14:45:00Z'), AHORA, 2, null);
    await leerBandeja({ cero: 'cero-013' }, AHORA);
    expect(repo.listarCasos).toHaveBeenLastCalledWith(D('2026-12-10T14:45:00Z'), AHORA, null, 'cero-013');
    await expect(leerBandeja({ cero: "x'; DROP" }, AHORA)).rejects.toMatchObject({ status: 400 });
    await leerBandeja({ linea: 'L3', desde: '2026-07-01', hasta: '2026-08-01T00:00:00Z' }, AHORA);
    expect(repo.listarCasos).toHaveBeenLastCalledWith(D('2026-07-01T00:00:00Z'), D('2026-08-01T00:00:00Z'), 3, null);
  });

  it('sin línea no filtra; los casos salen del más reciente al más antiguo', async () => {
    repo.listarCasos.mockResolvedValue([fila({ clave: 'a', instante: D('2026-07-01T00:00:00Z') }), fila({ clave: 'b', instante: D('2026-07-05T00:00:00Z') })]);
    const r = await leerBandeja({ desde: '2026-07-01', hasta: '2026-07-10' }, AHORA);
    expect(repo.listarCasos).toHaveBeenCalledWith(D('2026-07-01T00:00:00Z'), D('2026-07-10T00:00:00Z'), null, null);
    expect(r.casos.map((c) => c.id)).toEqual(['CE:b', 'CE:a']);
  });

  it.each([
    [{ linea: 'x' }], [{ linea: '0' }], [{ desde: '2026-07-01' }], [{ desde: 'mal', hasta: '2026-07-02' }],
    [{ desde: '2026-07-02', hasta: '2026-07-01' }], [{ desde: '2026-01-01', hasta: '2026-12-01' }],
  ])('400 con parámetros inválidos %j', async (entrada) => {
    await expect(leerBandeja(entrada, AHORA)).rejects.toMatchObject({ status: 400 });
    expect(repo.listarCasos).not.toHaveBeenCalled();
  });
});

describe('leerSerie', () => {
  const GUID = '6EA0483E-F36B-1410-8D9B-00DC4E3E9560';

  it('400 con id mal formado y 404 con caso inexistente', async () => {
    await expect(leerSerie('XX:1')).rejects.toMatchObject({ status: 400 });
    await expect(leerSerie('EV:abc')).rejects.toMatchObject({ status: 400 });
    await expect(leerSerie('CE:123')).rejects.toMatchObject({ status: 400 });
    repo.buscarCaso.mockResolvedValue(null);
    await expect(leerSerie('EV:999')).rejects.toMatchObject({ status: 404 });
    expect(repo.buscarCaso).toHaveBeenCalledWith('EVENTO_INVERSOR', '999');
  });

  it('frecuencia: ±2 h, puntos en ISO y sin umbral', async () => {
    repo.buscarCaso.mockResolvedValue(fila({ origen: 'EVENTO_INVERSOR', clave: '7', tipo_raw: 'CAMBIO_FRECUENCIA', valor_antes: 5200, valor_despues: 4850 }));
    repo.leerSerie.mockResolvedValue([{ t: D('2026-07-21T12:00:00Z'), v: 52 }, { t: D('2026-07-21T12:05:00Z'), v: null }]);
    const s = await leerSerie('EV:7');
    expect(repo.leerSerie).toHaveBeenCalledWith(expect.objectContaining({ metrica: 'frec', desde: D('2026-07-21T11:00:00Z'), hasta: D('2026-07-21T15:00:00Z'), equipoNum: 165 }));
    expect(s).toMatchObject({ casoId: 'EV:7', grafica: 'frec', unidad: 'Hz', umbral: null, marca: { t: '2026-07-21T13:00:00.000Z' } });
    expect(s.titulo).toContain('FRECUENCIA DE SALIDA · CERO-013');
    expect(s.puntos).toEqual([{ t: '2026-07-21T12:00:00.000Z', v: 52 }, { t: '2026-07-21T12:05:00.000Z', v: null }]);
  });

  it('corriente: umbral = nominal del motor; sin nominal, null', async () => {
    repo.buscarCaso.mockResolvedValue(fila({ origen: 'EVENTO_INVERSOR', clave: '8', tipo_raw: 'SOBRECARGA' }));
    repo.leerSerie.mockResolvedValue([]);
    repo.corrienteNominal.mockResolvedValueOnce(2.3).mockResolvedValueOnce(null);
    expect((await leerSerie('EV:8')).umbral).toEqual({ valor: 2.3, texto: 'Nominal 2,3 A' });
    const s = await leerSerie('EV:8');
    expect(s.umbral).toBeNull();
    expect(s.puntos).toEqual([]);
  });

  it('temp: 24 h previas; nodo: 2 h previas por caja; huérfana: periodo del aviso por toma e inversor', async () => {
    repo.leerSerie.mockResolvedValue([]);
    repo.buscarCaso.mockResolvedValueOnce(fila({ tipo_raw: 'TEMPERATURA' }));
    await leerSerie(`CE:${GUID}`);
    expect(repo.leerSerie).toHaveBeenLastCalledWith(expect.objectContaining({ metrica: 'temp', desde: D('2026-07-20T13:00:00Z'), hasta: D('2026-07-21T13:00:00Z') }));
    repo.buscarCaso.mockResolvedValueOnce(fila());
    const n = await leerSerie(`CE:${GUID}`);
    expect(n.grafica).toBe('nodo');
    expect(repo.leerSerie).toHaveBeenLastCalledWith(expect.objectContaining({ metrica: 'nodo', desde: D('2026-07-21T11:00:00Z'), cajaId: 'CJ1' }));
    repo.buscarCaso.mockResolvedValueOnce(fila({ origen: 'AVISO_SIN_IDENTIFICAR', tipo_raw: 'HUERFANA', fin: D('2026-07-21T16:30:00Z'), toma_num: 4, inversor_num: 148, equipo_num: null }));
    await leerSerie('AV:5');
    expect(repo.leerSerie).toHaveBeenLastCalledWith(expect.objectContaining({
      metrica: 'frec', desde: D('2026-07-21T13:00:00Z'), hasta: D('2026-07-21T16:30:00Z'), tomaNum: 4, inversorNum: 148, equipoNum: null,
    }));
  });
});
