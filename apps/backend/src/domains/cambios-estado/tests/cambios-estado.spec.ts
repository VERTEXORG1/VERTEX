import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import { PlantaError } from '../../admin-planta/admin-planta.db';

type Fila = Record<string, unknown>;
const res = (...sets: Fila[][]) => ({ recordset: sets[0] ?? [], recordsets: sets });

const { ejecutarSp } = vi.hoisted(() => ({ ejecutarSp: vi.fn() }));
vi.mock('../../admin-planta/admin-planta.db', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../../admin-planta/admin-planta.db')>()),
  ejecutarSp,
}));

const app = createApp();
const auth = (rol: string[]) => ({
  Authorization: `Bearer ${jwt.sign({ userId: '11111111-1111-1111-1111-111111111111', username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`,
});
const admin = auth(['ADMINISTRADOR']);
const ID = 42;

const aviso = { cambio_num: ID, cero: 'CERO-020', caja: 'L3-C02', inversor_num: 2, tipo: 'SIN_DATOS', prioridad: 'ALTA', estado: 'PENDIENTE' };

beforeEach(() => {
  ejecutarSp.mockReset();
  ejecutarSp.mockImplementation(async (nombre: string) => {
    if (nombre.endsWith('detectar_cambios_estado')) return res([{ nuevos: 0 }]);
    if (nombre.endsWith('listar_consola_bandeja'))
      return res([{ pendientes: 1, referencia: '2026-11-30T15:15:00.000Z', clave_min: 30 }], [aviso], [], [{ corte_id: 'x', inicio: 'a' }]);
    return res([{ cambio_num: ID, estado: 'CLASIFICADO' }]);
  });
});

describe('seguridad (D1)', () => {
  it.each([
    ['get', '/api/admin/cambios-estado'],
    ['post', `/api/admin/cambios-estado/${ID}/clasificar`],
  ] as const)('%s %s: 401 sin sesión y 403 sin ser administrador', async (m, ruta) => {
    expect((await request(app)[m](ruta)).status).toBe(401);
    expect((await request(app)[m](ruta).set(auth(['ING_MANTENIMIENTO']))).status).toBe(403);
    expect(ejecutarSp).not.toHaveBeenCalled();
  });
});

describe('GET /api/admin/cambios-estado', () => {
  it('revisa los puntos y devuelve pendientes, historial y cortes', async () => {
    const r = await request(app).get('/api/admin/cambios-estado').set(admin);
    expect(r.status).toBe(200);
    expect(ejecutarSp.mock.calls.map((c) => c[0])).toEqual(['bandeja.detectar_cambios_estado', 'bandeja.listar_consola_bandeja']);
    expect(r.body).toMatchObject({ pendientes_total: 1, clave_min: 30, pendientes: [aviso], historial: [], cortes: [{ corte_id: 'x' }] });
  });

  it('lista igual si otra revisión está en curso', async () => {
    ejecutarSp.mockImplementationOnce(async () => {
      throw new PlantaError(409, 'otra revisión', 'OCUPADO');
    });
    const r = await request(app).get('/api/admin/cambios-estado').set(admin);
    expect(r.status).toBe(200);
    expect(r.body.pendientes_total).toBe(1);
  });
});

describe('POST /api/admin/cambios-estado/:id/clasificar', () => {
  const ruta = `/api/admin/cambios-estado/${ID}/clasificar`;

  it('pasa motivo en mayúsculas, nota y actor al procedimiento', async () => {
    const r = await request(app).post(ruta).set(admin).send({ motivo: 'sonda_danada', nota: '  cable suelto ' });
    expect(r.status).toBe(200);
    const [nombre, params] = ejecutarSp.mock.calls[0] as [string, [string, unknown, unknown][]];
    expect(nombre).toBe('bandeja.clasificar_cambio_estado');
    const valor = (n: string) => params.find((p) => p[0] === n)?.[2];
    expect(valor('motivo')).toBe('SONDA_DANADA');
    expect(valor('nota')).toBe('cable suelto');
    expect(valor('cambio_num')).toBe(ID);
    expect(valor('actor_id')).toBe('11111111-1111-1111-1111-111111111111');
  });

  it('400 con motivo fuera de la lista o id inválido', async () => {
    expect((await request(app).post(ruta).set(admin).send({ motivo: 'ROBADO' })).status).toBe(400);
    expect((await request(app).post('/api/admin/cambios-estado/abc/clasificar').set(admin).send({ motivo: 'OTRO' })).status).toBe(400);
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('traslada los errores del procedimiento (aviso cerrado → 400)', async () => {
    ejecutarSp.mockRejectedValueOnce(new PlantaError(400, 'El aviso ya esta cerrado.', null));
    const r = await request(app).post(ruta).set(admin).send({ motivo: 'OTRO' });
    expect(r.status).toBe(400);
    expect(r.body.mensaje).toBe('El aviso ya esta cerrado.');
  });
});

describe('revisarTodo (vuelta periódica, F07 · S2)', () => {
  it('llama sesiones, cambios de estado y paros en orden y sigue si uno falla', async () => {
    const { revisarTodo } = await import('../cambios-estado.service');
    ejecutarSp.mockReset();
    ejecutarSp.mockImplementation(async (nombre: string) => {
      if (nombre === 'bandeja.detectar_cambios_estado') throw new Error('sin base');
      return { recordset: [{ nombre }], recordsets: [[{ nombre }]] };
    });
    const r = await revisarTodo();
    expect(ejecutarSp.mock.calls.map((c) => c[0])).toEqual(['bandeja.actualizar_sesiones_marcha', 'bandeja.detectar_cambios_estado', 'bandeja.detectar_paros_y_advertencias']);
    expect(r.paros).toEqual({ nombre: 'bandeja.detectar_paros_y_advertencias' });
    expect(r.fallos).toEqual(['cambios: sin base']);
  });
});
