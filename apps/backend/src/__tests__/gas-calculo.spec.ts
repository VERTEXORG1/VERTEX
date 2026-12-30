import { existsSync } from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { beforeAll, describe, expect, it, vi } from 'vitest';
import { calcular, type Entrada, type Motor, type Salida } from '../domains/gas/calculo.motor';
import { calcularUnaVez, deAUno, enHilo, leerSituacion, type Dependencias } from '../domains/gas/calculo.service';
import { cisternas, estadoEn, eventos, lecturas, type Fila, type Filas } from '../domains/gas/calculo.traductor';
import { getSituacion } from '../domains/gas/situacion.controller';

/* Cálculo de GLP. Datos inventados: no son lecturas de la planta. Lo que necesita el motor real se salta si no está en GLP_DIR. */

const RUTA = process.env.GLP_DIR ? path.join(process.env.GLP_DIR, 'ESTACION_MOTOR.mjs') : '';
const T0 = Date.UTC(2027, 0, 10, 3);
const H = 3_600_000;
const t = (h: number) => new Date(T0 + h * H);

const lectura = (h: number, tanque: string, nivel: number, psi: number, mas: Fila = {}): Fila => ({
  equipo_codigo: `GLP-${tanque}`, instante: t(h), nivel_izq: nivel, nivel_der: nivel, magnatel: null, presion_psi: psi,
  temperatura_c: null, estimado: false, solo_compara: false, del_operario: false, ...mas,
});
const todos = (h: number, n: number, psi: number) => ['T2', 'T3', 'T4', 'T5'].map((id) => lectura(h, id, n, psi));
const estado = (codigo: string, desde: number, hasta: number | null, mas: Fila = {}): Fila => ({
  equipo_codigo: codigo, estado: 1, tipo_evento: null, contraparte_codigo: null, inicio: t(desde), fin: hasta === null ? null : t(hasta),
  consumo_m3h: null, porcentaje: null, ...mas,
});

const FILAS: Filas = {
  lecturas: [...todos(0, 85, 60), ...todos(8, 75, 55), lectura(10, 'T2', 76, 52), ...todos(20, 66, 50)],
  estados: [
    estado('GLP-T2', 0, null), estado('GLP-T3', 0, null), estado('GLP-T4', 0, null),
    estado('GLP-T2', 0, null, { estado: 3, tipo_evento: 'RECIRCULA' }),
    estado('HORNO-4', 0, null), estado('ATOM-90', 0, 12), estado('ATOM-90', 12, null, { porcentaje: 50 }),
    estado('GLP-T2', 9, 11, { estado: 3, tipo_evento: 'RECIBE_LIQUIDO', contraparte_codigo: 'GLP-T5' }),
  ],
  descargues: [],
};

describe('traductor', () => {
  it('junta los tanques del mismo instante, aparta al operario y deja fuera T1', () => {
    const L = lecturas([lectura(1, 'T2', 80, 50), lectura(1, 'T3', 70, 51), lectura(1, 'T1', 10, 10), lectura(1, 'T4', 60, 40, { del_operario: true })]);
    expect(L.map((g) => [g.operario, Object.keys(g.real)])).toEqual([[false, ['T2', 'T3']], [true, ['T4']]]);
    expect(L[0].real.T2).toEqual([80, 80, 50]);
  });
  it('traduce los cambios de estado a los eventos de la página', () => {
    const m3 = { 'Atomizador 90': 780, 'Horno 4': 280 };
    const E = eventos(estadoEn(FILAS.estados, +t(8)), estadoEn(FILAS.estados, +t(9)), +t(9), m3);
    expect(E).toEqual([{ tipo: 'pase', cuando: t(9).toISOString(), a: ['T2'] }]);
    const F = eventos(estadoEn(FILAS.estados, +t(11)), estadoEn(FILAS.estados, +t(12)), +t(12), m3);
    expect(F).toEqual([{ tipo: 'equipo', cuando: t(12).toISOString(), equipo: 'Atomizador 90', estado: 'reducido', pct: 50 }]);
  });
  it('la cisterna reparte como pase aunque T5 no reciba, y la recirculación va después del cierre', () => {
    const recibe = (id: string, desde: number, hasta: number) => estado(`GLP-${id}`, desde, hasta, { estado: 3, tipo_evento: 'RECIBE_LIQUIDO', contraparte_codigo: 'GLP-CIS' });
    const E = [recibe('T5', 0, 2), recibe('T2', 2, 4), estado('GLP-T2', 4, null, { estado: 3, tipo_evento: 'RECIRCULA' })];
    const en = (a: number, b: number) => eventos(estadoEn(E, +t(a)), estadoEn(E, +t(b)), +t(b), {}).map((x) => [x.tipo, x.a, x.desde]);
    expect(en(1, 2)).toEqual([['pase', ['T2'], 'cisterna']]);
    expect(en(3, 4)).toEqual([['cierre', ['T2'], undefined], ['recircula', ['T2'], undefined]]);
  });
  it('el fin del descargue cierra la cisterna, y T5 «solo compara» junto a ella no es otra lectura', () => {
    const f: Filas = {
      lecturas: [lectura(1, 'CIS', 90, 120), lectura(1, 'T5', 50, 90, { solo_compara: true }), lectura(3, 'T5', 70, 100)],
      estados: [], descargues: [{ inicio: t(1), fin: t(3), galones: 9000, propano_pct: null }],
    };
    expect(lecturas(f.lecturas).map((g) => g.t)).toEqual([+t(3)]);
    expect(cisternas(f).cisternas).toEqual([
      { tipo: 'cisterna', cuando: t(1).toISOString(), nivel: 90, psi: 120, t5: 50, galones: 9000 },
      { tipo: 'cisterna', cuando: t(3).toISOString(), nivel: 0, t5: 70, termina: true },
    ]);
  });
});

describe.skipIf(!existsSync(RUTA))('cálculo con el motor real', () => {
  let motor: Motor;
  let entero: Salida;
  const base: Entrada = { filas: FILAS, clima: null, ahora: +t(22), desde: T0, partida: { puntos: [], ajusteId: null }, motorVersion: 'prueba' };
  const sinEnlace = (L: Record<string, unknown>[]) => L.map(({ ref, ajuste_ref, ajuste_id, ...x }) => x);
  const desdeAjuste = (k: number, filas = FILAS): Entrada => {
    const corte = Date.parse(entero.ajustes[k].instante as string);
    return {
      ...base,
      desde: corte + 1000,
      partida: { puntos: JSON.parse(JSON.stringify(entero.ajustes.slice(0, k + 1).map((a) => a.punto_partida))), ajusteId: k + 1 },
      // como gas.leer_datos_calculo
      filas: { ...filas, lecturas: filas.lecturas.filter((f) => +(f.instante as Date) >= corte), estados: filas.estados.filter((f) => f.fin === null || +(f.fin as Date) > corte) },
    };
  };

  beforeAll(async () => {
    motor = await import(/* @vite-ignore */ pathToFileURL(RUTA).href);
    entero = calcular(motor, base);
  }, 60_000);

  it('un ajuste por lectura y una fila por tanque cada 5 minutos y en cada lectura', () => {
    expect(entero.ajustes.map((a) => a.instante)).toEqual([0, 8, 10, 20].map((h) => t(h).toISOString()));
    expect(entero.calculos.length).toBe(4 * (22 * 12 + 1));
    const enLectura = entero.calculos.find((c) => c.instante === t(8).toISOString() && c.equipo === 'GLP-T3');
    expect(enLectura).toMatchObject({ nivel: 75, presion_psi: 55, ajuste_ref: 2 });
  });

  it('retomar desde cualquier punto de partida da lo mismo que desde cero', () => {
    for (let k = 0; k < entero.ajustes.length; k++) {
      const e = desdeAjuste(k);
      const r = calcular(motor, e);
      const desde = new Date(e.desde).toISOString();
      expect(sinEnlace(r.calculos)).toEqual(sinEnlace(entero.calculos.filter((c) => (c.instante as string) >= desde)));
      expect(r.ajustes.map((a) => [a.instante, a.factor_consumo, a.dif_nivel])).toEqual(entero.ajustes.slice(k + 1).map((a) => [a.instante, a.factor_consumo, a.dif_nivel]));
    }
  });

  it('un dato que llega tarde rehace igual que si hubiera estado desde el principio', () => {
    const tarde = { ...FILAS, lecturas: [...FILAS.lecturas, ...todos(14, 72, 53)] };
    const todo = calcular(motor, { ...base, filas: tarde });
    const e = { ...desdeAjuste(2, tarde), desde: +t(14) };
    const r = calcular(motor, e);
    expect(sinEnlace(r.calculos)).toEqual(sinEnlace(todo.calculos.filter((c) => (c.instante as string) >= t(14).toISOString())));
  });

  it('sin ninguna lectura completa no calcula nada', () => {
    const r = calcular(motor, { ...base, filas: { ...FILAS, lecturas: [lectura(0, 'T2', 80, 50)] } });
    expect([r.ajustes, r.calculos, r.actual]).toEqual([[], [], null]);
  });

  it('corre en el hilo aparte con el mismo resultado', async () => {
    const r = await enHilo({ rutaMotor: RUTA, version: Number((motor as Motor).VERSION), entrada: base });
    expect(r.calculos).toEqual(entero.calculos);
  }, 60_000);
});

describe('servicio', () => {
  it('calcula de a uno y junta los pedidos que llegan mientras tanto', async () => {
    let soltar = () => {};
    let veces = 0;
    const pedir = deAUno(() => new Promise<void>((r) => { veces++; soltar = r; }));
    pedir(); pedir(); pedir();
    expect(veces).toBe(1);
    soltar();
    await vi.waitFor(() => expect(veces).toBe(2));
    soltar();
    await new Promise((r) => setImmediate(r));
    expect(veces).toBe(2);
  });

  it('si falla conserva el último resultado bueno', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    const d: Dependencias = {
      repo: {
        leerMarcas: async () => ({ ahora: t(1), ultimoCalculo: null, guardadoHasta: null }),
        primerCambio: async () => null,
        leerPartida: async () => ({ puntos: [], ajusteId: null }),
        leerDatos: async () => ({ filas: FILAS, clima: [] }),
        guardarCalculo: async () => {},
      },
      motor: async () => ({ ruta: 'x', version: 1, motorVersion: '1-x' }),
      calcular: async () => ({ ajustes: [], calculos: [], actual: { bien: true }, avisos: [], proyeccion: [] }),
    };
    await calcularUnaVez(d);
    await calcularUnaVez({ ...d, calcular: async () => { throw new Error('se rompió'); } });
    expect(leerSituacion()).toMatchObject({ calculadoEn: t(1).toISOString(), actual: { bien: true } });
    expect(leerSituacion().fallo?.mensaje).not.toContain('rompió');
  });
});

describe.skipIf(!existsSync(RUTA))('vista y avisos para la página', () => {
  let motor: Motor;
  const base: Entrada = { filas: FILAS, clima: null, ahora: +t(22), desde: T0, partida: { puntos: [], ajusteId: null }, motorVersion: 'prueba' };
  beforeAll(async () => {
    motor = await import(/* @vite-ignore */ pathToFileURL(RUTA).href);
  });

  it('la vista parte de la última lectura y sobrevive a JSON', () => {
    const v = calcular(motor, base).vista as any;
    expect(v).toMatchObject({ instante: +t(22), descargue: null, descargues: [], lectura: { cuando: +t(20) } });
    expect(v.lecturas[0].cuando).toBe(+t(20));
    expect(v.operacion[0].cuando).toBeLessThanOrEqual(+t(20));
    expect(v.g.cuando).toBe(+t(20));
    expect(Array.isArray(v.marcas)).toBe(true);
    expect(JSON.parse(JSON.stringify(v))).toEqual(v);
  });
  it('con un descargue en curso hay motivo y también vista', () => {
    const descargues = [{ descargue_id: 7, inicio: t(21), fin: null, galones: 9000, propano_pct: null }];
    const s = calcular(motor, { ...base, filas: { ...FILAS, descargues } });
    expect(s.actual?.motivo).toBeTruthy();
    expect((s.vista as any).descargue).toEqual({ descargueId: 7, inicio: t(21).toISOString(), galones: 9000, propanoPct: null });
    expect((s.vista as any).descargues).toHaveLength(1);
  });
  it('sin lectura base no hay vista', () => {
    expect(calcular(motor, { ...base, filas: { lecturas: [], estados: [], descargues: [] } }).vista).toBeNull();
  });
  it('los avisos de presión y nivel bajos van primero, y un motor sin ellos no falla', () => {
    const bajas = vi.fn(() => [{ corto: 'Nivel bajo' }]);
    const sin = calcular({ ...motor, bajas: undefined }, base).avisos;
    expect(calcular({ ...motor, bajas }, base).avisos).toEqual([{ corto: 'Nivel bajo' }, ...sin]);
    expect((bajas.mock.calls[0] as unknown[])[3]).toEqual([]);
  });
});

describe('situación con vista', () => {
  const pedir = (query: Record<string, string>) => {
    const res = { json: vi.fn() };
    getSituacion({ query } as never, res as never);
    return res.json.mock.calls[0][0];
  };

  it('sin vista=1 responde como antes; con conocido igual avisa que no cambió; tras un fallo la conserva', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    const d: Dependencias = {
      repo: {
        leerMarcas: async () => ({ ahora: t(2), ultimoCalculo: null, guardadoHasta: null }),
        primerCambio: async () => null,
        leerPartida: async () => ({ puntos: [], ajusteId: null }),
        leerDatos: async () => ({ filas: FILAS, clima: [] }),
        guardarCalculo: async () => {},
      },
      motor: async () => ({ ruta: 'x', version: 1, motorVersion: '1-x' }),
      calcular: async () => ({ ajustes: [], calculos: [], actual: null, avisos: [], proyeccion: [], vista: { instante: 1 } }),
    };
    await calcularUnaVez(d);
    const calculadoEn = t(2).toISOString();
    expect(Object.keys(pedir({})).sort()).toEqual(['actual', 'avisos', 'calculadoEn', 'fallo', 'motorVersion', 'proyeccion']);
    expect(pedir({ vista: '1', conocido: calculadoEn })).toEqual({ calculadoEn, motorVersion: '1-x', fallo: null, sinCambios: true });
    expect(pedir({ vista: '1', conocido: t(1).toISOString() })).toMatchObject({ calculadoEn, vista: { instante: 1 }, proyeccion: [] });
    await calcularUnaVez({ ...d, calcular: async () => { throw new Error('se rompió'); } });
    expect(pedir({ vista: '1' })).toMatchObject({ vista: { instante: 1 }, fallo: { desde: expect.any(String) } });
  });
});
