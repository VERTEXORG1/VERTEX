import { beforeEach, describe, expect, it, vi } from 'vitest';

const repo = vi.hoisted(() => ({
  leerCiclos: vi.fn(), leerUbicaciones: vi.fn(), mesCerrado: vi.fn(), leerOrdenes: vi.fn(), leerRepuestos: vi.fn(),
  leerPersonal: vi.fn(), leerHorasMes: vi.fn(), leerFallasMes: vi.fn(), leerMttrMes: vi.fn(), leerPreventivosMes: vi.fn(),
  leerToleranciaDias: vi.fn(), leerUltimaLlegada: vi.fn(), leerUltimaSinAtraso: vi.fn(),
}));
vi.mock('../mantenimiento.repository', () => repo);

import { calcularCero, corteEfectivo, columnaOrden, leerKpi, leerMantenimiento, mesDelCorte, romano } from '../mantenimiento.service';

const D = (s: string) => new Date(s);
const CORTE = D('2026-08-01T05:00:00Z');
const ciclo = (extra: object = {}) => ({
  equipo_num: 153, codigo: 'CERO-001', prev_ultimo: null, n_reinicios: 0, primera: D('2026-07-01T19:05:00Z'),
  plan_cada_dias: 90, plan_cada_horas: null, plan_desde: D('2026-07-01T00:00:00Z'),
  seg_ciclo: 360 * 3600, seg_7d: 70 * 3600, n_7d: 2016, pendientes: 0, ...extra,
});
const ubic = { equipo_num: 153, codigo: 'CERO-001', lugar_nombre: 'Línea 2', lugar_linea: 2, conn_linea_codigo: 'L2', caja_codigo: 'L2-C03', rol: 'BOMBA' };

beforeEach(() => {
  Object.values(repo).forEach((m) => m.mockReset());
  repo.leerUltimaLlegada.mockResolvedValue(null);
  repo.leerUltimaSinAtraso.mockResolvedValue(null);
  repo.leerCiclos.mockResolvedValue([]);
  repo.leerUbicaciones.mockResolvedValue([]);
  repo.mesCerrado.mockResolvedValue(false);
  repo.leerOrdenes.mockResolvedValue([]);
  repo.leerRepuestos.mockResolvedValue([]);
  repo.leerPersonal.mockResolvedValue([]);
  repo.leerHorasMes.mockResolvedValue([]);
  repo.leerFallasMes.mockResolvedValue([]);
  repo.leerMttrMes.mockResolvedValue([]);
  repo.leerPreventivosMes.mockResolvedValue([]);
  repo.leerToleranciaDias.mockResolvedValue(null);
});

describe('ciclo de un CERO', () => {
  it('fechas SAP y de horas, horas al dia SAP y ubicacion', () => {
    const c = calcularCero(ciclo(), ubic, CORTE);
    // inicio = max(vigente_desde, primera lectura) = 01/07 19:05; SAP = +90 d; ritmo = 70/7 = 10 h/dia; cada_horas = 90*24 = 2160
    expect(c.cicloInicio).toBe('2026-07-01T19:05:00.000Z');
    expect(c.fechaSap).toBe('2026-09-29T19:05:00.000Z');
    expect(c.cadaHoras).toBe(2160);
    expect(c.ritmoHorasDia).toBe(10);
    expect(c.horasCiclo).toBe(360);
    // faltan 1800 h a 10 h/dia = 180 dias desde el corte
    expect(c.fechaHoras).toBe(new Date(CORTE.getTime() + 180 * 86_400_000).toISOString());
    // SAP en ~59 dias: 360 + 10 * 59.6 h
    expect(c.horasAlSap).toBeGreaterThan(950);
    expect(c.diasCiclo).toBe(30);
    expect(c).toMatchObject({ grupo: 'L2', linea: 2, caja: 'L2-C03', rol: 'BOMBA', cicloNumero: 1, cicloRomano: 'I' });
  });

  it('ritmo 0 -> fechaHoras null (con lecturas en marcha 0 h y sin lecturas)', () => {
    expect(calcularCero(ciclo({ seg_7d: 0 }), ubic, CORTE)).toMatchObject({ ritmoHorasDia: 0, fechaHoras: null });
    expect(calcularCero(ciclo({ seg_7d: null, n_7d: 0 }), ubic, CORTE)).toMatchObject({ ritmoHorasDia: null, fechaHoras: null, horasAlSap: null });
  });

  it('preventivo que reinicia: ciclo II desde esa fecha; sin ubicacion -> DISP', () => {
    const c = calcularCero(ciclo({ prev_ultimo: D('2026-07-20T12:00:00Z'), n_reinicios: 1 }), undefined, CORTE);
    expect(c).toMatchObject({ cicloNumero: 2, cicloRomano: 'II', cicloInicio: '2026-07-20T12:00:00.000Z', grupo: 'DISP', linea: null, caja: null });
  });

  it('sin lecturas usa vigente_desde; Banco 1 -> B1', () => {
    const c = calcularCero(ciclo({ primera: null }), { ...ubic, lugar_nombre: 'Banco 1', lugar_linea: null, conn_linea_codigo: null }, CORTE);
    expect(c.cicloInicio).toBe('2026-07-01T00:00:00.000Z');
    expect(c.grupo).toBe('B1');
  });

  it('romano y mes del corte (hora de Colombia)', () => {
    expect(romano(4)).toBe('IV');
    expect(mesDelCorte(CORTE).mes).toBe('2026-07');
    expect(mesDelCorte(D('2026-12-10T15:00:00Z')).mes).toBe('2026-12');
  });
});

describe('columnas de ordenes', () => {
  const base = { estado: 'ABIERTA', espera_repuesto_min: null, llegada_lugar_en: null, regreso_en: null };
  it('CERRADA / ESPERANDO REPUESTO / EN BANCO / ABIERTA', () => {
    expect(columnaOrden({ ...base, estado: 'CERRADA', regreso_en: D('2026-07-02T00:00:00Z') })).toBe('CERRADA');
    expect(columnaOrden({ ...base, espera_repuesto_min: 30, llegada_lugar_en: D('2026-07-02T00:00:00Z') })).toBe('ESPERANDO REPUESTO');
    expect(columnaOrden({ ...base, llegada_lugar_en: D('2026-07-02T00:00:00Z') })).toBe('EN BANCO');
    expect(columnaOrden({ ...base, espera_repuesto_min: 30, llegada_lugar_en: D('2026-07-02T00:00:00Z'), regreso_en: D('2026-07-03T00:00:00Z') })).toBe('ABIERTA');
    expect(columnaOrden(base)).toBe('ABIERTA');
  });
});

describe('corte efectivo y horasCalendario', () => {
  it('corteEfectivo: min(hasta, ultima llegada + 1 ms); sin lecturas o ultima posterior -> hasta', () => {
    expect(corteEfectivo(CORTE, D('2026-07-21T18:00:00Z')).toISOString()).toBe('2026-07-21T18:00:00.001Z');
    expect(corteEfectivo(CORTE, null)).toBe(CORTE);
    expect(corteEfectivo(CORTE, D('2026-08-01T05:00:00Z'))).toBe(CORTE);
  });

  it('horasCalendario: horas exactas (1 decimal) entre cicloInicio y el corte; null sin ciclo', () => {
    const c = calcularCero(ciclo({ prev_ultimo: D('2026-07-01T00:00:00Z') }), ubic, D('2026-07-21T18:00:00Z'));
    expect(c.horasCalendario).toBe(498);
    expect(c.diasCiclo).toBe(20);
    expect(calcularCero(ciclo({ prev_ultimo: D('2026-07-01T00:00:00Z') }), ubic, D('2026-07-01T00:20:00Z')).horasCalendario).toBe(0.3);
    expect(calcularCero(ciclo({ primera: null, plan_desde: null }), ubic, CORTE).horasCalendario).toBeNull();
  });

  it('pendientes del equipo llegan a la fila del CERO', () => {
    expect(calcularCero(ciclo({ pendientes: 3 }), ubic, CORTE).pendientes).toBe(3);
    expect(calcularCero(ciclo({ pendientes: null }), ubic, CORTE).pendientes).toBe(0);
  });

  it('leerMantenimiento usa el corte efectivo en SQL, en el calculo y en la respuesta', async () => {
    repo.leerUltimaLlegada.mockResolvedValue(D('2026-07-21T18:00:00Z'));
    repo.leerCiclos.mockResolvedValue([ciclo({ prev_ultimo: D('2026-07-01T00:00:00Z') })]);
    repo.leerUbicaciones.mockResolvedValue([ubic]);
    const r = await leerMantenimiento({ desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z' });
    expect(repo.leerUltimaLlegada).toHaveBeenCalledWith(D('2026-07-01T05:00:00Z'), D('2026-08-01T05:00:00Z'));
    expect(repo.leerCiclos).toHaveBeenCalledWith(D('2026-07-21T18:00:00.001Z'));
    expect(r.corte).toBe('2026-07-21T18:00:00.001Z');
    expect(r.ceros[0]).toMatchObject({ diasCiclo: 20, horasCalendario: 498, pendientes: 0 });
  });

  it('sin lecturas atrasadas los ciclos se leen una vez; si una atrasada llego despues, se repiten con ese corte', async () => {
    const per = { desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z' };
    repo.leerCiclos.mockReset().mockResolvedValue([]);
    repo.leerUbicaciones.mockResolvedValue([]);
    repo.leerUltimaSinAtraso.mockResolvedValue(D('2026-07-21T18:00:00Z'));
    repo.leerUltimaLlegada.mockResolvedValue(D('2026-07-21T18:00:00Z'));
    await leerMantenimiento(per);
    expect(repo.leerCiclos).toHaveBeenCalledTimes(1);
    repo.leerUltimaLlegada.mockResolvedValue(D('2026-07-21T19:30:00Z'));
    expect((await leerMantenimiento(per)).corte).toBe('2026-07-21T19:30:00.001Z');
    expect(repo.leerCiclos).toHaveBeenLastCalledWith(D('2026-07-21T19:30:00.001Z'));
  });
});

describe('SQL: un CERO cuenta una vez por instante (dos inversores)', () => {
  it('SQL_CICLOS y SQL_HORAS_MES agrupan por instante con MAX(seg_marcha)', async () => {
    const src = await import('node:fs').then((fs) => fs.readFileSync(new URL('../mantenimiento.repository.ts', import.meta.url), 'utf8'));
    expect(src).toMatch(/MAX\(CAST\(l\.seg_marcha AS BIGINT\)\) AS seg, MIN\(l\.atraso_min\) AS atr[\s\S]*?GROUP BY i\.equipo_num, l\.instante/);
    expect(src).toMatch(/MAX\(CAST\(l\.seg_marcha AS BIGINT\)\) AS seg\s+FROM v2\.LecturasInversor5min[\s\S]*?GROUP BY e\.equipo_num, e\.codigo, l\.instante/);
  });
});

describe('leerMantenimiento', () => {
  it('arma la respuesta; repuestos null sin intervenciones del mes y 0 con ellas', async () => {
    repo.leerCiclos.mockResolvedValue([ciclo()]);
    repo.leerUbicaciones.mockResolvedValue([ubic]);
    repo.leerOrdenes.mockResolvedValue([{
      intervencion_num: 7, numero_sap: '4001', cero: 'CERO-001', tipo: 'CORRECTIVO', estado: 'ABIERTA', lugar: 'Banco 1', trabajo_min: 90,
      fecha_inicio: D('2026-07-05T10:00:00Z'), fecha_fin: null, retirado_en: D('2026-07-05T10:00:00Z'), llegada_lugar_en: D('2026-07-05T11:00:00Z'),
      regreso_en: null, espera_repuesto_min: 0, prioridad: 'ALTA',
    }]);
    repo.leerRepuestos.mockResolvedValue([{ codigo: 'R1', nombre: 'Sello', tipo_componente: 'Sellos', usados: null, sin_existencia: null, intervenciones_mes: 0 }]);
    let r = await leerMantenimiento({ desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z' });
    expect(r.corte).toBe('2026-08-01T05:00:00.000Z');
    expect(r.ceros[0].cero).toBe('CERO-001');
    expect(r.ordenes[0]).toMatchObject({ columna: 'EN BANCO', horas: 1.5, lugar: 'Banco 1' });
    expect(r.repuestos[0]).toMatchObject({ usadosMes: null, vecesSinExistencia: null });
    repo.leerRepuestos.mockResolvedValue([{ codigo: 'R1', nombre: 'Sello', tipo_componente: 'Sellos', usados: null, sin_existencia: null, intervenciones_mes: 3 }]);
    r = await leerMantenimiento({ desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z' });
    expect(r.repuestos[0]).toMatchObject({ usadosMes: 0, vecesSinExistencia: 0 });
    expect(repo.leerCiclos).toHaveBeenCalledWith(D('2026-08-01T05:00:00Z'));
  });

  it('sin periodo usa ahora como corte; 400 por parametros invalidos', async () => {
    const ahora = D('2026-12-10T15:00:00Z');
    expect((await leerMantenimiento({}, ahora)).corte).toBe(ahora.toISOString());
    await expect(leerMantenimiento({ desde: 'x', hasta: '2026-08-01' })).rejects.toMatchObject({ status: 400 });
    await expect(leerMantenimiento({ desde: '2026-07-01' })).rejects.toMatchObject({ status: 400 });
    await expect(leerMantenimiento({ desde: '2026-08-01', hasta: '2026-07-01' })).rejects.toMatchObject({ status: 400 });
    await expect(leerMantenimiento({ desde: '2026-01-01', hasta: '2026-08-01' })).rejects.toMatchObject({ status: 400 });
  });
});

describe('leerKpi', () => {
  it('0 fallas -> mtbf null; mttr y preventivo null sin datos; top por CERO', async () => {
    repo.leerHorasMes.mockResolvedValue([{ equipo_num: 153, codigo: 'CERO-001', seg: 100 * 3600 }, { equipo_num: 154, codigo: 'CERO-002', seg: 50 * 3600 }]);
    repo.leerUbicaciones.mockResolvedValue([ubic, { ...ubic, equipo_num: 154, codigo: 'CERO-002', lugar_linea: 3 }]);
    const r = await leerKpi({ mes: '2026-07' });
    expect(r.mes).toBe('2026-07');
    expect(r.planta).toMatchObject({ horasMarcha: 150, fallas: 0, mtbf: null, mttr: null, preventivoATiempo: null });
    expect(r.porLinea).toHaveLength(6);
    expect(r.porLinea[1]).toMatchObject({ etiqueta: 'L2', horasMarcha: 100 });
    expect(r.porCero[0]).toMatchObject({ etiqueta: 'CERO-001', horasMarcha: 100, mtbf: null });
  });

  it('con fallas calcula mtbf, mttr y % de preventivos a tiempo (tolerancia)', async () => {
    repo.leerHorasMes.mockResolvedValue([{ equipo_num: 153, codigo: 'CERO-001', seg: 100 * 3600 }]);
    repo.leerUbicaciones.mockResolvedValue([ubic]);
    repo.leerFallasMes.mockResolvedValue([{ equipo_num: 153, fallas: 4 }]);
    repo.leerMttrMes.mockResolvedValue([{ equipo_num: 153, horas: 2 }, { equipo_num: 153, horas: 4 }]);
    repo.leerToleranciaDias.mockResolvedValue(7);
    const prog = D('2026-07-10T00:00:00Z');
    const p = { equipo_num: 153, fecha_programada: prog, fecha_ultima_sap: null, prev_fin: null, cada_dias: 90, plan_desde: null };
    repo.leerPreventivosMes.mockResolvedValue([
      { ...p, fecha_fin: D('2026-07-16T00:00:00Z') }, // dentro de 7 d
      { ...p, fecha_fin: D('2026-07-20T00:00:00Z') }, // tarde
    ]);
    const r = await leerKpi({ mes: '2026-07' });
    expect(r.planta).toMatchObject({ fallas: 4, mtbf: 25, mttr: 3, preventivoATiempo: 50 });
  });

  it('porCero incluye TODOS los CEROS (mas de 12) y los sin horas salen con 0 h', async () => {
    const todos = Array.from({ length: 15 }, (_, i) => ({ ...ubic, equipo_num: 200 + i, codigo: `CERO-${String(i + 1).padStart(3, '0')}` }));
    repo.leerUbicaciones.mockResolvedValue(todos);
    // solo los 13 primeros tienen horas; CERO-015 (el de menos) y CERO-014 no
    repo.leerHorasMes.mockResolvedValue(todos.slice(0, 13).map((u, i) => ({ equipo_num: u.equipo_num, codigo: u.codigo, seg: (100 - i) * 3600 })));
    repo.leerFallasMes.mockResolvedValue([{ equipo_num: 213, fallas: 1 }]);
    const r = await leerKpi({ mes: '2026-07' });
    expect(r.porCero).toHaveLength(15);
    expect(r.porCero.map((f) => f.etiqueta)).toContain('CERO-013');
    expect(r.porCero[12]).toMatchObject({ etiqueta: 'CERO-013', horasMarcha: 88 });
    expect(r.porCero[14]).toMatchObject({ etiqueta: 'CERO-015', horasMarcha: 0, fallas: 0, mtbf: null });
    expect(r.porCero.find((f) => f.etiqueta === 'CERO-015')).toBeDefined();
  });

  it('D-07: horas y fallas van a la linea donde estaba el CERO, aunque al cierre este en otra', async () => {
    repo.leerUbicaciones.mockResolvedValue([{ ...ubic, lugar_linea: 3 }]);
    repo.leerHorasMes.mockResolvedValue([
      { equipo_num: 153, codigo: 'CERO-001', linea: 2, seg: 80 * 3600 },
      { equipo_num: 153, codigo: 'CERO-001', linea: 3, seg: 20 * 3600 },
    ]);
    repo.leerFallasMes.mockResolvedValue([{ equipo_num: 153, linea: 2, fallas: 1 }]);
    const r = await leerKpi({ mes: '2026-09' });
    expect(r.porLinea[1]).toMatchObject({ horasMarcha: 80, fallas: 1 });
    expect(r.porLinea[2]).toMatchObject({ horasMarcha: 20, fallas: 0 });
    expect(r.porCero).toHaveLength(1);
    expect(r.porCero[0]).toMatchObject({ horasMarcha: 100, fallas: 1 });
  });

  it('las fallas que paran la linea completa (sin equipo) suman a su linea y no a un CERO', async () => {
    repo.leerUbicaciones.mockResolvedValue([ubic]);
    repo.leerHorasMes.mockResolvedValue([{ equipo_num: 153, codigo: 'CERO-001', linea: 2, seg: 100 * 3600 }]);
    repo.leerFallasMes.mockResolvedValue([{ equipo_num: 153, linea: 2, fallas: 1 }, { equipo_num: null, linea: 2, fallas: 3 }]);
    const r = await leerKpi({ mes: '2026-09' });
    expect(r.planta.fallas).toBe(4);
    expect(r.porLinea[1]).toMatchObject({ fallas: 4, mtbf: 25 });
    expect(r.porCero[0]).toMatchObject({ fallas: 1, mtbf: 100 });
  });

  it('400 con mes invalido', async () => {
    for (const mes of [undefined, '2026-13', '2026-7', 'julio']) await expect(leerKpi({ mes })).rejects.toMatchObject({ status: 400 });
  });
});
