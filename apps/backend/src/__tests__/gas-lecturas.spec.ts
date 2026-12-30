import jwt from 'jsonwebtoken';
import sql from 'mssql';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../app';
import { estado } from './permisosFalso';

/* Lecturas de los tanques de GLP: validación, errores de la base, permisos y parámetros. Sin base: mssql simulado. */

const base = vi.hoisted(() => ({
  llamadas: [] as { texto: string; datos: Record<string, unknown> }[],
  filas: [] as object[],
  error: null as unknown,
}));
vi.mock('mssql', async (orig) => {
  const real = await orig<{ default: Record<string, unknown> }>();
  class Request {
    datos: Record<string, unknown> = {};
    // input(nombre, valor) o input(nombre, tipo, valor)
    input(nombre: string, ...resto: unknown[]) {
      this.datos[nombre] = resto[resto.length - 1];
      return this;
    }
    async correr(texto: string) {
      base.llamadas.push({ texto, datos: this.datos });
      if (base.error) throw base.error;
      return { recordset: base.filas, recordsets: [base.filas], rowsAffected: [base.filas.length] };
    }
    execute(t: string) { return this.correr(t); }
    query(t: string) { return this.correr(t); }
  }
  return { ...real, default: { ...real.default, Request } };
});

const calculo = vi.hoisted(() => ({ pedirCalculo: vi.fn() }));
vi.mock('../domains/gas/calculo.service', () => calculo);
vi.mock('../domains/gas/situacion.controller', () => ({ getSituacion: vi.fn(), getHistorial: vi.fn() }));

const app = createApp();
const ACTOR = '11111111-1111-1111-1111-111111111111';
const OTRO = '22222222-2222-2222-2222-222222222222';
const CLAVE = '33333333-3333-3333-3333-333333333333';
const token = (rol: string[]) =>
  `Bearer ${jwt.sign({ userId: ACTOR, username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`;

const RUTA = '/api/gas/lecturas';
const RANGO_OK = { desde: '2026-12-01T00:00:00Z', hasta: '2026-12-02T00:00:00Z' };
const NUEVA = { clave: CLAVE, equipo: 'TANQUE-1', instante: '2026-12-01T10:00:00Z', nivelIzq: 55.5 };
const CORRECCION = { clave: CLAVE, lecturaId: 7, instante: '2026-12-01T10:00:00Z', nivelIzq: 55.5 };

const FILA = {
  lectura_id: '7', equipo_codigo: 'TANQUE-1', instante: new Date('2026-12-01T10:00:00Z'),
  nivel_izq: 55.5, nivel_der: null, magnatel: null, presion_psi: 100.2, temperatura_c: -3.5, estimado: false, origen: 'PAGINA',
  solo_compara: false, del_operario: false,
  registrado_por: OTRO, registrado_en: new Date('2026-12-01T10:01:00Z'), reemplaza_a: null, anulada_en: null, anulada_por: null,
};
const LECTURA = {
  lecturaId: 7, equipo: 'TANQUE-1', instante: '2026-12-01T10:00:00.000Z', nivelIzq: 55.5, nivelDer: null, magnatel: null,
  presionPsi: 100.2, temperaturaC: -3.5, estimado: false, origen: 'PAGINA', registradoEn: '2026-12-01T10:01:00.000Z',
  reemplazaA: null, anuladaEn: null, soloCompara: false, delOperario: false,
};

const ver = (q: object = {}, rol = ['CONSULTA']) => request(app).get(RUTA).query({ ...RANGO_OK, ...q }).set('Authorization', token(rol));
const enviar = (ruta: string, cuerpo: object, rol = ['CONSULTA']) =>
  request(app).post(`${RUTA}${ruta}`).set('Authorization', token(rol)).send(cuerpo);

type Ruta = [string, () => request.Test, string, number];
const LISTAR: Ruta = ['GET', () => ver(), 'gas.listar_lecturas_tanque', 200];
const ESCRITURAS: Ruta[] = [
  ['registrar', () => enviar('', NUEVA), 'gas.registrar_lectura_tanque', 201],
  ['corregir', () => enviar('/corregir', CORRECCION), 'gas.corregir_lectura_tanque', 201],
  ['anular', () => enviar('/anular', { lecturaId: 7 }), 'gas.anular_lectura_tanque', 200],
];
const TODAS: Ruta[] = [LISTAR, ...ESCRITURAS];

/** La única llamada a la base, comprobando el procedimiento */
function llamada(procedimiento: string) {
  expect(base.llamadas).toHaveLength(1);
  expect(base.llamadas[0].texto).toContain(procedimiento);
  return Object.values(base.llamadas[0].datos);
}
/** Momentos (ms) enviados a la base como fecha o como texto ISO */
const momentos = (valores: unknown[]) =>
  valores.flatMap((v) => (v instanceof Date ? [v.getTime()] : typeof v === 'string' && /^\d{4}-\d\d-\d\dT/.test(v) ? [Date.parse(v)] : []));

beforeEach(() => {
  base.llamadas.length = 0;
  base.filas = [{ ...FILA, repetida: false }];
  base.error = null;
  calculo.pedirCalculo.mockClear();
});

describe('respuestas', () => {
  it('GET: lecturas con nombres', async () => {
    base.filas = [{ ...FILA, registrado_por_nombre: 'Ana', anulada_en: new Date('2026-12-01T11:00:00Z'), anulada_por: ACTOR, anulada_por_nombre: 'Luis' }];
    const r = await ver({ equipo: 'TANQUE-1', anuladas: '1' });
    expect(r.status).toBe(200);
    expect(r.body).toEqual({ lecturas: [{ ...LECTURA, registradoPor: 'Ana', anuladaEn: '2026-12-01T11:00:00.000Z', anuladaPor: 'Luis' }] });
    const valores = llamada(LISTAR[2]);
    expect(valores).toEqual(expect.arrayContaining([ACTOR, 'TANQUE-1']));
    expect(momentos(valores)).toEqual(expect.arrayContaining([Date.parse(RANGO_OK.desde), Date.parse(RANGO_OK.hasta)]));
    expect(valores.some((v) => v === true || v === 1)).toBe(true);
  });

  it('GET sin filas → lista vacía y sin anuladas', async () => {
    base.filas = [];
    const r = await ver();
    expect(r.body).toEqual({ lecturas: [] });
    expect(llamada(LISTAR[2]).some((v) => v === true || v === 1)).toBe(false);
  });

  it.each(ESCRITURAS)('%s: lectura sin identificadores de usuario', async (_n, pedir, procedimiento, status) => {
    base.filas = [{ ...FILA, anulada_por: OTRO, repetida: false }];
    const r = await pedir();
    expect(r.status).toBe(status);
    expect(r.body.lectura).toMatchObject(LECTURA);
    expect(r.body.lectura.registradoPor ?? null).toBeNull();
    expect(r.body.lectura.anuladaPor ?? null).toBeNull();
    expect(r.text).not.toContain(OTRO);
    if (status === 201) expect(r.body.repetida).toBe(false);
    expect(llamada(procedimiento)).toContain(ACTOR);
  });

  it.each(ESCRITURAS.slice(0, 2))('%s: reintento → 200 repetida', async (_n, pedir) => {
    base.filas = [{ ...FILA, repetida: true }];
    const r = await pedir();
    expect(r.status).toBe(200);
    expect(r.body).toMatchObject({ lectura: LECTURA, repetida: true });
  });

  it.each([['', NUEVA], ['/corregir', CORRECCION], ['/anular', { lecturaId: 7 }]])('POST %s: el actor es el de la sesión', async (ruta, cuerpo) => {
    await enviar(ruta, { ...cuerpo, actor_id: OTRO, actorId: OTRO, userId: OTRO, registradoPor: OTRO });
    expect(base.llamadas).toHaveLength(1);
    const valores = Object.values(base.llamadas[0].datos);
    expect(valores).toContain(ACTOR);
    expect(valores).not.toContain(OTRO);
  });

  it.each([['', NUEVA], ['/corregir', CORRECCION]])('POST %s: instante con desfase llega en UTC y las mediciones tal cual', async (ruta, cuerpo) => {
    const medidas = { nivelIzq: 55.5, nivelDer: 44.4, magnatel: 33.3, presionPsi: 101.1, temperaturaC: -3.5 };
    const r = await enviar(ruta, { ...cuerpo, ...medidas, instante: '2026-12-01T05:00:00-05:00', estimado: true, origen: 'CHAT' });
    expect(r.status).toBe(201);
    const valores = Object.values(base.llamadas[0].datos);
    expect(momentos(valores)).toEqual([Date.parse('2026-12-01T10:00:00Z')]);
    expect(valores).toEqual(expect.arrayContaining([...Object.values(medidas), 'CHAT', CLAVE]));
  });
});

describe('marcas y cálculo', () => {
  const marcas = () => [base.llamadas[0].datos.solo_compara, base.llamadas[0].datos.del_operario];

  it.each([['', NUEVA], ['/corregir', CORRECCION]])('POST %s: sin marcas envía NULL (al corregir se conservan)', async (ruta, cuerpo) => {
    await enviar(ruta, cuerpo);
    expect(marcas()).toEqual([null, null]);
  });

  it.each([['', NUEVA], ['/corregir', CORRECCION]])('POST %s: las marcas enviadas llegan', async (ruta, cuerpo) => {
    base.filas = [{ ...FILA, solo_compara: true, del_operario: false, repetida: false }];
    const r = await enviar(ruta, { ...cuerpo, soloCompara: true, delOperario: false });
    expect(marcas()).toEqual([true, false]);
    expect(r.body.lectura).toMatchObject({ soloCompara: true, delOperario: false });
  });

  it.each(ESCRITURAS)('%s: pide el cálculo tras guardar, también en un reintento', async (_n, pedir) => {
    base.filas = [{ ...FILA, repetida: true }];
    await pedir();
    expect(calculo.pedirCalculo).toHaveBeenCalledTimes(1);
  });

  it.each(ESCRITURAS)('%s: si la base falla no pide el cálculo', async (_n, pedir) => {
    base.error = Object.assign(new sql.RequestError('x', 'EREQUEST'), { number: 50409 });
    await pedir();
    expect(calculo.pedirCalculo).not.toHaveBeenCalled();
  });
});

const MEDIDAS = ['nivelIzq', 'nivelDer', 'magnatel', 'presionPsi', 'temperaturaC'];
const MALOS: [string, unknown][] = [
  ...['abc', '', 123, undefined].map((v): [string, unknown] => ['clave', v]),
  ...['2026-12-01T10:00:00', '2026-12-01', '2026-02-30T10:00:00Z', '2026-13-01T10:00:00Z', '2026-12-01T25:00:00Z', 'ayer', undefined]
    .map((v): [string, unknown] => ['instante', v]),
  ...MEDIDAS.flatMap((campo) => ['50', true, 50.55, 10000, -10000].map((v): [string, unknown] => [campo, v])),
  ['estimado', 'true'],
  ['estimado', 1],
  ['soloCompara', 'true'],
  ['delOperario', null],
  ['origen', 'OTRO'],
];
const IDS_MALOS = [0, -1, 1.5, '7', 'x', true, null, undefined];

describe('400 sin llamar a la base', () => {
  async function rechaza(pedido: request.Test) {
    const r = await pedido;
    expect(r.status).toBe(400);
    expect(typeof r.body.error).toBe('string');
    expect(base.llamadas).toHaveLength(0);
  }

  it.each(MALOS)('registrar y corregir: %s = %j', async (campo, valor) => {
    await rechaza(enviar('', { ...NUEVA, [campo]: valor }));
    await rechaza(enviar('/corregir', { ...CORRECCION, [campo]: valor }));
  });

  it.each(['', 'X'.repeat(31), undefined])('registrar: equipo = %j', async (equipo) => {
    await rechaza(enviar('', { ...NUEVA, equipo }));
  });

  it.each(IDS_MALOS)('corregir y anular: lecturaId = %j', async (lecturaId) => {
    await rechaza(enviar('/corregir', { ...CORRECCION, lecturaId }));
    await rechaza(enviar('/anular', { lecturaId }));
  });

  it.each([
    { desde: '2026-12-01T00:00:00' },
    { hasta: '2026-12-02' },
    { desde: '2026-02-30T00:00:00Z' },
    { hasta: 'mañana' },
    { desde: '2025-01-01T00:00:00Z', hasta: '2026-03-01T00:00:00Z' },
    { equipo: 'X'.repeat(31) },
  ])('GET %j', async (q) => {
    await rechaza(ver(q));
  });
});

describe('errores de la base', () => {
  const lanzado = (number: number, mensaje: string) => Object.assign(new sql.RequestError(mensaje, 'EREQUEST'), { number });

  it.each([[50400, 400], [50403, 403], [50404, 404], [50409, 409]])('THROW %i → %i con el mensaje', async (numero, status) => {
    base.error = lanzado(numero, 'Mensaje del procedimiento.');
    for (const [nombre, pedir] of TODAS) {
      const r = await pedir();
      expect(r.status, nombre).toBe(status);
      expect(r.body, nombre).toEqual({ error: 'Mensaje del procedimiento.' });
    }
  });

  it.each([
    ['base caída', () => new sql.ConnectionError('detalle-secreto', 'ESOCKET'), 503],
    ['otro número', () => lanzado(547, 'detalle-secreto'), 500],
    ['otro error', () => new Error('detalle-secreto'), 500],
  ] as const)('%s → %#', async (_n, error, status) => {
    base.error = error();
    const consola = vi.spyOn(console, 'error').mockImplementation(() => {});
    for (const [nombre, pedir] of TODAS) {
      const r = await pedir();
      expect(r.status, nombre).toBe(status);
      expect(typeof r.body.error).toBe('string');
      expect(r.text).not.toContain('detalle-secreto');
    }
    consola.mockRestore();
  });
});

describe('permisos', () => {
  const soloGas = ['CONSULTA_GLP'];
  const pedirComo = (rol: string[]) => [
    ver({}, rol),
    enviar('', NUEVA, rol),
    enviar('/corregir', CORRECCION, rol),
    enviar('/anular', { lecturaId: 7 }, rol),
  ];
  const estados = async (rol: string[]) => {
    const r: number[] = [];
    for (const p of pedirComo(rol)) r.push((await p).status);
    return r;
  };

  it('sin sesión → 401', async () => {
    expect((await request(app).get(RUTA).query(RANGO_OK)).status).toBe(401);
    for (const ruta of ['', '/corregir', '/anular']) expect((await request(app).post(RUTA + ruta).send(NUEVA)).status, ruta).toBe(401);
    expect(base.llamadas).toHaveLength(0);
  });

  it('solo gas con VER: ve, no escribe', async () => {
    expect(await estados(soloGas)).toEqual([200, 403, 403, 403]);
    expect(base.llamadas).toHaveLength(1);
  });

  it('solo gas con EDITAR: las cuatro', async () => {
    estado.areas.set(ACTOR, { INSUMOS_GAS: 'EDITAR' });
    expect(await estados(soloGas)).toEqual([200, 201, 201, 200]);
  });

  it.each([['CONSULTA'], ['CONSULTA_GLP']])('%s con el área en NO → 403', async (rol) => {
    estado.areas.set(ACTOR, { INSUMOS_GAS: 'NO' });
    expect(await estados([rol])).toEqual([403, 403, 403, 403]);
    expect(base.llamadas).toHaveLength(0);
  });

  it('planta con VER en gas: no escribe', async () => {
    estado.areas.set(ACTOR, { INSUMOS_GAS: 'VER' });
    expect(await estados(['CONSULTA'])).toEqual([200, 403, 403, 403]);
  });
});
