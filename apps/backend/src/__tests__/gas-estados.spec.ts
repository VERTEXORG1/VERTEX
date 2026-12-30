import jwt from 'jsonwebtoken';
import sql from 'mssql';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../app';
import { estado } from './permisosFalso';

/* Estados de GLP: validación, permisos, parámetros y petición de cálculo. Sin base: mssql simulado. */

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
const lanzado = (number: number) => Object.assign(new sql.RequestError('Mensaje del procedimiento.', 'EREQUEST'), { number });

const RUTA = '/api/gas/estados';
const NUEVO = { clave: CLAVE, equipo: 'GLP-T1', estado: 1, inicio: '2026-12-01T10:00:00Z', porcentaje: 80.5 };
const COMPLETO = { fin: null, tipoEvento: null, contraparte: null, consumoM3h: null, porcentaje: null, caudalGalH: null };
const CORRECCION = { ...COMPLETO, clave: CLAVE, estadoId: 7, estado: 2, inicio: '2026-12-01T10:00:00Z' };
const FILA = {
  estado_id: 7, equipo_num: 3, equipo_codigo: 'GLP-T1', estado: 1, tipo_evento: null, contraparte_codigo: null,
  inicio: new Date('2026-12-01T10:00:00Z'), fin: null, consumo_m3h: null, porcentaje: 80.5, caudal_gal_h: null, descargue_id: null,
  registrado_por: OTRO, registrado_en: new Date('2026-12-01T10:01:00Z'), reemplaza_a: null, anulada_en: null, anulada_por: null,
};
const REGISTRO = {
  estadoId: 7, equipo: 'GLP-T1', estado: 1, tipoEvento: null, contraparte: null, inicio: '2026-12-01T10:00:00.000Z', fin: null,
  consumoM3h: null, porcentaje: 80.5, caudalGalH: null, descargueId: null, registradoEn: '2026-12-01T10:01:00.000Z',
  reemplazaA: null, anuladaEn: null,
};

const enviar = (ruta: string, cuerpo: object, rol = ['CONSULTA']) =>
  request(app).post(`${RUTA}${ruta}`).set('Authorization', token(rol)).send(cuerpo);
const listar = (q: object = {}, rol = ['CONSULTA']) =>
  request(app).get(RUTA).query({ desde: '2026-12-01T00:00:00Z', hasta: '2026-12-02T00:00:00Z', ...q }).set('Authorization', token(rol));

type Ruta = [string, (rol?: string[]) => request.Test, string, number];
const ESCRITURAS: Ruta[] = [
  ['registrar', (rol) => enviar('', NUEVO, rol), 'gas.registrar_estado_equipo', 201],
  ['corregir', (rol) => enviar('/corregir', CORRECCION, rol), 'gas.corregir_estado_equipo', 201],
  ['anular', (rol) => enviar('/anular', { estadoId: 7 }, rol), 'gas.anular_estado_equipo', 200],
];
const reintento = () => { base.filas = [{ ...FILA, repetida: true }]; };

beforeEach(() => {
  base.llamadas.length = 0;
  base.filas = [{ ...FILA, repetida: false }];
  base.error = null;
  calculo.pedirCalculo.mockClear();
});

describe('estados', () => {
  it('registrar: parámetros y respuesta sin usuarios', async () => {
    const r = await enviar('', { ...NUEVO, inicio: '2026-12-01T05:00:00.123-05:00' });
    expect(r.body).toEqual({ registro: REGISTRO, repetida: false });
    expect(base.llamadas[0].datos).toMatchObject({
      equipo_codigo: 'GLP-T1', estado: 1, porcentaje: 80.5, fin: null, tipo_evento: null, clave: CLAVE,
      inicio: new Date('2026-12-01T10:00:00.123Z'),
    });
  });

  it('GET: lista con nombres, equipo y anuladas', async () => {
    base.filas = [{ ...FILA, registrado_por_nombre: 'Ana', anulada_por_nombre: null }];
    const r = await listar({ equipo: 'GLP-T1', anuladas: '1' });
    expect(r.body).toEqual({ estados: [{ ...REGISTRO, registradoPor: 'Ana', anuladaPor: null }] });
    expect(base.llamadas[0].texto).toBe('gas.listar_estados_equipo');
    expect(base.llamadas[0].datos).toMatchObject({ actor_id: ACTOR, equipo_codigo: 'GLP-T1', incluir_anuladas: true });
    expect(calculo.pedirCalculo).not.toHaveBeenCalled();
  });

  it('GET con VER (solo gas) sí; con el área en NO no', async () => {
    expect((await listar({}, ['CONSULTA_GLP'])).status).toBe(200);
    estado.areas.set(ACTOR, { INSUMOS_GAS: 'NO' });
    expect((await listar({}, ['CONSULTA_GLP'])).status).toBe(403);
  });
});

describe('comunes', () => {
  it.each(ESCRITURAS)('%s: procedimiento, actor de la sesión, estado y cálculo', async (_n, pedir, procedimiento, status) => {
    const r = await pedir();
    expect(r.status).toBe(status);
    expect(base.llamadas).toHaveLength(1);
    expect(base.llamadas[0].texto).toBe(procedimiento);
    expect(base.llamadas[0].datos.actor_id).toBe(ACTOR);
    expect(r.text).not.toContain(OTRO);
    expect(calculo.pedirCalculo).toHaveBeenCalledTimes(1);
  });

  it.each(ESCRITURAS.slice(0, 2))('%s: doble envío → 200 repetida y pide el cálculo', async (_n, pedir) => {
    reintento();
    const r = await pedir();
    expect(r.status).toBe(200);
    expect(r.body.repetida).toBe(true);
    expect(calculo.pedirCalculo).toHaveBeenCalledTimes(1);
  });

  it.each([[50400, 400], [50403, 403], [50404, 404], [50409, 409]])('THROW %i → %i sin pedir cálculo', async (numero, status) => {
    base.error = lanzado(numero);
    for (const [nombre, pedir] of ESCRITURAS) {
      const r = await pedir();
      expect(r.status, nombre).toBe(status);
      expect(r.body, nombre).toEqual({ error: 'Mensaje del procedimiento.' });
    }
    expect(calculo.pedirCalculo).not.toHaveBeenCalled();
  });
});

describe('permisos', () => {
  const codigos = async () => {
    const r: number[] = [];
    for (const [, pedir] of ESCRITURAS) r.push((await pedir(['CONSULTA_GLP'])).status);
    return r;
  };

  it('solo gas con VER: no escribe', async () => {
    expect(await codigos()).toEqual([403, 403, 403]);
    expect(base.llamadas).toHaveLength(0);
  });

  it('solo gas con EDITAR: las tres', async () => {
    estado.areas.set(ACTOR, { INSUMOS_GAS: 'EDITAR' });
    expect(await codigos()).toEqual([201, 201, 200]);
  });

  it('sin el área → 403; sin sesión → 401', async () => {
    estado.areas.set(ACTOR, { INSUMOS_GAS: 'NO' });
    expect(await codigos()).toEqual([403, 403, 403]);
    expect((await request(app).post(RUTA).send(NUEVO)).status).toBe(401);
    expect(base.llamadas).toHaveLength(0);
  });
});

async function rechaza(pedido: request.Test) {
  const r = await pedido;
  expect(r.status).toBe(400);
  expect(typeof r.body.error).toBe('string');
  expect(base.llamadas).toHaveLength(0);
  expect(calculo.pedirCalculo).not.toHaveBeenCalled();
}

describe('400 sin llegar a la base', () => {
  it.each([
    ['estado', 0], ['estado', 5], ['estado', 1.5], ['estado', '1'], ['clave', 'x'], ['inicio', '2026-12-01T10:00:00'],
    ['inicio', '2026-12-01T10:00:00.1234Z'], ['fin', 'ayer'], ['porcentaje', 80.55], ['consumoM3h', '10'], ['caudalGalH', 1_000_000],
    ['tipoEvento', 'X'.repeat(81)], ['contraparte', 5],
  ])('registrar y corregir: %s = %j', async (campo, valor) => {
    await rechaza(enviar('', { ...NUEVO, [campo]: valor }));
    await rechaza(enviar('/corregir', { ...CORRECCION, [campo]: valor }));
  });

  it.each(Object.keys(COMPLETO))('corregir sin «%s»', async (campo) => {
    await rechaza(enviar('/corregir', { ...CORRECCION, [campo]: undefined }));
  });

  it.each([0, -1, 1.5, '7', 2_147_483_648, undefined])('estadoId = %j', async (estadoId) => {
    await rechaza(enviar('/corregir', { ...CORRECCION, estadoId }));
    await rechaza(enviar('/anular', { estadoId }));
  });

  it('registrar sin equipo y GET con rango de más de 400 días', async () => {
    await rechaza(enviar('', { ...NUEVO, equipo: undefined }));
    await rechaza(listar({ desde: '2025-01-01T00:00:00Z' }));
  });
});
