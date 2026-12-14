import jwt from 'jsonwebtoken';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import { ReglaError } from '../../identity/identity.repository';

vi.mock('../admin-sondas.service', async (importOriginal) => {
  const real = await importOriginal<typeof import('../admin-sondas.service')>();
  return {
    ...real,
    leerOpcion: vi.fn(async () => ({ opcion: 'A', desde: '2026-11-29T00:00:00.000Z' })),
    listarSondas: vi.fn(async () => [{ sonda_id: 1, funcion: null, rom: '28FF000000000001', alias: null, estado: 'ACTIVA', cero: null, desde: null }]),
    cambiarOpcion: vi.fn(async () => ({ opcion: 'B', desde: '2026-11-29T00:00:00.000Z' })),
    asignarSonda: vi.fn(async (_a: string, _r: string, cero: string, _m: string, confirmar: boolean) => {
      if (cero === 'NO-EXISTE') throw new ReglaError(404, 'No se encontró la sonda o el CERO indicado.');
      if (!confirmar) {
        throw new real.TrasladoSinConfirmarError('La sonda ya está asignada a otro CERO. Confirma el traslado.', 'CERO-010');
      }
      return { rom: '28FF000000000001', cero, cambio: true };
    }),
  };
});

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
const ROM = '28FF000000000001';

describe('/api/admin', () => {
  it('sin token responde 401', async () => {
    expect((await request(app).get('/api/admin/sondas')).status).toBe(401);
  });

  it('ING_MANTENIMIENTO no puede escribir (403)', async () => {
    const res = await request(app).put('/api/admin/opcion').set(auth(['ING_MANTENIMIENTO'])).send({ opcion: 'B', motivo: 'x' });
    expect(res.status).toBe(403);
  });

  it('un rol ajeno no puede leer (403)', async () => {
    expect((await request(app).get('/api/admin/opcion').set(auth(['CONSULTA']))).status).toBe(403);
  });

  it('ING_MANTENIMIENTO no puede leer (403)', async () => {
    expect((await request(app).get('/api/admin/sondas').set(auth(['ING_MANTENIMIENTO']))).status).toBe(403);
    expect((await request(app).get('/api/admin/opcion').set(auth(['ING_MANTENIMIENTO']))).status).toBe(403);
  });

  it('ADMINISTRADOR puede leer (200)', async () => {
    const res = await request(app).get('/api/admin/sondas').set(auth(['ADMINISTRADOR']));
    expect(res.status).toBe(200);
    expect(res.body.sondas).toHaveLength(1);
    const op = await request(app).get('/api/admin/opcion').set(auth(['ADMINISTRADOR']));
    expect(op.body).toMatchObject({ opcion: 'A' });
  });

  it('ADMINISTRADOR cambia la opción (200)', async () => {
    const res = await request(app).put('/api/admin/opcion').set(auth(['ADMINISTRADOR'])).send({ opcion: 'B', motivo: 'prueba' });
    expect(res.status).toBe(200);
    expect(res.body.opcion).toBe('B');
  });

  it('400 sin motivo, con opción inválida o ROM vacío', async () => {
    const a = auth(['ADMINISTRADOR']);
    expect((await request(app).put('/api/admin/opcion').set(a).send({ opcion: 'B' })).status).toBe(400);
    expect((await request(app).put('/api/admin/opcion').set(a).send({ opcion: 'C', motivo: 'x' })).status).toBe(400);
    expect((await request(app).post('/api/admin/sondas').set(a).send({ rom: '' })).status).toBe(400);
    expect((await request(app).post('/api/admin/ceros/CERO-011/sonda').set(a).send({ rom: ROM })).status).toBe(400);
    expect((await request(app).post(`/api/admin/sondas/${ROM}/baja`).set(a).send({})).status).toBe(400);
  });

  it('409 por traslado sin confirmar, y 200 al confirmar', async () => {
    const a = auth(['ADMINISTRADOR']);
    const res = await request(app).post('/api/admin/ceros/CERO-011/sonda').set(a).send({ rom: ROM, motivo: 'm' });
    expect(res.status).toBe(409);
    expect(res.body).toMatchObject({ requiereConfirmacion: true, ceroActual: 'CERO-010' });
    const url = '/api/admin/ceros/CERO-011/sonda';
    const base = { rom: ROM, motivo: 'm', confirmarTraslado: true };
    // Confirmar el traslado exige la contraseña propia
    expect((await request(app).post(url).set(a).send(base)).status).toBe(400);
    expect((await request(app).post(url).set(a).send({ ...base, password_actual: 'mala' })).status).toBe(403);
    const ok = await request(app).post(url).set(a).send({ ...base, password_actual: 'clave-buena' });
    expect(ok.status).toBe(200);
  });

  it('mapea 404 del procedimiento', async () => {
    const res = await request(app).post('/api/admin/ceros/NO-EXISTE/sonda').set(auth(['ADMINISTRADOR'])).send({ rom: ROM, motivo: 'm' });
    expect(res.status).toBe(404);
    expect(res.body.error).toContain('No se encontró');
  });
});
