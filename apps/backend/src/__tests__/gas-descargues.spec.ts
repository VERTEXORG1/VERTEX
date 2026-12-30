import jwt from 'jsonwebtoken';
import sql from 'mssql';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../app';
import { estado } from './permisosFalso';

/* Descargues de cisterna: validación, permisos, «destinos» y petición de cálculo. Sin base: mssql simulado. */

const base = vi.hoisted(() => ({
  llamadas: [] as { texto: string; datos: Record<string, unknown> }[],
  filas: [] as object[],
  detalle: [] as object[],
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
      return { recordset: base.filas, recordsets: [base.filas, base.detalle], rowsAffected: [base.filas.length] };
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

const RUTA = '/api/gas/descargues';
const NUEVO = { clave: CLAVE, inicio: '2026-12-01T08:00:00Z', galones: 9000.5, propanoPct: 70 };
const CORRECCION = { ...NUEVO, descargueId: 4, fin: null };
const FILA = {
  descargue_id: 4, inicio: new Date('2026-12-01T08:00:00Z'), fin: null, galones: 9000.5, propano_pct: 70, registrado_por: OTRO,
  registrado_en: new Date('2026-12-01T08:01:00Z'), reemplaza_a: null, anulada_en: null, anulada_por: null, clave: CLAVE,
};
const DETALLE = {
  estado_id: 9, equipo_codigo: 'GLP-T5', estado: 3, tipo_evento: 'RECIBE_LIQUIDO', contraparte_codigo: 'GLP-CIS',
  inicio: new Date('2026-12-01T08:00:00Z'), fin: null, consumo_m3h: null, porcentaje: null, caudal_gal_h: 1500, descargue_id: 4,
  registrado_por: OTRO, registrado_en: new Date('2026-12-01T08:01:00Z'), reemplaza_a: null, anulada_en: null, anulada_por: null,
};

const enviar = (ruta: string, cuerpo: object, rol = ['CONSULTA']) =>
  request(app).post(`${RUTA}${ruta}`).set('Authorization', token(rol)).send(cuerpo);

type Ruta = [string, (rol?: string[]) => request.Test, string, number];
const ESCRITURAS: Ruta[] = [
  ['registrar', (rol) => enviar('', NUEVO, rol), 'gas.registrar_descargue', 201],
  ['corregir', (rol) => enviar('/corregir', CORRECCION, rol), 'gas.corregir_descargue', 201],
  ['anular', (rol) => enviar('/anular', { descargueId: 4 }, rol), 'gas.anular_descargue', 200],
];
const reintento = () => { base.filas = [{ ...FILA, repetida: true }]; };

beforeEach(() => {
  base.llamadas.length = 0;
  base.filas = [{ ...FILA, repetida: false }];
  base.detalle = [DETALLE];
  base.error = null;
  calculo.pedirCalculo.mockClear();
});

describe('descargues', () => {
  it('registrar: devuelve el descargue y sus filas, sin usuarios ni clave', async () => {
    const r = await enviar('', NUEVO);
    expect(r.body.descargue).toEqual({
      descargueId: 4, inicio: '2026-12-01T08:00:00.000Z', fin: null, galones: 9000.5, propanoPct: 70,
      registradoEn: '2026-12-01T08:01:00.000Z', reemplazaA: null, anuladaEn: null,
    });
    expect(r.body.filas).toEqual([expect.objectContaining({ estadoId: 9, equipo: 'GLP-T5', caudalGalH: 1500, descargueId: 4 })]);
    expect(r.text).not.toContain(CLAVE);
    expect(base.llamadas[0].datos).toMatchObject({ galones: 9000.5, propano_pct: 70, fin: null, destinos: null });
  });

  it.each([['', NUEVO], ['/corregir', CORRECCION]])('POST %s: «destinos» ausente o null es NULL; [] es «[]»', async (ruta, cuerpo) => {
    for (const [destinos, enviado] of [[undefined, null], [null, null], [[], '[]']] as const) {
      base.llamadas.length = 0;
      await enviar(ruta, { ...cuerpo, destinos });
      expect(base.llamadas[0].datos.destinos).toBe(enviado);
    }
  });

  it('las horas de los tanques van en UTC con segundos', async () => {
    await enviar('', { ...NUEVO, destinos: [{ equipo: 'GLP-T5', inicio: '2026-12-01T03:00-05:00', caudalGalH: 1500 }, { equipo: 'GLP-T6', fin: null }] });
    expect(JSON.parse(base.llamadas[0].datos.destinos as string)).toEqual([
      { equipo: 'GLP-T5', inicio: '2026-12-01T08:00:00.000Z', caudal_gal_h: 1500 },
      { equipo: 'GLP-T6' },
    ]);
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
    ['clave', undefined], ['inicio', undefined], ['fin', '2026-12-01'], ['galones', 9000.55], ['galones', '9000'], ['propanoPct', 70.55],
    ['destinos', 'GLP-T5'], ['destinos', [null]], ['destinos', [{}]], ['destinos', [{ equipo: 'GLP-T5', caudal_gal_h: 1 }]],
    ['destinos', [{ equipo: 'GLP-T5', inicio: '2026-12-01T08:00' }]], ['destinos', [{ equipo: 'GLP-T5', caudalGalH: 1.25 }]],
  ])('registrar y corregir: %s = %j', async (campo, valor) => {
    await rechaza(enviar('', { ...NUEVO, [campo]: valor }));
    await rechaza(enviar('/corregir', { ...CORRECCION, [campo]: valor }));
  });

  it.each(['fin', 'galones', 'propanoPct'])('corregir sin «%s»', async (campo) => {
    await rechaza(enviar('/corregir', { ...CORRECCION, [campo]: undefined }));
  });

  it.each([0, 1.5, '4', undefined])('descargueId = %j', async (descargueId) => {
    await rechaza(enviar('/corregir', { ...CORRECCION, descargueId }));
    await rechaza(enviar('/anular', { descargueId }));
  });
});
