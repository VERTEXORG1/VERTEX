import { beforeEach, describe, expect, it, vi } from 'vitest';

const repo = vi.hoisted(() => ({
  listarCasos: vi.fn(),
  listarCausas: vi.fn(),
  buscarCaso: vi.fn(),
  leerSerie: vi.fn(),
  corrienteNominal: vi.fn(),
  leerCorteSobrecarga: vi.fn(),
  gestionarCaso: vi.fn(),
}));
vi.mock('../bandeja.repository', () => repo);

import sql from 'mssql';
import { SOBRECARGA_CORTE_DEFECTO_MIN, armarCaso, calcularPareto, gestionarCaso, leerBandeja, leerSerie } from '../bandeja.service';

const AHORA = new Date('2026-12-10T15:00:00Z');
const D = (s: string) => new Date(s);
const fila = (extra: object = {}) => ({
  origen: 'CAMBIO_ESTADO', clave: '4521', instante: D('2026-07-21T13:00:00Z'), fin: null,
  tipo_raw: 'SIN_DATOS', estado_raw: 'PENDIENTE', resuelto: 0, prioridad: 'ALTA', detalle: 'Dejo de enviar', causa_id: null,
  causa_sugerida_id: null, causa_codigo: null, refuerzos: null, valor_antes: null, valor_despues: null, origen_frecuencia: null,
  motivo: null, caudal_lh: null, falla_sigla: null, falla_descripcion: null, equipo_num: 165, inversor_num: null,
  cero: 'CERO-013', caja_num: 11, caja: 'L1-C01', linea: 1, posicion_en_caja: 2, punto: 2, rol: 'BOMBA', lote_codigo: null, producto: null,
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
    const r = await leerBandeja({}, AHORA, true);
    expect(r.casos[0]).toMatchObject({
      id: 'CE:4521', origen: 'CAMBIO_ESTADO', tipo: 'red', grupo: 'adv', grafica: 'nodo',
      titulo: 'Sin datos: CERO-013', detalle: 'Dejo de enviar', resuelto: false, caja: 'L1-C01', posicion_en_caja: 2, punto: 2, rol: 'BOMBA',
      instante: '2026-07-21T13:00:00.000Z',
    });
    expect(r.causas[0]).toEqual({ id: 5, codigo: 'FALLA_MECANICA', nombre: 'Falla mecánica', ambito: null });
  });

  it('resuelto cuando el estado no es PENDIENTE (el SQL lo calcula) y otros tipos futuros', async () => {
    repo.listarCasos.mockResolvedValue([
      fila({ resuelto: 1, estado_raw: 'CLASIFICADO', causa_id: 5 }),
      fila({ clave: 'a', tipo_raw: 'FALLA' }),
      fila({ clave: 'b', tipo_raw: 'TEMPERATURA' }),
      fila({ clave: 'c', tipo_raw: 'CORRIENTE' }),
      fila({ clave: 'd', tipo_raw: 'REVISAR' }),
    ]);
    const c = (await leerBandeja({}, AHORA, true)).casos;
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
    const c = Object.fromEntries((await leerBandeja({}, AHORA, true)).casos.map((x) => [x.id, x]));
    expect(c['EV:1']).toMatchObject({
      tipo: 'frec', grafica: 'frec', titulo: 'Cambio de frecuencia: CERO-013', detalle: '52,0 → 48,5 Hz · L1-C01 · origen DESCONOCIDO',
      frecuencia: { antesHz: 52, despuesHz: 48.5, origen: 'DESCONOCIDO', motivo: 'Gramaje', caudalLh: 12.5 },
    });
    expect(c['EV:2']).toMatchObject({ tipo: 'adv', grafica: 'arranque', frecuencia: null });
    expect(c['EV:3']).toMatchObject({ tipo: 'adv', grafica: 'corriente', titulo: 'Corriente alta en CERO-013' });
    expect(c['EV:4']).toMatchObject({ tipo: 'paro', grupo: 'paro', grafica: 'corriente' });
    expect(c['EV:4'].titulo).toContain('oH2');
  });

  it('aviso huérfano: sin CERO, título con caja y punto, resuelto por estado', async () => {
    repo.listarCasos.mockResolvedValue([
      fila({ origen: 'AVISO_SIN_IDENTIFICAR', clave: '60', tipo_raw: 'HUERFANA', cero: null, equipo_num: null, resuelto: 1, estado_raw: 'RESUELTO' }),
    ]);
    const [c] = (await leerBandeja({}, AHORA, true)).casos;
    expect(c).toMatchObject({ id: 'AV:60', tipo: 'huerf', grafica: 'huerf', cero: null, resuelto: true, titulo: 'Sesión huérfana en L1-C01 · punto 2' });
  });

  it('paro: tipo por causa, minutos y costo (null si falta un dato)', async () => {
    const paro = (extra: object) => fila({ origen: 'PARO', clave: '1', tipo_raw: 'LINEA', estado_raw: 'CONFIRMADO', resuelto: 1, instante: D('2026-07-21T10:00:00Z'), fin: D('2026-07-21T10:30:00Z'), ...extra });
    repo.listarCasos.mockResolvedValue([
      paro({ clave: '1', causa_codigo: 'CORTE_ENERGIA', causa_id: 8, causa_sugerida_id: 8, piezas_min: 10, area_m2: 0.36, precio_m2: 20000 }),
      paro({ clave: '2', equipo_num: 166, causa_codigo: 'BAJON_TENSION' }),
      paro({ clave: '3', equipo_num: 167, causa_codigo: 'FALLA_MECANICA', piezas_min: 10, area_m2: 0.36 }),
    ]);
    const c = Object.fromEntries((await leerBandeja({}, AHORA, true)).casos.map((x) => [x.id, x]));
    expect(c['PA:1']).toMatchObject({ tipo: 'corte', grafica: 'corte', grupo: 'paro', minutosParo: 30, causaSugeridaId: 8, causaId: 8 });
    expect(c['PA:1'].costo).toEqual({ m2Perdidos: 108, precioM2: 20000, total: 2_160_000 });
    expect(c['PA:2'].tipo).toBe('tension');
    expect(c['PA:2'].costo).toEqual({ m2Perdidos: null, precioM2: null, total: null });
    expect(c['PA:3'].tipo).toBe('paro');
    expect(c['PA:3'].costo).toEqual({ m2Perdidos: 108, precioM2: null, total: null });
  });
});

describe('leerBandeja: pareto, filtros y periodo', () => {
  it('pareto suma minutos por causa, descarta DESCARTADO y omite causas con 0 min; orden descendente', async () => {
    const p = (clave: string, min: number, extra: object = {}) =>
      fila({ origen: 'PARO', clave, estado_raw: 'CONFIRMADO', resuelto: 1, equipo_num: null, instante: D('2026-07-21T10:00:00Z'), fin: new Date(D('2026-07-21T10:00:00Z').getTime() + min * 60_000), ...extra });
    repo.listarCasos.mockResolvedValue([
      p('1', 10, { causa_id: 5 }), p('2', 20, { causa_id: 5 }), p('3', 45, { causa_id: 8 }), p('4', 7, { causa_id: null }),
      p('5', 99, { causa_id: 8, estado_raw: 'DESCARTADO' }), p('6', 0, { causa_id: 5 }),
    ]);
    const r = await leerBandeja({ desde: '2026-07-01', hasta: '2026-08-01' }, AHORA, true);
    expect(r.pareto).toEqual([
      { causa: 'Corte de energía', minutos: 45 },
      { causa: 'Falla mecánica', minutos: 30 },
      { causa: 'Sin clasificar', minutos: 7 },
    ]);
  });

  it('pareto: el paro que viene de antes cuenta solo los minutos dentro del periodo', () => {
    const f = fila({ origen: 'PARO', clave: '1', estado_raw: 'CONFIRMADO', causa_id: 5, instante: D('2026-06-30T23:00:00Z'), fin: D('2026-07-01T01:30:00Z') });
    expect(calcularPareto([f], causas.map((c) => ({ id: c.causa_id, codigo: c.codigo, nombre: c.nombre })), D('2026-07-01T00:00:00Z'), D('2026-08-01T00:00:00Z'), AHORA)).toEqual([{ causa: 'Falla mecánica', minutos: 90 }]);
  });

  it('pareto: el paro abierto cuenta hasta el menor entre hasta y ahora', () => {
    const cs = causas.map((c) => ({ id: c.causa_id, codigo: c.codigo, nombre: c.nombre }));
    const f = fila({ origen: 'PARO', clave: '1', estado_raw: 'PROPUESTO', causa_id: 5, instante: D('2026-12-10T10:00:00Z'), fin: null });
    // hasta pasada la hora actual: tope = ahora (15:00) -> 300 min
    expect(calcularPareto([f], cs, D('2026-12-01T00:00:00Z'), D('2026-12-31T00:00:00Z'), AHORA)).toEqual([{ causa: 'Falla mecánica', minutos: 300 }]);
    // hasta anterior a ahora: tope = hasta -> 120 min
    expect(calcularPareto([f], cs, D('2026-12-01T00:00:00Z'), D('2026-12-10T12:00:00Z'), AHORA)).toEqual([{ causa: 'Falla mecánica', minutos: 120 }]);
  });

  it('pareto: doble motor (un paro por motor) cuenta una sola vez, con la causa que lo cubre primero', () => {
    const cs = causas.map((c) => ({ id: c.causa_id, codigo: c.codigo, nombre: c.nombre }));
    const base = { origen: 'PARO', estado_raw: 'CONFIRMADO', equipo_num: 165, instante: D('2026-07-21T10:00:00Z'), fin: D('2026-07-21T11:00:00Z') };
    // un motor con causa 8 y el otro sin causa: 60 min a «Corte de energía», nada a «Sin clasificar»
    expect(calcularPareto([fila({ ...base, clave: '1', causa_id: null }), fila({ ...base, clave: '2', causa_id: 8 })], cs, D('2026-07-01T00:00:00Z'), D('2026-08-01T00:00:00Z'), AHORA))
      .toEqual([{ causa: 'Corte de energía', minutos: 60 }]);
  });

  it('pareto: paros cruzados de horas distintas en el mismo CERO se unen sin doble conteo', () => {
    const cs = causas.map((c) => ({ id: c.causa_id, codigo: c.codigo, nombre: c.nombre }));
    const base = { origen: 'PARO', estado_raw: 'CONFIRMADO', equipo_num: 165 };
    const filas = [
      fila({ ...base, clave: '1', causa_id: 5, instante: D('2026-07-21T10:00:00Z'), fin: D('2026-07-21T11:00:00Z') }),
      fila({ ...base, clave: '2', causa_id: 8, instante: D('2026-07-21T10:30:00Z'), fin: D('2026-07-21T11:30:00Z') }), // 30 min propios
      fila({ ...base, clave: '3', causa_id: null, instante: D('2026-07-21T09:00:00Z'), fin: D('2026-07-21T10:15:00Z') }), // 60 min libres
    ];
    expect(calcularPareto(filas, cs, D('2026-07-01T00:00:00Z'), D('2026-08-01T00:00:00Z'), AHORA)).toEqual([
      { causa: 'Falla mecánica', minutos: 60 },
      { causa: 'Sin clasificar', minutos: 60 },
      { causa: 'Corte de energía', minutos: 30 },
    ]);
  });

  it('pareto: filas sin equipo (SISTEMA) cuentan cada una por separado', () => {
    const cs = causas.map((c) => ({ id: c.causa_id, codigo: c.codigo, nombre: c.nombre }));
    const base = { origen: 'PARO', estado_raw: 'CONFIRMADO', equipo_num: null, causa_id: 5, instante: D('2026-07-21T10:00:00Z'), fin: D('2026-07-21T11:00:00Z') };
    expect(calcularPareto([fila({ ...base, clave: '1' }), fila({ ...base, clave: '2' })], cs, D('2026-07-01T00:00:00Z'), D('2026-08-01T00:00:00Z'), AHORA)).toEqual([{ causa: 'Falla mecánica', minutos: 120 }]);
  });

  it('sin periodo = últimos 15 min; la línea llega al repositorio como número', async () => {
    await leerBandeja({ linea: '2' }, AHORA, true);
    expect(repo.listarCasos).toHaveBeenCalledWith(D('2026-12-10T14:45:00Z'), AHORA, 2, null, SOBRECARGA_CORTE_DEFECTO_MIN);
    await leerBandeja({ cero: 'cero-013' }, AHORA, true);
    expect(repo.listarCasos).toHaveBeenLastCalledWith(D('2026-12-10T14:45:00Z'), AHORA, null, 'cero-013', SOBRECARGA_CORTE_DEFECTO_MIN);
    await expect(leerBandeja({ cero: "x'; DROP" }, AHORA, true)).rejects.toMatchObject({ status: 400 });
    await leerBandeja({ linea: 'L3', desde: '2026-07-01', hasta: '2026-08-01T00:00:00Z' }, AHORA, true);
    expect(repo.listarCasos).toHaveBeenLastCalledWith(D('2026-07-01T00:00:00Z'), D('2026-08-01T00:00:00Z'), 3, null, SOBRECARGA_CORTE_DEFECTO_MIN);
  });

  it('sin línea no filtra; los casos salen del más reciente al más antiguo', async () => {
    repo.listarCasos.mockResolvedValue([fila({ clave: 'a', instante: D('2026-07-01T00:00:00Z') }), fila({ clave: 'b', instante: D('2026-07-05T00:00:00Z') })]);
    const r = await leerBandeja({ desde: '2026-07-01', hasta: '2026-07-10' }, AHORA, true);
    expect(repo.listarCasos).toHaveBeenCalledWith(D('2026-07-01T00:00:00Z'), D('2026-07-10T00:00:00Z'), null, null, SOBRECARGA_CORTE_DEFECTO_MIN);
    expect(r.casos.map((c) => c.id)).toEqual(['CE:b', 'CE:a']);
  });

  it.each([
    [{ linea: 'x' }], [{ linea: '0' }], [{ desde: '2026-07-01' }], [{ desde: 'mal', hasta: '2026-07-02' }],
    [{ desde: '2026-07-02', hasta: '2026-07-01' }], [{ desde: '2025-01-01', hasta: '2026-12-01' }],
  ])('400 con parámetros inválidos %j', async (entrada) => {
    await expect(leerBandeja(entrada, AHORA, true)).rejects.toMatchObject({ status: 400 });
    expect(repo.listarCasos).not.toHaveBeenCalled();
  });
});

describe('leerBandeja: paro doble y sobrecargas', () => {
  const paro = (clave: string, extra: object = {}) =>
    fila({ origen: 'PARO', clave, tipo_raw: 'CERO', estado_raw: 'CONFIRMADO', resuelto: 1, detalle: 'Nota', instante: D('2026-07-21T10:00:00Z'), fin: D('2026-07-21T11:00:00Z'), ...extra });

  it('dos paros del mismo CERO con igual inicio y fin son un solo caso con « · 2 motores»', async () => {
    repo.listarCasos.mockResolvedValue([paro('10', { causa_id: null }), paro('11', { causa_id: 5 })]);
    const c = (await leerBandeja({ desde: '2026-07-01', hasta: '2026-08-01' }, AHORA, true)).casos;
    expect(c).toHaveLength(1);
    expect(c[0]).toMatchObject({ id: 'PA:11', causaId: 5, detalle: 'Nota · 2 motores' });
  });

  it('gana CONFIRMADO, luego PROPUESTO; DESCARTADO + PROPUESTO sigue pendiente; a igualdad, la de clave menor', async () => {
    const p = (clave: string, estado: string, resuelto: number, extra: object = {}) => paro(clave, { estado_raw: estado, resuelto, ...extra });
    repo.listarCasos.mockResolvedValue([
      p('1', 'DESCARTADO', 1), p('2', 'PROPUESTO', 0), // pendiente
      p('3', 'PROPUESTO', 0, { equipo_num: 166 }), p('4', 'CONFIRMADO', 1, { equipo_num: 166 }),
      p('9', 'CONFIRMADO', 1, { equipo_num: 167 }), p('8', 'CONFIRMADO', 1, { equipo_num: 167 }),
    ]);
    const c = Object.fromEntries((await leerBandeja({ desde: '2026-07-01', hasta: '2026-08-01' }, AHORA, true)).casos.map((x) => [x.id, x]));
    expect(Object.keys(c).sort()).toEqual(['PA:2', 'PA:4', 'PA:8']);
    expect(c['PA:2']!.resuelto).toBe(false);
    expect(c['PA:4']!.resuelto).toBe(true);
  });

  it('con horas distintas, o fin nulo en uno solo, los paros quedan separados; dos fin nulos son iguales', async () => {
    repo.listarCasos.mockResolvedValue([
      paro('1'), paro('2', { fin: D('2026-07-21T11:05:00Z') }),
      paro('3', { equipo_num: 170, fin: null }), paro('4', { equipo_num: 170, fin: null }),
      paro('5', { equipo_num: 171, fin: null }), paro('6', { equipo_num: 171 }),
    ]);
    const c = (await leerBandeja({ desde: '2026-07-01', hasta: '2026-08-01' }, AHORA, true)).casos;
    expect(c.map((x) => x.id).sort()).toEqual(['PA:1', 'PA:2', 'PA:3', 'PA:5', 'PA:6']);
    expect(c.find((x) => x.id === 'PA:3')!.detalle).toBe('Nota · 2 motores');
    expect(c.find((x) => x.id === 'PA:1')!.detalle).toBe('Nota');
  });

  it('el pareto se calcula con las filas originales (no con los casos unidos)', async () => {
    repo.listarCasos.mockResolvedValue([paro('1', { causa_id: 5 }), paro('2', { causa_id: 8 })]);
    const r = await leerBandeja({ desde: '2026-07-01', hasta: '2026-08-01' }, AHORA, true);
    expect(r.casos).toHaveLength(1);
    expect(r.pareto).toEqual([{ causa: 'Falla mecánica', minutos: 60 }]); // un solo conteo; gana la causa de menor clave
  });

  it('sobrecarga agrupada: detalle con lecturas y minutos; una sola lectura; caso abierto usa la ultima lectura', async () => {
    const ev = (clave: string, extra: object) => fila({ origen: 'EVENTO_INVERSOR', clave, tipo_raw: 'SOBRECARGA', estado_raw: null, ...extra });
    repo.listarCasos.mockResolvedValue([
      ev('1', { instante: D('2026-07-21T10:00:00Z'), fin: D('2026-07-21T11:15:00Z'), ultima_lectura: D('2026-07-21T11:15:00Z'), lecturas: 16 }),
      ev('2', { instante: D('2026-07-21T12:00:00Z'), fin: D('2026-07-21T12:00:00Z'), ultima_lectura: D('2026-07-21T12:00:00Z'), lecturas: 1 }),
      ev('3', { instante: D('2026-07-21T13:00:00Z'), fin: null, ultima_lectura: D('2026-07-21T13:20:00Z'), lecturas: 5 }),
      ev('4', { instante: D('2026-07-21T14:00:00Z') }), // sin agrupar (caso suelto por clave)
    ]);
    const c = Object.fromEntries((await leerBandeja({ desde: '2026-07-01', hasta: '2026-08-01' }, AHORA, true)).casos.map((x) => [x.id, x]));
    expect(c['EV:1']!.detalle).toBe('L1-C01 · punto 2 · 16 lecturas en 75 min');
    expect(c['EV:2']!.detalle).toBe('L1-C01 · punto 2 · 1 lectura');
    expect(c['EV:3']).toMatchObject({ detalle: 'L1-C01 · punto 2 · 5 lecturas en 20 min', fin: null });
    expect(c['EV:4']!.detalle).toBe('L1-C01 · punto 2');
  });

  it('corte: por defecto si no hay parametro o no sirve; el valor valido (5 a 1440) se usa', async () => {
    const pedidos: unknown[] = [];
    for (const crudo of [null, 'abc', '4', '1441', '30.5', '-60', '', '120', '5', '1440']) {
      repo.leerCorteSobrecarga.mockResolvedValueOnce(crudo);
      await leerBandeja({ desde: '2026-07-01', hasta: '2026-08-01' }, AHORA, true);
      pedidos.push(repo.listarCasos.mock.lastCall![4]);
    }
    expect(pedidos).toEqual([60, 60, 60, 60, 60, 60, 60, 120, 5, 1440]);
    expect(SOBRECARGA_CORTE_DEFECTO_MIN).toBe(60);
  });
});

describe('leerSerie', () => {
  const NUM = '4521';

  it('400 con id mal formado y 404 con caso inexistente', async () => {
    await expect(leerSerie('XX:1')).rejects.toMatchObject({ status: 400 });
    await expect(leerSerie('EV:abc')).rejects.toMatchObject({ status: 400 });
    await expect(leerSerie('CE:6EA0483E-F36B-1410-8D9B-00DC4E3E9560')).rejects.toMatchObject({ status: 400 });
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

  it('temp: 24 h previas; nodo: 2 h previas por caja; huérfana: periodo del aviso por punto e inversor', async () => {
    repo.leerSerie.mockResolvedValue([]);
    repo.buscarCaso.mockResolvedValueOnce(fila({ tipo_raw: 'TEMPERATURA' }));
    await leerSerie(`CE:${NUM}`);
    expect(repo.leerSerie).toHaveBeenLastCalledWith(expect.objectContaining({ metrica: 'temp', desde: D('2026-07-20T13:00:00Z'), hasta: D('2026-07-21T13:00:00Z') }));
    repo.buscarCaso.mockResolvedValueOnce(fila());
    const n = await leerSerie(`CE:${NUM}`);
    expect(n.grafica).toBe('nodo');
    expect(repo.leerSerie).toHaveBeenLastCalledWith(expect.objectContaining({ metrica: 'nodo', desde: D('2026-07-21T11:00:00Z'), cajaNum: 11 }));
    repo.buscarCaso.mockResolvedValueOnce(fila({ origen: 'AVISO_SIN_IDENTIFICAR', tipo_raw: 'HUERFANA', fin: D('2026-07-21T16:30:00Z'), inversor_num: 148, equipo_num: null }));
    await leerSerie('AV:5');
    expect(repo.leerSerie).toHaveBeenLastCalledWith(expect.objectContaining({
      metrica: 'frec', desde: D('2026-07-21T13:00:00Z'), hasta: D('2026-07-21T16:30:00Z'), inversorNum: 148, equipoNum: null,
    }));
  });
});

const CARGA = 'A3B10000-0000-4000-8000-000000000001';
const sqlError = (numero: number, msg: string) => Object.assign(new sql.RequestError(msg, 'EREQUEST'), { number: numero });
const ACTOR = '11111111-2222-4333-8444-555555555555';

describe('gestionarCaso: validaciones', () => {
  const ir = (id: string, e: object) => gestionarCaso(id, ACTOR, '10.0.0.1', e);
  it('rechaza accion invalida, id invalido y causa invalida', async () => {
    await expect(ir('PA:7', { accion: 'BORRAR' })).rejects.toMatchObject({ status: 400 });
    await expect(ir('XX:7', { accion: 'ANOTAR', causaId: 5 })).rejects.toMatchObject({ status: 400 });
    await expect(ir('PA:7', { accion: 'ANOTAR', causaId: 'x' })).rejects.toMatchObject({ status: 400 });
    expect(repo.gestionarCaso).not.toHaveBeenCalled();
  });
  it('ANOTAR exige causaId; DESCARTAR exige nota de 10+; ASIGNAR exige ceroDestino', async () => {
    await expect(ir('PA:7', { accion: 'ANOTAR' })).rejects.toMatchObject({ status: 400 });
    await expect(ir('PA:7', { accion: 'DESCARTAR', nota: 'corta' })).rejects.toMatchObject({ status: 400 });
    await expect(ir('PA:7', { accion: 'DESCARTAR', nota: '         x         ' })).rejects.toMatchObject({ status: 400 });
    await expect(ir('PA:7', { accion: 'ASIGNAR' })).rejects.toMatchObject({ status: 400 });
    await expect(ir('PA:7', { accion: 'ASIGNAR', ceroDestino: 'CERO 1;--' })).rejects.toMatchObject({ status: 400 });
    await expect(ir('PA:7', { accion: 'ASIGNAR', ceroDestino: 'CERO-002', hasta: 'mañana' })).rejects.toMatchObject({ status: 400 });
    expect(repo.gestionarCaso).not.toHaveBeenCalled();
  });
  it('ASIGNAR y REVISION no exigen causa; se pasan origen, clave, destino y hasta', async () => {
    repo.gestionarCaso.mockResolvedValue({ estado: 'REVISION', causa_id: null, nota: null });
    const r = await ir('EV:900', { accion: 'REVISION' });
    expect(r).toEqual({ id: 'EV:900', estado: 'REVISION', causaId: null, nota: null });
    await ir('PA:7', { accion: 'ASIGNAR', ceroDestino: 'CERO-002', hasta: '2026-12-01T10:00:00Z' });
    expect(repo.gestionarCaso).toHaveBeenLastCalledWith({
      actorId: ACTOR, origen: 'PA', clave: '7', accion: 'ASIGNAR', causaId: null, nota: null,
      equipoDestino: 'CERO-002', hasta: new Date('2026-12-01T10:00:00Z'), ip: '10.0.0.1',
    });
  });
  it('usa la ULTIMA fila del ultimo resultado (el repositorio la entrega) y mapea causa y nota', async () => {
    repo.gestionarCaso.mockResolvedValue({ estado: 'CERRADO', causa_id: 5, nota: 'rodamiento' });
    expect(await ir('CE:4521', { accion: 'ANOTAR', causaId: 5, nota: ' rodamiento ' })).toEqual({ id: 'CE:4521', estado: 'CERRADO', causaId: 5, nota: 'rodamiento' });
    expect(repo.gestionarCaso).toHaveBeenLastCalledWith(expect.objectContaining({ origen: 'CE', clave: '4521', causaId: 5, nota: 'rodamiento' }));
  });
  it.each([[50400, 400], [50403, 403], [50404, 404], [50409, 409]])('THROW %i -> HTTP %i, sin el prefijo de codigo', async (n, http) => {
    repo.gestionarCaso.mockRejectedValue(sqlError(n, 'CASO_X: no se puede'));
    await expect(ir('PA:7', { accion: 'REVISION' })).rejects.toMatchObject({ status: http, message: 'no se puede' });
  });
  it('otros errores pasan sin cambio', async () => {
    const raro = new Error('boom');
    repo.gestionarCaso.mockRejectedValue(raro);
    await expect(ir('PA:7', { accion: 'REVISION' })).rejects.toBe(raro);
  });
});

describe('armarCaso: cierre, revision, asignado, ultimaLectura', () => {
  it('sin gestion ni clasificacion: cierre null, no en revision', () => {
    const c = armarCaso(fila() as never);
    expect(c).toMatchObject({ enRevision: false, cierre: null, ceroAsignado: false, ultimaLectura: null });
  });
  it('REVISION pendiente -> enRevision; si ya esta resuelto, no', () => {
    expect(armarCaso(fila({ g_estado: 'REVISION', cierre_en: D('2026-12-02T10:00:00Z') }) as never).enRevision).toBe(true);
    expect(armarCaso(fila({ g_estado: 'REVISION', resuelto: 1 }) as never).enRevision).toBe(false);
  });
  it('cierre de CasosGestion: usuario por nombre o username, descartado, nota', () => {
    const c = armarCaso(fila({ resuelto: 1, g_estado: 'DESCARTADO', g_nota: 'falsa alarma', cierre_en: D('2026-12-02T10:00:00Z'),
      cierre_usuario_id: ACTOR, cierre_usuario_nombre: null, cierre_username: 'jperez' }) as never);
    expect(c.resuelto).toBe(true);
    expect(c.cierre).toEqual({ usuario: 'jperez', en: '2026-12-02T10:00:00.000Z', nota: 'falsa alarma', descartado: true, automatico: false });
  });
  it('cierre automatico: usuario de la carga, o sin usuario', () => {
    const carga = armarCaso(fila({ resuelto: 1, g_estado: null, cierre_en: D('2026-12-02T10:00:00Z'), cierre_usuario_id: CARGA, cierre_usuario_nombre: 'Carga' }) as never);
    expect(carga.cierre?.automatico).toBe(true);
    const sinUsuario = armarCaso(fila({ resuelto: 1, cierre_en: D('2026-12-02T10:00:00Z') }) as never);
    expect(sinUsuario.cierre).toMatchObject({ usuario: null, automatico: true, nota: null, descartado: false });
  });
  it('sin fila de gestion: cierre de la clasificacion vieja del paro; DESCARTADO por estado', () => {
    const c = armarCaso(fila({ origen: 'PARO', clave: '9', estado_raw: 'DESCARTADO', resuelto: 1, cierre_en: D('2026-12-01T08:00:00Z'),
      cierre_usuario_id: ACTOR, cierre_usuario_nombre: 'Ana Gómez' }) as never);
    expect(c.cierre).toEqual({ usuario: 'Ana Gómez', en: '2026-12-01T08:00:00.000Z', nota: null, descartado: true, automatico: false });
  });
  it('lo que cierra la cuenta admin desde la Bandeja no es automatico, aunque la carga use ese mismo id', () => {
    const id = 'A3B10000-0000-4000-8000-000000000001';
    const cierre = { cierre_usuario_id: id, cierre_usuario_nombre: 'Administrador', cierre_en: new Date('2026-12-16T17:06:45Z') };
    expect(armarCaso(fila({ ...cierre, g_estado: 'CERRADO' }) as never).cierre).toMatchObject({ usuario: 'Administrador', automatico: false });
    expect(armarCaso(fila({ ...cierre, g_estado: null }) as never).cierre).toMatchObject({ automatico: true });
  });
  it('caso sin equipo con CERO asignado: lo muestra y lo marca', () => {
    const c = armarCaso(fila({ cero: 'CERO-002', cero_asignado: 1, g_estado: 'PENDIENTE' }) as never);
    expect(c).toMatchObject({ cero: 'CERO-002', ceroAsignado: true });
  });
  it('ultimaLectura solo en sobrecarga agrupada', () => {
    const c = armarCaso(fila({ origen: 'EVENTO_INVERSOR', tipo_raw: 'SOBRECARGA', clave: '5', lecturas: 3, ultima_lectura: D('2026-07-21T14:00:00Z') }) as never);
    expect(c.ultimaLectura).toBe('2026-07-21T14:00:00.000Z');
    expect(armarCaso(fila({ origen: 'EVENTO_INVERSOR', tipo_raw: 'ARRANQUE' }) as never).ultimaLectura).toBeNull();
  });
  it('agrupacion: el repositorio marca resuelto solo si todos estan cerrados; el servicio respeta el valor', async () => {
    repo.listarCasos.mockResolvedValue([
      fila({ origen: 'EVENTO_INVERSOR', tipo_raw: 'SOBRECARGA', clave: '5', lecturas: 3, resuelto: 0, todos_cerrados: 0 }),
      fila({ origen: 'EVENTO_INVERSOR', tipo_raw: 'SOBRECARGA', clave: '6', lecturas: 2, resuelto: 1, todos_cerrados: 1, instante: D('2026-07-20T13:00:00Z') }),
    ]);
    const r = await leerBandeja({}, AHORA, true);
    expect(r.casos.find((c) => c.id === 'EV:5')?.resuelto).toBe(false);
    expect(r.casos.find((c) => c.id === 'EV:6')?.resuelto).toBe(true);
  });
});

describe('gestionarCaso en una sobrecarga agrupada', () => {
  it.each([
    { accion: 'ANOTAR', causaId: 3 },
    { accion: 'DESCARTAR', nota: 'lectura de prueba del banco' },
    { accion: 'REVISION' },
    { accion: 'ASIGNAR', ceroDestino: 'CERO-010' },
  ])('envía la última lectura del grupo: $accion', async (cuerpo) => {
    repo.gestionarCaso.mockResolvedValue({ estado: 'CERRADO', causa_id: 3, nota: null });
    await gestionarCaso('EV:77', 'A0000000-0000-0000-0000-000000000009', null, { ...cuerpo, hasta: '2026-12-05T10:50:00.000Z' });
    expect(repo.gestionarCaso).toHaveBeenLastCalledWith(expect.objectContaining({ hasta: new Date('2026-12-05T10:50:00.000Z') }));
  });
});
