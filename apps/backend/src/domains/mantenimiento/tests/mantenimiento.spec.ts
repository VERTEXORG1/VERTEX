import { beforeEach, describe, expect, it, vi } from 'vitest';

const repo = vi.hoisted(() => ({
  leerCiclos: vi.fn(), leerUbicaciones: vi.fn(), mesCerrado: vi.fn(), leerOrdenes: vi.fn(), leerRepuestos: vi.fn(),
  leerPersonal: vi.fn(), leerHorasMes: vi.fn(), leerFallasMes: vi.fn(), leerMttrMes: vi.fn(), leerPreventivosMes: vi.fn(),
  leerToleranciaDias: vi.fn(), leerUltimaLlegada: vi.fn(), leerUltimaSinAtraso: vi.fn(),
  leerHorasHasta: vi.fn(), existeCausaFalla: vi.fn(), leerCausasFalla: vi.fn(), leerHorasTendencia: vi.fn(), leerFallasTendencia: vi.fn(),
}));
vi.mock('../mantenimiento.repository', () => repo);

import { MAX_DIAS, calcularCero, corteEfectivo, columnaOrden, leerKpi, leerMantenimiento, leerTendencia, mesDelCorte, resolverRangoKpi, romano } from '../mantenimiento.service';
import { compartir } from '../mantenimiento.controller';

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
  repo.leerHorasHasta.mockResolvedValue(new Map());
  repo.existeCausaFalla.mockResolvedValue(true);
  repo.leerCausasFalla.mockResolvedValue([]);
  repo.leerHorasTendencia.mockResolvedValue([]);
  repo.leerFallasTendencia.mockResolvedValue([]);
});

describe('ciclo de un CERO', () => {
  it('fechas SAP y de horas, horas al dia SAP y ubicacion', () => {
    const c = calcularCero(ciclo(), ubic, CORTE);
    // inicio = max(vigente_desde, primera lectura) = 01/07 19:05; SAP = +90 d; 360 h en 30.41 dias (inicio -> corte) -> ritmo 11.84 h/dia; cada_horas = 90*24 = 2160
    expect(c.cicloInicio).toBe('2026-07-01T19:05:00.000Z');
    expect(c.fechaSap).toBe('2026-09-29T19:05:00.000Z');
    expect(c.cadaHoras).toBe(2160);
    const ritmo = Math.round((360 / ((CORTE.getTime() - D('2026-07-01T19:05:00Z').getTime()) / 86_400_000)) * 100) / 100;
    expect(c.ritmoHorasDia).toBe(ritmo);
    expect(ritmo).toBe(11.84);
    expect(c.horasCiclo).toBe(360);
    // faltan 1800 h al ritmo promedio del ciclo
    expect(c.fechaHoras).toBe(new Date(CORTE.getTime() + (1800 / ritmo) * 86_400_000).toISOString());
    // SAP en ~59 dias: 360 + 10 * 59.6 h
    expect(c.horasAlSap).toBeGreaterThan(950);
    expect(c.diasCiclo).toBe(30);
    expect(c).toMatchObject({ grupo: 'L2', linea: 2, caja: 'L2-C03', rol: 'BOMBA', cicloNumero: 1, cicloRomano: 'I' });
  });

  it('ritmo = horas del ciclo / dias del ciclo: ciclo de 18 dias con 180 h -> 10 h/dia y fechaHoras = corte + faltan/10', () => {
    const c = calcularCero(ciclo({ prev_ultimo: D('2026-07-14T05:00:00Z'), seg_ciclo: 180 * 3600 }), ubic, CORTE);
    expect(c.ritmoHorasDia).toBe(10);
    expect(c.fechaHoras).toBe(new Date(CORTE.getTime() + ((2160 - 180) / 10) * 86_400_000).toISOString());
  });

  it('CERO parado la ultima semana pero con horas en el ciclo: SI hay fechaHoras', () => {
    const c = calcularCero(ciclo({ prev_ultimo: D('2026-07-14T05:00:00Z'), seg_ciclo: 180 * 3600, seg_7d: 0, n_7d: 0 }), ubic, CORTE);
    expect(c.ritmoHorasDia).toBe(10);
    expect(c.fechaHoras).not.toBeNull();
  });

  it('horasCiclo 0 -> ritmo 0 y fechaHoras null; sin vertexInicio -> ritmo null', () => {
    expect(calcularCero(ciclo({ seg_ciclo: 0 }), ubic, CORTE)).toMatchObject({ ritmoHorasDia: 0, fechaHoras: null });
    expect(calcularCero(ciclo({ primera: null, plan_desde: null }), ubic, CORTE)).toMatchObject({ ritmoHorasDia: null, fechaHoras: null, horasAlSap: null });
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
    expect(columnaOrden({ ...base, estado: 'ANULADA' })).toBe('CERRADA');
    expect(columnaOrden({ ...base, estado: 'ANULADA', espera_repuesto_min: 30, llegada_lugar_en: D('2026-07-02T00:00:00Z') })).toBe('CERRADA');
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
  it('SQL_CICLOS y SQL_HORAS_MES usan CROSS APPLY/subconsulta con MAX(seg_marcha) por l.instante', async () => {
    const src = await import('node:fs').then((fs) => fs.readFileSync(new URL('../mantenimiento.repository.ts', import.meta.url), 'utf8'));
    // ciclos: subconsulta por CERO (i.equipo_num) agrupada por instante, MAX de segundos y MIN de atraso
    expect(src).toMatch(/SELECT l\.instante, MAX\(CAST\(l\.seg_marcha AS BIGINT\)\) AS seg, MIN\(l\.atraso_min\) AS atr\s+FROM red\.LecturasInversor5Min l\s+WHERE l\.equipo_num = i\.equipo_num[\s\S]*?GROUP BY l\.instante/);
    // horas del mes: CROSS APPLY por CERO, MAX por instante
    expect(src).toMatch(/CROSS APPLY \(\s+SELECT l\.instante, MIN\(l\.inversor_num\) AS inversor_num, MAX\(CAST\(l\.seg_marcha AS BIGINT\)\) AS seg\s+FROM red\.LecturasInversor5Min l\s+WHERE l\.equipo_num = e\.equipo_num[\s\S]*?GROUP BY l\.instante/);
    // nunca se suma seg_marcha sin agrupar por instante
    expect(src).not.toMatch(/SUM\(CAST\(l\.seg_marcha/);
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
    await expect(leerMantenimiento({ desde: '2025-01-01', hasta: '2026-08-01' })).rejects.toMatchObject({ status: 400 });
    expect(MAX_DIAS).toBe(366);
    // 366 dias exactos pasan; 367 no
    await expect(leerMantenimiento({ desde: '2025-07-31', hasta: '2026-08-01' })).resolves.toBeDefined();
    await expect(leerMantenimiento({ desde: '2025-07-30', hasta: '2026-08-01' })).rejects.toMatchObject({ status: 400 });
  });
});

describe('leerKpi', () => {
  it('0 fallas -> mtbf null; mttr y preventivo null sin datos; top por CERO', async () => {
    repo.leerHorasMes.mockResolvedValue([{ equipo_num: 153, codigo: 'CERO-001', seg: 100 * 3600 }, { equipo_num: 154, codigo: 'CERO-002', seg: 50 * 3600 }]);
    repo.leerUbicaciones.mockResolvedValue([ubic, { ...ubic, equipo_num: 154, codigo: 'CERO-002', lugar_linea: 3 }]);
    const r = await leerKpi({ mes: '2026-07' });
    expect(r).toMatchObject({ desde: '2026-07-01T05:00:00.000Z', hasta: '2026-08-01T05:00:00.000Z', causa: null });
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

// ---------------------------------------------------------------- reglas nuevas

const SAP = (s: string) => D(`${s}T05:00:00Z`); // medianoche de Colombia
const CORTE_OCT = D('2026-11-01T05:00:00Z');

describe('dias sin medir (SAP contra VERTEX)', () => {
  it('ultima orden 01/09 y primera medicion 10/09 -> 9 dias; VERTEX arranca en la medicion, SAP en la orden', () => {
    const c = calcularCero(ciclo({ primera: D('2026-09-10T15:00:00Z'), plan_desde: null, sap_ultima: SAP('2026-09-01') }), ubic, CORTE_OCT);
    expect(c.diasSinMedir).toBe(9);
    expect(c.sapInicio).toBe('2026-09-01T05:00:00.000Z');
    expect(c.vertexInicio).toBe('2026-09-10T15:00:00.000Z');
    expect(c.cicloInicio).toBe(c.vertexInicio);
  });
  it('primera medicion anterior o igual a S -> 0 dias y VERTEX arranca en S', () => {
    const antes = calcularCero(ciclo({ primera: D('2026-08-01T00:00:00Z'), sap_ultima: SAP('2026-09-01') }), ubic, CORTE_OCT);
    expect(antes).toMatchObject({ diasSinMedir: 0, vertexInicio: '2026-09-01T05:00:00.000Z', sapInicio: '2026-09-01T05:00:00.000Z' });
    const igual = calcularCero(ciclo({ primera: SAP('2026-09-01'), sap_ultima: SAP('2026-09-01') }), ubic, CORTE_OCT);
    expect(igual.diasSinMedir).toBe(0);
  });
  it('sin ninguna medicion VERTEX arranca en S y no hay dias sin medir inventados', () => {
    const c = calcularCero(ciclo({ primera: null, sap_ultima: SAP('2026-09-01') }), ubic, CORTE_OCT);
    expect(c).toMatchObject({ diasSinMedir: 0, vertexInicio: '2026-09-01T05:00:00.000Z' });
  });
  it('los dias se cuentan en calendario de Colombia (10/09 02:00Z es 09/09 21:00 en Colombia -> 8)', () => {
    const c = calcularCero(ciclo({ primera: D('2026-09-10T02:00:00Z'), sap_ultima: SAP('2026-09-01') }), ubic, CORTE_OCT);
    expect(c.diasSinMedir).toBe(8);
  });
  it('S igual o posterior al corte se ignora (como si no hubiera orden)', () => {
    const c = calcularCero(ciclo({ sap_ultima: CORTE_OCT }), ubic, CORTE_OCT);
    expect(c).toMatchObject({ sapInicio: null, diasSinMedir: 0 });
  });
  it('sin S ni P: sapInicio null; inicio del plan / primera lectura', () => {
    expect(calcularCero(ciclo(), ubic, CORTE_OCT)).toMatchObject({ sapInicio: null, diasSinMedir: 0, vertexInicio: '2026-07-01T19:05:00.000Z' });
  });
});

describe('preventivo cerrado (P) contra S y la tolerancia', () => {
  const P = D('2026-09-01T12:00:00Z');
  const dias = (n: number) => new Date(P.getTime() + n * 86_400_000);
  const base = { prev_ultimo: P, n_reinicios: 1, primera: D('2026-07-01T00:00:00Z'), plan_desde: null };
  it('sin S: manda P, 0 dias', () => {
    expect(calcularCero(ciclo(base), ubic, CORTE_OCT)).toMatchObject({ sapInicio: P.toISOString(), vertexInicio: P.toISOString(), diasSinMedir: 0 });
  });
  it('S anterior a P, igual a P y dentro de P + tolerancia (7 d por defecto, limite inclusivo): manda P', () => {
    for (const s of [dias(-10), P, dias(3), dias(7)]) {
      expect(calcularCero(ciclo({ ...base, sap_ultima: s }), ubic, CORTE_OCT)).toMatchObject({ sapInicio: P.toISOString(), vertexInicio: P.toISOString(), diasSinMedir: 0 });
    }
  });
  it('S pasada la tolerancia (P + 7 d + 1 ms): manda S y puede haber dias sin medir', () => {
    const s = new Date(dias(7).getTime() + 1);
    const c = calcularCero(ciclo({ ...base, sap_ultima: s, primera: dias(20) }), ubic, CORTE_OCT);
    expect(c.sapInicio).toBe(s.toISOString());
    expect(c.vertexInicio).toBe(dias(20).toISOString());
    expect(c.diasSinMedir).toBeGreaterThan(10);
  });
  it('usa la tolerancia del parametro (2 d): S = P + 3 d ya manda', () => {
    const c = calcularCero(ciclo({ ...base, sap_ultima: dias(3), tolerancia_dias: 2 }), ubic, CORTE_OCT);
    expect(c.sapInicio).toBe(dias(3).toISOString());
    const c0 = calcularCero(ciclo({ ...base, sap_ultima: dias(2), tolerancia_dias: 2 }), ubic, CORTE_OCT);
    expect(c0.sapInicio).toBe(P.toISOString());
  });
});

describe('orden SAP abierta manda la fecha', () => {
  const S = SAP('2026-09-01');
  it('abierta: fechaSap = su fecha programada y cadaDias = S -> programada', () => {
    const c = calcularCero(ciclo({ sap_ultima: S, sap_abierta_prog: SAP('2026-10-15') }), ubic, CORTE_OCT);
    expect(c.fechaSap).toBe('2026-10-15T05:00:00.000Z');
    expect(c.cadaDias).toBe(44);
  });
  it('sin abierta (la mas reciente esta cerrada): inicio + dias del plan (90)', () => {
    const c = calcularCero(ciclo({ sap_ultima: S, sap_abierta_prog: null }), ubic, CORTE_OCT);
    expect(c.fechaSap).toBe(new Date(S.getTime() + 90 * 86_400_000).toISOString());
    expect(c.cadaDias).toBe(90);
  });
  it('con preventivo P que manda y orden abierta, sigue mandando la fecha programada', () => {
    const c = calcularCero(ciclo({ prev_ultimo: SAP('2026-08-30'), n_reinicios: 1, sap_ultima: S, sap_abierta_prog: SAP('2026-10-15') }), ubic, CORTE_OCT);
    expect(c.sapInicio).toBe('2026-08-30T05:00:00.000Z');
    expect(c.fechaSap).toBe('2026-10-15T05:00:00.000Z');
  });
});

describe('ordenes: anulada sin comparacion SAP; vencida, futura y cerrada', () => {
  const o = (extra: object) => ({
    intervencion_num: 1, numero_sap: '4001', cero: 'CERO-001', equipo_num: 153, tipo: 'PREVENTIVO', estado: 'ABIERTA', lugar: null, trabajo_min: null,
    fecha_inicio: D('2026-09-01T00:00:00Z'), fecha_fin: null, retirado_en: null, llegada_lugar_en: null, regreso_en: null, espera_repuesto_min: null,
    prioridad: 'NORMAL', especialidad: 'ELECTRICA', fecha_programada_sap: D('2026-09-10T00:00:00Z'), fecha_ultima_sap: D('2026-09-01T00:00:00Z'),
    horas_reales_al_ejecutar: null, ...extra,
  });
  const per = { desde: '2026-09-01T05:00:00Z', hasta: '2026-10-01T05:00:00Z' };
  beforeEach(() => {
    repo.leerCiclos.mockResolvedValue([ciclo({ sap_ultima: SAP('2026-09-01'), primera: D('2026-09-02T05:00:00Z') })]);
    repo.leerUbicaciones.mockResolvedValue([ubic]);
  });
  it('ANULADA: columna CERRADA, sap null y no se piden horas', async () => {
    repo.leerOrdenes.mockResolvedValue([o({ estado: 'ANULADA' })]);
    const r = await leerMantenimiento(per);
    expect(r.ordenes[0]).toMatchObject({ columna: 'CERRADA', sap: null, especialidad: 'ELECTRICA' });
    expect(repo.leerHorasHasta).toHaveBeenCalledWith([]);
  });
  it('abierta vencida: pide las horas reales desde vertexInicio hasta el fin del dia SAP', async () => {
    repo.leerOrdenes.mockResolvedValue([o({})]);
    repo.leerHorasHasta.mockResolvedValue(new Map([[0, 36_000]]));
    const r = await leerMantenimiento(per);
    const [items] = repo.leerHorasHasta.mock.calls[0];
    expect(items).toHaveLength(1);
    expect(items[0].desde).toEqual(D('2026-09-02T05:00:00Z'));
    expect(items[0].hasta).toEqual(D('2026-09-11T05:00:00Z')); // 10/09 00:00 + 5 h (Colombia) + 1 dia
    expect(r.ordenes[0].sap).toMatchObject({ horasEseDia: 10, proyectada: false, fechaSap: '2026-09-10T05:00:00.000Z' });
  });
  it('abierta futura: proyectada al ritmo; cerrada: horas guardadas al ejecutarla y sin fechaHoras', async () => {
    repo.leerOrdenes.mockResolvedValue([o({ fecha_programada_sap: D('2026-12-01T00:00:00Z') }), o({ intervencion_num: 2, estado: 'CERRADA', horas_reales_al_ejecutar: 123.46, fecha_fin: D('2026-09-12T00:00:00Z') })]);
    const r = await leerMantenimiento(per);
    expect(r.ordenes[0].sap).toMatchObject({ proyectada: true });
    expect(r.ordenes[0].sap?.horasEseDia).toBeGreaterThan(0);
    expect(r.ordenes[1].sap).toMatchObject({ proyectada: false, horasEseDia: 123.5, fechaHoras: null });
  });
  it('sin fecha programada de SAP o sin CERO en el mapa: sap null', async () => {
    repo.leerOrdenes.mockResolvedValue([o({ fecha_programada_sap: null }), o({ intervencion_num: 3, cero: 'CERO-999' })]);
    const r = await leerMantenimiento(per);
    expect(r.ordenes.map((x) => x.sap)).toEqual([null, null]);
  });
});

describe('rangos de KPI', () => {
  it('mes AAAA-MM -> 05:00Z del dia 1 al 05:00Z del mes siguiente (diciembre cruza el anio)', () => {
    expect(resolverRangoKpi({ mes: '2026-12' })).toEqual({ desde: D('2026-12-01T05:00:00Z'), hasta: D('2027-01-01T05:00:00Z') });
  });
  it('desde/hasta mandan sobre mes; 366 dias pasa y 367 no', () => {
    expect(resolverRangoKpi({ mes: '2026-01', desde: '2026-03-01T05:00:00Z', hasta: '2026-03-08T05:00:00Z' }).hasta).toEqual(D('2026-03-08T05:00:00Z'));
    expect(() => resolverRangoKpi({ desde: '2025-07-31T00:00:00Z', hasta: '2026-08-01T00:00:00Z' })).not.toThrow();
    expect(() => resolverRangoKpi({ desde: '2025-07-30T00:00:00Z', hasta: '2026-08-01T00:00:00Z' })).toThrow(/366/);
  });
  it('400: sin nada, solo uno de los dos, desde >= hasta, fechas ilegibles, mes malo', () => {
    for (const e of [{}, { desde: '2026-03-01' }, { hasta: '2026-03-01' }, { desde: '2026-03-02', hasta: '2026-03-01' }, { desde: '2026-03-01', hasta: '2026-03-01' },
      { desde: 'x', hasta: '2026-03-01' }, { mes: '2026-00' }, { mes: '202607' }]) {
      expect(() => resolverRangoKpi(e), JSON.stringify(e)).toThrowError(expect.objectContaining({ status: 400 }));
    }
  });
  it('leerKpi consulta con el rango pedido y devuelve desde/hasta', async () => {
    const r = await leerKpi({ desde: '2026-03-01T05:00:00Z', hasta: '2026-03-15T05:00:00Z' });
    expect(repo.leerHorasMes).toHaveBeenCalledWith(D('2026-03-01T05:00:00Z'), D('2026-03-15T05:00:00Z'));
    expect(repo.leerToleranciaDias).toHaveBeenCalledWith(D('2026-03-15T05:00:00Z'));
    expect(repo.leerUbicaciones).toHaveBeenCalledWith(D('2026-03-15T04:59:59.999Z'));
    expect(r).toMatchObject({ desde: '2026-03-01T05:00:00.000Z', hasta: '2026-03-15T05:00:00.000Z', causa: null });
  });
});

describe('KPI: causa y MTTR', () => {
  it('causa inexistente (o que no es falla) -> 400 y no consulta fallas', async () => {
    repo.existeCausaFalla.mockResolvedValue(false);
    await expect(leerKpi({ mes: '2026-07', causa: 'NO_EXISTE' })).rejects.toMatchObject({ status: 400 });
    expect(repo.leerFallasMes).not.toHaveBeenCalled();
    await expect(leerKpi({ mes: '2026-07', causa: 5 })).rejects.toMatchObject({ status: 400 });
  });
  it('causa valida (recortada) filtra las fallas; vacia = todas; las causas se devuelven sin filtrar', async () => {
    repo.leerCausasFalla.mockResolvedValue([{ codigo: 'FALLA_MECANICA', nombre: 'Falla mecánica', fallas: 3 }]);
    const r = await leerKpi({ mes: '2026-07', causa: ' FALLA_MECANICA ' });
    expect(repo.existeCausaFalla).toHaveBeenCalledWith('FALLA_MECANICA');
    expect(repo.leerFallasMes).toHaveBeenCalledWith(D('2026-07-01T05:00:00Z'), D('2026-08-01T05:00:00Z'), 'FALLA_MECANICA');
    expect(r.causa).toBe('FALLA_MECANICA');
    expect(r.causas).toEqual([{ codigo: 'FALLA_MECANICA', nombre: 'Falla mecánica', fallas: 3 }]);
    await leerKpi({ mes: '2026-07', causa: '' });
    expect(repo.leerFallasMes).toHaveBeenLastCalledWith(D('2026-07-01T05:00:00Z'), D('2026-08-01T05:00:00Z'), null);
  });
  it('MTTR: las horas de cada reparacion (retirado -> regreso o fecha_fin) se promedian por planta, linea y CERO', async () => {
    repo.leerHorasMes.mockResolvedValue([{ equipo_num: 153, codigo: 'CERO-001', seg: 100 * 3600 }]);
    repo.leerUbicaciones.mockResolvedValue([ubic]);
    repo.leerFallasMes.mockResolvedValue([{ equipo_num: 153, fallas: 2 }]);
    repo.leerMttrMes.mockResolvedValue([{ equipo_num: 153, horas: 1.5 }, { equipo_num: 153, horas: 2.5 }, { equipo_num: 999, horas: 20 }]);
    const r = await leerKpi({ mes: '2026-07' });
    expect(r.porCero[0].mttr).toBe(2);
    expect(r.porLinea[1].mttr).toBe(2);
    expect(r.planta.mttr).toBe(8);
  });
});

describe('tendencia de KPI', () => {
  it('seis meses hasta el pedido, del mas antiguo al mas reciente; mes sin horas -> null', async () => {
    repo.leerHorasTendencia.mockResolvedValue([{ mes: '2026-07', seg: 200 * 3600 }, { mes: '2026-05', seg: 100 * 3600 }]);
    repo.leerFallasTendencia.mockResolvedValue([{ mes: '2026-07', fallas: 4 }]);
    repo.leerMttrMes.mockResolvedValue([{ equipo_num: 1, horas: 3, fin: D('2026-07-10T12:00:00Z') }, { equipo_num: 1, horas: 9, fin: D('2026-06-10T12:00:00Z') }]);
    const r = await leerTendencia({ hasta: '2026-07' });
    expect(r.meses.map((m) => m.mes)).toEqual(['2026-02', '2026-03', '2026-04', '2026-05', '2026-06', '2026-07']);
    expect(r.meses[0]).toMatchObject({ horasMarcha: null, fallas: 0, mtbf: null, mttr: null });
    expect(r.meses[3]).toMatchObject({ horasMarcha: 100, mtbf: null });
    expect(r.meses[4]).toMatchObject({ horasMarcha: null, mttr: 9 });
    expect(r.meses[5]).toMatchObject({ horasMarcha: 200, fallas: 4, mtbf: 50, mttr: 3 });
    expect(r.meses[5]).not.toHaveProperty('etiqueta');
    expect(repo.leerHorasTendencia).toHaveBeenCalledWith(D('2026-02-01T05:00:00Z'), D('2026-08-01T05:00:00Z'));
  });
  it('cruza el anio (hasta 2026-02 -> 2025-09 .. 2026-02) y pasa la causa', async () => {
    const r = await leerTendencia({ hasta: '2026-02', causa: 'FALLA_MECANICA' });
    expect(r.meses.map((m) => m.mes)).toEqual(['2025-09', '2025-10', '2025-11', '2025-12', '2026-01', '2026-02']);
    expect(repo.leerFallasTendencia).toHaveBeenCalledWith(D('2025-09-01T05:00:00Z'), D('2026-03-01T05:00:00Z'), 'FALLA_MECANICA');
  });
  it('preventivo a tiempo se agrupa por mes de Colombia del cierre; 400 con hasta o causa invalidos', async () => {
    repo.leerToleranciaDias.mockResolvedValue(0);
    // 01/08 02:00Z es 31/07 21:00 en Colombia -> cuenta en julio
    repo.leerPreventivosMes.mockResolvedValue([{ equipo_num: 1, fecha_fin: D('2026-08-01T02:00:00Z'), fecha_programada: D('2026-08-05T00:00:00Z'), fecha_ultima_sap: null, prev_fin: null, cada_dias: null, plan_desde: null }]);
    const r = await leerTendencia({ hasta: '2026-08' });
    expect(r.meses[4].preventivoATiempo).toBe(100);
    expect(r.meses[5].preventivoATiempo).toBeNull();
    for (const hasta of [undefined, '2026-13', 'julio']) await expect(leerTendencia({ hasta })).rejects.toMatchObject({ status: 400 });
    repo.existeCausaFalla.mockResolvedValue(false);
    await expect(leerTendencia({ hasta: '2026-07', causa: 'X' })).rejects.toMatchObject({ status: 400 });
  });
});

describe('compartir()', () => {
  it('dos llamadas iguales a la vez comparten una sola consulta; al terminar se olvida', async () => {
    let n = 0;
    let fin!: (v: number) => void;
    const f = () => { n++; return new Promise<number>((r) => { fin = r; }); };
    const a = compartir('k', f);
    const b = compartir('k', f);
    expect(n).toBe(1);
    fin(7);
    expect(await a).toBe(7);
    expect(await b).toBe(7);
    const c = compartir('k', () => { n++; return Promise.resolve(8); });
    expect(await c).toBe(8);
    expect(n).toBe(2);
  });
  it('claves distintas no se comparten; un fallo libera la clave y llega a todos', async () => {
    const f1 = vi.fn().mockResolvedValue(1);
    const f2 = vi.fn().mockResolvedValue(2);
    expect(await Promise.all([compartir('a', f1), compartir('b', f2)])).toEqual([1, 2]);
    const mala = vi.fn().mockRejectedValue(new Error('boom'));
    const [x, y] = await Promise.allSettled([compartir('z', mala), compartir('z', mala)]);
    expect(mala).toHaveBeenCalledTimes(1);
    expect([x.status, y.status]).toEqual(['rejected', 'rejected']);
    expect(await compartir('z', () => Promise.resolve('ok'))).toBe('ok');
  });
});
