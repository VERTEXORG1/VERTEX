import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';

const { ejecutarSp, listarCierres, purgarMes } = vi.hoisted(() => ({ ejecutarSp: vi.fn(), listarCierres: vi.fn(), purgarMes: vi.fn() }));
vi.mock('../../admin-planta/admin-planta.db', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../../admin-planta/admin-planta.db')>()),
  ejecutarSp,
}));
vi.mock('../../admin-espacio/admin-espacio.service', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../../admin-espacio/admin-espacio.service')>()),
  listarCierres,
}));
vi.mock('../retencion.db', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../retencion.db')>()),
  consultar: vi.fn(async () => ({ recordset: [], columnas: [] })),
}));
vi.mock('../retencion.service', async (importOriginal) => ({ ...(await importOriginal<typeof import('../retencion.service')>()), purgarMes }));

const app = createApp();
const ACTOR = '11111111-1111-1111-1111-111111111111';
const token = (rol: string[]) => ({ Authorization: `Bearer ${jwt.sign({ userId: ACTOR, username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}` });
const admin = token(['ADMINISTRADOR']);
const cierre = (estado: string) => ({ mes: '2026-11', estado, archivadoEn: null, restauracionOk: false, filasDetalle: 10, archivos: [] });

beforeEach(() => {
  ejecutarSp.mockReset();
  purgarMes.mockReset().mockResolvedValue({ resultado: 'OK' });
  listarCierres.mockReset().mockResolvedValue([cierre('COMPILADO')]);
});

describe('cierre de mes desde la consola', () => {
  it('exige el rol ADMINISTRADOR', async () => {
    expect((await request(app).get('/api/admin/cierres/2026-11/estado')).status).toBe(401);
    expect((await request(app).get('/api/admin/cierres/2026-11/estado').set(token(['OPERADOR']))).status).toBe(403);
  });

  it('rechaza un mes mal formado', async () => {
    for (const ruta of ['cerrar', 'copias', 'copias/drive', 'purgar']) {
      const r = await request(app).post(`/api/admin/cierres/2026-13/${ruta}`).set(admin).send({ destino: 'USB', huellaConfirmada: true, confirmar: 'PURGAR' });
      expect(r.status, ruta).toBe(400);
    }
    expect((await request(app).get('/api/admin/cierres/noviembre/estado').set(admin)).status).toBe(400);
  });

  it('estado sin tarea', async () => {
    const r = await request(app).get('/api/admin/cierres/2026-10/estado').set(admin);
    expect(r.body).toMatchObject({ mes: '2026-10', estado: 'SIN_TAREA', paso: null, mensaje: null });
  });

  it('copia manual sin huellaConfirmada en true → 400 y no toca la base', async () => {
    for (const body of [{ destino: 'USB' }, { destino: 'USB', huellaConfirmada: false }, { destino: 'USB', huellaConfirmada: 'true' }]) {
      expect((await request(app).post('/api/admin/cierres/2026-11/copias').set(admin).send(body)).status).toBe(400);
    }
    expect((await request(app).post('/api/admin/cierres/2026-11/copias').set(admin).send({ destino: 'DRIVE', huellaConfirmada: true })).status).toBe(400);
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('purgar sin confirmar PURGAR → 400; mes no archivado → 409; archivado → purga', async () => {
    const url = '/api/admin/cierres/2026-11/purgar';
    expect((await request(app).post(url).set(admin).send({})).status).toBe(400);
    expect((await request(app).post(url).set(admin).send({ confirmar: 'purgar' })).status).toBe(400);
    expect((await request(app).post(url).set(admin).send({ confirmar: 'PURGAR' })).status).toBe(409);
    expect(purgarMes).not.toHaveBeenCalled();
    listarCierres.mockResolvedValue([cierre('ARCHIVADO')]);
    const r = await request(app).post(url).set(admin).send({ confirmar: 'PURGAR' });
    expect(r.status).toBe(200);
    expect(purgarMes).toHaveBeenCalledWith('2026-11');
  });

  it('cerrar un mes sin datos → 404', async () => {
    listarCierres.mockResolvedValue([]);
    expect((await request(app).post('/api/admin/cierres/2026-11/cerrar').set(admin)).status).toBe(404);
  });
});
