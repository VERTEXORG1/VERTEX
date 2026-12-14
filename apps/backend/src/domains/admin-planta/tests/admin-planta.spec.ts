import jwt from 'jsonwebtoken';
import sql from 'mssql';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import { PlantaError, traducir } from '../admin-planta.db';

type Fila = Record<string, unknown>;
type Impl = (nombre: string, params: [string, unknown, unknown][]) => Promise<{ recordset: Fila[]; recordsets: Fila[][] }>;

const hoy = '2026-11-29T00:00:00.000Z';
const res = (...sets: Fila[][]) => ({ recordset: sets[0] ?? [], recordsets: sets });

const { ejecutarSp } = vi.hoisted(() => ({ ejecutarSp: vi.fn() }));

vi.mock('../admin-planta.db', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../admin-planta.db')>()),
  ejecutarSp,
}));

// La reautenticación real consulta la base: se sustituye por una comparación simple.
vi.mock('../../identity/identity.service', async (importOriginal) => {
  const real = await importOriginal<typeof import('../../identity/identity.service')>();
  return {
    ...real,
    verificarPasswordPropia: vi.fn(async (_id: string, password: string) => {
      if (password !== 'clave-buena') throw new real.PasswordActualError();
    }),
  };
});

const app = createApp();
const auth = (rol: string[]) => ({
  Authorization: `Bearer ${jwt.sign({ userId: '1', username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`,
});
const admin = auth(['ADMINISTRADOR']);
const MAC = '24:6F:28:AA:BB:CC';

function conflicto(codigo: string, texto: string) {
  return new PlantaError(409, texto, codigo);
}

let impl: Impl;
beforeEach(() => {
  impl = async () => res([{ cambio: true }]);
  ejecutarSp.mockReset();
  ejecutarSp.mockImplementation((n: string, p: [string, unknown, unknown][]) => impl(n, p));
});

describe('seguridad (D1)', () => {
  const rutas: [string, string][] = [
    ['get', '/api/admin/distribucion'],
    ['get', '/api/admin/arbol'],
    ['get', '/api/admin/cajas/L1-C01'],
    ['get', '/api/admin/nodos'],
    ['post', '/api/admin/cajas/L1-C01/activar'],
    ['post', '/api/admin/nodos'],
    ['post', '/api/admin/inversores'],
  ];

  it('sin token responde 401', async () => {
    for (const [m, ruta] of rutas) {
      expect((await (request(app) as never as Record<string, (r: string) => request.Test>)[m](ruta)).status, ruta).toBe(401);
    }
  });

  it('otros roles reciben 403, también para leer', async () => {
    for (const rol of ['ING_MANTENIMIENTO', 'CONSULTA']) {
      for (const [m, ruta] of rutas) {
        const r = await (request(app) as never as Record<string, (r: string) => request.Test>)[m](ruta).set(auth([rol]));
        expect(r.status, `${rol} ${ruta}`).toBe(403);
      }
    }
    expect(ejecutarSp).not.toHaveBeenCalled();
  });
});

describe('lecturas anidadas', () => {
  it('distribución: línea → cajas → tomas', async () => {
    impl = async () =>
      res(
        [
          {
            linea: 1, posicion: 1, caja: 'L1-C01', estado: 'ACTIVA_CON_NODO', activa: true, caja_num: 1, observaciones: null,
            nodo_mac: 'AABBCCDDEEFF', nodo_nombre: 'Nodo 1', nodo_desde: hoy, firmware_version: '1.0', intervalo_envio_min: 5, tomas_activas: 2,
          },
          { linea: 1, posicion: 2, caja: 'L1-C02', estado: 'APAGADA', activa: false, observaciones: null, nodo_mac: null, tomas_activas: 2 },
          { linea: 2, posicion: 1, caja: 'L2-C01', estado: 'APAGADA', activa: false, nodo_mac: null, tomas_activas: 2 },
        ],
        [
          { caja: 'L1-C01', toma: 1, conectada: true, inversor_serie: 'S1', inversor_modelo: 'GA500', perfil: 'GA500', cero: 'CERO-010', sonda_rom: '28FF000000000001', sonda_alias: null, inversor_desde: hoy },
          { caja: 'L1-C01', toma: 2, conectada: false, inversor_serie: null, cero: null, sonda_rom: null },
        ],
      );
    const r = await request(app).get('/api/admin/distribucion?linea=1').set(admin);
    expect(r.status).toBe(200);
    expect(ejecutarSp.mock.calls[0][1]).toEqual([['linea', expect.anything(), 1]]);
    expect(r.body.lineas.map((l: { linea: number }) => l.linea)).toEqual([1, 2]);
    expect(r.body.lineas[0].cajas).toHaveLength(2);
    const caja = r.body.lineas[0].cajas[0];
    expect(caja).toMatchObject({
      caja: 'L1-C01', estado: 'ACTIVA_CON_NODO', caja_num: 1, tomas_activas: 2,
      nodo: { mac: 'AABBCCDDEEFF', nombre: 'Nodo 1', firmware_version: '1.0', intervalo_envio_min: 5 },
    });
    expect(caja.tomas[0]).toEqual({
      toma: 1, inversor_num: null, conectada: true,
      inversor: { serie: 'S1', modelo: 'GA500', perfil: 'GA500', desde: hoy },
      cero: 'CERO-010', sonda: { rom: '28FF000000000001', alias: null },
    });
    expect(caja.tomas[1]).toMatchObject({ toma: 2, inversor: null, cero: null, sonda: null });
    expect(r.body.lineas[0].cajas[1]).toMatchObject({ nodo: null, tomas: [] });
  });

  it('árbol: línea → caja → nodo → tomas, con solo_activas', async () => {
    impl = async () =>
      res([
        { linea: 3, posicion: 1, caja: 'L3-C01', estado: 'ACTIVA_CON_NODO', nodo_mac: 'AABBCCDDEEFF', nodo_nombre: 'N', toma: 1, inversor_serie: 'S1', inversor_modelo: 'GA500', cero: 'CERO-010' },
        { linea: 3, posicion: 1, caja: 'L3-C01', estado: 'ACTIVA_CON_NODO', nodo_mac: 'AABBCCDDEEFF', nodo_nombre: 'N', toma: 2, inversor_serie: null, cero: null },
        { linea: 3, posicion: 2, caja: 'L3-C02', estado: 'ACTIVA_SIN_NODO', nodo_mac: null, toma: null },
      ]);
    const r = await request(app).get('/api/admin/arbol?linea=3&solo_activas=true').set(admin);
    expect(r.status).toBe(200);
    expect(ejecutarSp.mock.calls[0][1]).toEqual([['linea', expect.anything(), 3], ['solo_activas', expect.anything(), true]]);
    expect(r.body).toEqual({
      lineas: [
        {
          linea: 3,
          cajas: [
            {
              linea: 3, posicion: 1, caja: 'L3-C01', estado: 'ACTIVA_CON_NODO', nodo: { mac: 'AABBCCDDEEFF', nombre: 'N' },
              tomas: [
                { toma: 1, inversor: { serie: 'S1', modelo: 'GA500' }, cero: 'CERO-010' },
                { toma: 2, inversor: null, cero: null },
              ],
            },
            { linea: 3, posicion: 2, caja: 'L3-C02', estado: 'ACTIVA_SIN_NODO', nodo: null, tomas: [] },
          ],
        },
      ],
    });
  });

  it('detalle de caja: caja, nodo, tomas e historial', async () => {
    impl = async () =>
      res(
        [{ linea: 2, posicion: 4, caja: 'L2-C04', estado: 'ACTIVA_CON_NODO' }],
        [{ mac: 'AABBCCDDEEFF', nombre: 'N' }],
        [{ toma: 1, conectada: true, inversor_serie: 'S1', inversor_modelo: 'GA500', cero: null }],
        [{ mac: 'AABBCCDDEEFF', desde: hoy, hasta: null }],
      );
    const r = await request(app).get('/api/admin/cajas/l2-c04').set(admin);
    expect(r.status).toBe(200);
    expect(r.body).toMatchObject({ caja: { caja: 'L2-C04' }, nodo: { mac: 'AABBCCDDEEFF' }, historial: [{ hasta: null }] });
    expect(r.body.tomas[0].inversor).toMatchObject({ serie: 'S1' });
  });

  it('400 con línea o código de caja inválidos', async () => {
    expect((await request(app).get('/api/admin/distribucion?linea=7').set(admin)).status).toBe(400);
    expect((await request(app).get('/api/admin/arbol?linea=x').set(admin)).status).toBe(400);
    expect((await request(app).get('/api/admin/cajas/L9-C99').set(admin)).status).toBe(400);
    expect((await request(app).get('/api/admin/nodos/XYZ/historial').set(admin)).status).toBe(400);
  });

  it('404 de caja inexistente', async () => {
    impl = async () => {
      throw new PlantaError(404, 'La caja no existe.', null);
    };
    const r = await request(app).get('/api/admin/cajas/L1-C01').set(admin);
    expect(r.status).toBe(404);
    expect(r.body.mensaje).toBe('La caja no existe.');
  });

  it('lista nodos e historial con la MAC normalizada', async () => {
    impl = async () => res([{ mac: 'AABBCCDDEEFF', caja: null }]);
    expect((await request(app).get('/api/admin/nodos').set(admin)).body.nodos).toHaveLength(1);
    const h = await request(app).get('/api/admin/nodos/aa-bb-cc-dd-ee-ff/historial').set(admin);
    expect(h.status).toBe(200);
    expect(ejecutarSp.mock.calls[1][1]).toEqual([['mac', expect.anything(), 'AABBCCDDEEFF']]);
  });
});

describe('escrituras: validación (400)', () => {
  it('exigen motivo', async () => {
    const casos: [string, string, object][] = [
      ['post', '/api/admin/cajas/L1-C01/activar', {}],
      ['post', '/api/admin/cajas/L1-C01/desactivar', { motivo: '  ' }],
      ['patch', '/api/admin/cajas/L1-C01', { observaciones: 'x' }],
      ['post', '/api/admin/nodos', { mac: MAC }],
      ['post', '/api/admin/cajas/L1-C01/nodo', { mac: MAC }],
      ['post', '/api/admin/nodos/AABBCCDDEEFF/retirar', {}],
      ['post', '/api/admin/cajas/L1-C01/tomas', { accion: 'AGREGAR' }],
      ['post', '/api/admin/inversores', { modelo: 'GA500', serie: 'S1' }],
      ['post', '/api/admin/cajas/L1-C01/tomas/1/inversor', { serie: 'S1' }],
    ];
    for (const [m, ruta, body] of casos) {
      const r = await (request(app) as never as Record<string, (r: string) => request.Test>)[m](ruta).set(admin).send(body);
      expect(r.status, ruta).toBe(400);
      expect(r.body.mensaje, ruta).toBe('El motivo es obligatorio.');
    }
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('rechazan datos mal formados', async () => {
    const m = { motivo: 'x' };
    const post = (ruta: string, body: object) => request(app).post(ruta).set(admin).send({ ...m, ...body });
    expect((await post('/api/admin/nodos', { mac: '123' })).status).toBe(400);
    expect((await post('/api/admin/nodos', { mac: MAC, intervalo_envio_min: 0 })).status).toBe(400);
    expect((await post('/api/admin/nodos', { mac: MAC, fecha_instalacion: '29/11/2026' })).status).toBe(400);
    expect((await post('/api/admin/cajas/L1-C01/tomas', { accion: 'BORRAR' })).status).toBe(400);
    expect((await post('/api/admin/cajas/L1-C01/tomas', { accion: 'QUITAR' })).status).toBe(400);
    expect((await post('/api/admin/cajas/L1-C01/tomas', { accion: 'AGREGAR', numero: 9 })).status).toBe(400);
    expect((await post('/api/admin/cajas/L1-C01/tomas/9/inversor', { serie: 'S1' })).status).toBe(400);
    expect((await post('/api/admin/cajas/L1-C01/nodo', {})).status).toBe(400);
    expect((await post('/api/admin/inversores', { modelo: 'GA500' })).status).toBe(400);
    expect((await request(app).patch('/api/admin/cajas/L1-C01').set(admin).send(m)).status).toBe(400);
    expect(ejecutarSp).not.toHaveBeenCalled();
  });
});

describe('escrituras: llamada al procedimiento y errores', () => {
  it('asignar inversor: motor_codigo opcional, recortado; vacío = null', async () => {
    const llamar = async (extra: object) => {
      ejecutarSp.mockClear();
      const r = await request(app).post('/api/admin/cajas/L1-C01/tomas/1/inversor').set(admin).send({ serie: 's1', motivo: 'm', ...extra });
      return [r.status, Object.fromEntries(ejecutarSp.mock.calls[0]?.[1].map(([n, , v]: [string, unknown, unknown]) => [n, v]) ?? [])] as const;
    };
    const [s1, p1] = await llamar({ motor_codigo: '  M-01 ' });
    expect(s1).toBe(200);
    expect(ejecutarSp.mock.calls[0][0]).toBe('dbo.sp_vx_inversor_asignar_toma_v2');
    expect(p1.motor_codigo).toBe('M-01');
    expect((await llamar({ motor_codigo: '   ' }))[1].motor_codigo).toBeNull();
    expect((await llamar({}))[1].motor_codigo).toBeNull();
    expect((await llamar({ motor_codigo: 'x'.repeat(31) }))[0]).toBe(400);
  });

  it('activa y apaga una caja con actor, motivo e IP', async () => {
    impl = async () => res([{ caja: 'L1-C01', activa: true, cambio: true }]);
    const r = await request(app).post('/api/admin/cajas/l1-c01/activar').set(admin).send({ motivo: 'arranque' });
    expect(r.status).toBe(200);
    expect(ejecutarSp.mock.calls[0][0]).toBe('dbo.sp_vx_caja_activar_v2');
    const p = Object.fromEntries(ejecutarSp.mock.calls[0][1].map(([n, , v]: [string, unknown, unknown]) => [n, v]));
    expect(p).toMatchObject({ actor_id: '1', caja_codigo: 'L1-C01', motivo: 'arranque' });
    expect('ip_origen' in p).toBe(true);
  });

  it('409 CAJA_CON_NODO con su código', async () => {
    impl = async () => {
      throw conflicto('CAJA_CON_NODO', 'la caja L1-C01 tiene el nodo AABBCCDDEEFF. Retírelo primero.');
    };
    const r = await request(app).post('/api/admin/cajas/L1-C01/desactivar').set(admin).send({ motivo: 'm' });
    expect(r.status).toBe(409);
    expect(r.body.codigo).toBe('CAJA_CON_NODO');
    expect(r.body.mensaje).toContain('tiene el nodo');
  });

  it('400 CAJA_APAGADA al asignar un nodo', async () => {
    impl = async () => {
      throw new PlantaError(400, 'la caja L1-C01 está apagada.', 'CAJA_APAGADA');
    };
    const r = await request(app).post('/api/admin/cajas/L1-C01/nodo').set(admin).send({ mac: MAC, motivo: 'm' });
    expect(r.status).toBe(400);
    expect(r.body.codigo).toBe('CAJA_APAGADA');
  });

  it('409 por traslado y por reemplazo de nodo sin confirmar; no pide contraseña', async () => {
    for (const codigo of ['TRASLADO_REQUIERE_CONFIRMACION', 'REEMPLAZO_REQUIERE_CONFIRMACION']) {
      impl = async () => {
        throw conflicto(codigo, 'Confirme.');
      };
      const r = await request(app).post('/api/admin/cajas/L1-C01/nodo').set(admin).send({ mac: MAC, motivo: 'm' });
      expect(r.status).toBe(409);
      expect(r.body).toMatchObject({ codigo, mensaje: 'Confirme.' });
    }
  });

  it('409 TOMA_CON_INVERSOR y CERO_EN_OTRA_TOMA', async () => {
    impl = async () => {
      throw conflicto('TOMA_CON_INVERSOR', 'la toma 1 tiene el inversor S1.');
    };
    const a = await request(app).post('/api/admin/cajas/L1-C01/tomas').set(admin).send({ accion: 'QUITAR', numero: 1, motivo: 'm' });
    expect(a.status).toBe(409);
    expect(a.body.codigo).toBe('TOMA_CON_INVERSOR');
    impl = async () => {
      throw conflicto('CERO_EN_OTRA_TOMA', 'CERO-010 ya lo mueve S2.');
    };
    const b = await request(app).post('/api/admin/cajas/L1-C01/tomas/1/inversor').set(admin).send({ serie: 's1', cero_codigo: 'CERO-010', motivo: 'm' });
    expect(b.status).toBe(409);
    expect(b.body.codigo).toBe('CERO_EN_OTRA_TOMA');
  });

  it('404 de nodo inexistente', async () => {
    impl = async () => {
      throw new PlantaError(404, 'El nodo no está registrado.', null);
    };
    const r = await request(app).post('/api/admin/nodos/AABBCCDDEEFF/retirar').set(admin).send({ motivo: 'm' });
    expect(r.status).toBe(404);
    expect(r.body.codigo).toBeUndefined();
  });

  it('editar nodo (v2): siempre 200; normaliza la MAC y la fecha', async () => {
    impl = async () => res([{ mac: 'AABBCCDDEEFF', creado: false, cambio: true }]);
    const c = await request(app)
      .post('/api/admin/nodos')
      .set(admin)
      .send({ mac: 'aa-bb-cc-dd-ee-ff', fecha_instalacion: '2026-11-29', intervalo_envio_min: '5', motivo: 'ajuste' });
    expect(c.status).toBe(200);
    const p = Object.fromEntries(ejecutarSp.mock.calls[0][1].map(([n, , v]: [string, unknown, unknown]) => [n, v]));
    expect(p).toMatchObject({ mac: 'AABBCCDDEEFF', intervalo_envio_min: 5 });
    expect(ejecutarSp.mock.calls[0][0]).toBe('dbo.sp_vx_nodo_registrar_editar_v2');
    expect((p.fecha_instalacion as Date).toISOString()).toBe(hoy);
    expect((await request(app).post('/api/admin/nodos').set(admin).send({ mac: MAC, motivo: 'm' })).status).toBe(200);
  });

  it('registrar inversor: serie en mayúsculas y 201', async () => {
    impl = async () => res([{ serie: 'S1', creado: true }]);
    const r = await request(app)
      .post('/api/admin/inversores')
      .set(admin)
      .send({ modelo: 'GA500', serie: 's1', motivo: 'alta', caja_codigo: 'l1-c01', posicion_en_caja: 2, direccion_modbus: 3 });
    expect(r.status).toBe(201);
    const p = Object.fromEntries(ejecutarSp.mock.calls[0][1].map(([n, , v]: [string, unknown, unknown]) => [n, v]));
    expect(p).toMatchObject({ serie: 'S1', modelo: 'GA500', perfil_codigo: null, caja_codigo: 'L1-C01', posicion_en_caja: 2, direccion_modbus: 3 });
  });

  it('editar caja envía solo las observaciones (v2: sin ubicación)', async () => {
    impl = async () => res([{ caja: 'L1-C01', cambio: true }]);
    const r = await request(app).patch('/api/admin/cajas/L1-C01').set(admin).send({ observaciones: 'nueva', motivo: 'm' });
    expect(r.status).toBe(200);
    const llamada = ejecutarSp.mock.calls.find((c) => c[0] === 'dbo.sp_vx_caja_editar_v2')!;
    const p = Object.fromEntries(llamada[1].map(([n, , v]: [string, unknown, unknown]) => [n, v]));
    expect(p).toMatchObject({ observaciones: 'nueva' });
    expect('ubicacion' in p).toBe(false);
  });
});

describe('reautenticación al confirmar un traslado', () => {
  const rutas: [string, object][] = [
    ['/api/admin/cajas/L1-C01/nodo', { mac: MAC }],
    ['/api/admin/cajas/L1-C01/tomas/1/inversor', { serie: 'S1' }],
  ];

  it('sin password_actual responde 400 y no llama al procedimiento', async () => {
    for (const [ruta, b] of rutas) {
      const r = await request(app).post(ruta).set(admin).send({ ...b, motivo: 'm', confirmar_traslado: true });
      expect(r.status, ruta).toBe(400);
      expect(r.body.error).toContain('contraseña');
    }
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('con contraseña incorrecta responde 403', async () => {
    for (const [ruta, b] of rutas) {
      const r = await request(app)
        .post(ruta)
        .set(admin)
        .send({ ...b, motivo: 'm', confirmar_traslado: true, password_actual: 'mala' });
      expect(r.status, ruta).toBe(403);
    }
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('con la contraseña correcta ejecuta el traslado con confirmar_traslado = 1', async () => {
    impl = async () => res([{ mac: 'AABBCCDDEEFF', cambio: true, trasladado: true }]);
    const r = await request(app)
      .post('/api/admin/cajas/L1-C01/nodo')
      .set(admin)
      .send({ mac: MAC, motivo: 'm', confirmar_traslado: true, password_actual: 'clave-buena' });
    expect(r.status).toBe(200);
    const p = Object.fromEntries(ejecutarSp.mock.calls[0][1].map(([n, , v]: [string, unknown, unknown]) => [n, v]));
    expect(p.confirmar_traslado).toBe(true);
  });

  it('sin confirmar no pide contraseña', async () => {
    const r = await request(app).post('/api/admin/cajas/L1-C01/nodo').set(admin).send({ mac: MAC, motivo: 'm' });
    expect(r.status).toBe(200);
  });
});

describe('traducir (errores de SQL Server)', () => {
  const error = (numero: number, mensaje: string) => Object.assign(new sql.RequestError(mensaje), { number: numero });

  it('separa el código del mensaje y mapea el estado', () => {
    const e = traducir(error(50409, 'CAJA_CON_NODO: la caja L1-C01 tiene un nodo.')) as PlantaError;
    expect(e).toBeInstanceOf(PlantaError);
    expect([e.status, e.codigo, e.message]).toEqual([409, 'CAJA_CON_NODO', 'la caja L1-C01 tiene un nodo.']);
    const a = traducir(error(50400, 'CAJA_APAGADA: apagada.')) as PlantaError;
    expect([a.status, a.codigo]).toEqual([400, 'CAJA_APAGADA']);
    const v = traducir(error(50400, 'El motivo es obligatorio.')) as PlantaError;
    expect([v.status, v.codigo]).toEqual([400, null]);
    expect((traducir(error(50404, 'La caja no existe.')) as PlantaError).status).toBe(404);
    expect((traducir(error(50403, 'No autorizado.')) as PlantaError).status).toBe(403);
  });

  it('deja pasar los errores desconocidos', () => {
    const otro = new Error('x');
    expect(traducir(otro)).toBe(otro);
  });
});
