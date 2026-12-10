import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import { ReglaError } from '../../identity/identity.repository';

const { leerMatriz, leerPestanas, leerRolesUsuarios, guardarMatriz } = vi.hoisted(() => ({
  leerMatriz: vi.fn(),
  leerPestanas: vi.fn(),
  leerRolesUsuarios: vi.fn(),
  guardarMatriz: vi.fn(),
}));
vi.mock('../admin-roles.repository', () => ({ leerMatriz, leerPestanas, leerRolesUsuarios, guardarMatriz }));

const ADMIN_ID = '11111111-1111-1111-1111-111111111111';
const TEC_ID = '22222222-2222-2222-2222-222222222222';
const app = createApp();
const auth = (rol: string[]) => ({
  Authorization: `Bearer ${jwt.sign({ userId: ADMIN_ID, username: 'adm', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`,
});
const cuerpo = { matriz: [{ pestana: 'MANTENIMIENTO', nivel: 'EDITAR' }], motivo: 'tec.l2: Mantenimiento pasa a «Editar»' };

beforeEach(() => {
  leerPestanas.mockReset().mockResolvedValue([
    { codigo: 'DASHBOARD', nombre: 'Dashboard', orden: 1 },
    { codigo: 'PLANTA', nombre: 'Planta', orden: 2 },
  ]);
  leerMatriz.mockReset().mockResolvedValue([
    { usuario_id: ADMIN_ID, username: 'adm', es_admin: true, pestana: 'DASHBOARD', nivel: null, orden: 1 },
    { usuario_id: ADMIN_ID, username: 'adm', es_admin: true, pestana: 'PLANTA', nivel: null, orden: 2 },
    { usuario_id: TEC_ID, username: 'tec.l2', es_admin: false, pestana: 'DASHBOARD', nivel: 'VER', orden: 1 },
    { usuario_id: TEC_ID, username: 'tec.l2', es_admin: false, pestana: 'PLANTA', nivel: null, orden: 2 },
  ]);
  leerRolesUsuarios.mockReset().mockResolvedValue([
    { usuario_id: ADMIN_ID, rol: 'ADMINISTRADOR', ver_costos: 0 },
    { usuario_id: TEC_ID, rol: 'TECNICO', ver_costos: 0 },
    { usuario_id: TEC_ID, rol: 'AUDITOR', ver_costos: 1 },
  ]);
  guardarMatriz.mockReset().mockResolvedValue(undefined);
});

describe('GET /api/admin/roles', () => {
  it('401 sin sesión y 403 para otros roles', async () => {
    expect((await request(app).get('/api/admin/roles')).status).toBe(401);
    expect((await request(app).get('/api/admin/roles').set(auth(['TECNICO']))).status).toBe(403);
    expect(leerMatriz).not.toHaveBeenCalled();
  });

  it('arma pestañas y filas: NULL→NO, admin todo EDITAR, rol base y verCostos', async () => {
    const r = await request(app).get('/api/admin/roles').set(auth(['ADMINISTRADOR']));
    expect(r.status).toBe(200);
    expect(r.body.pestanas).toEqual([
      { codigo: 'DASHBOARD', nombre: 'Dashboard', orden: 1 },
      { codigo: 'PLANTA', nombre: 'Planta', orden: 2 },
    ]);
    expect(r.body.filas).toEqual([
      { usuarioId: ADMIN_ID, username: 'adm', rolBase: 'ADMINISTRADOR', esAdmin: true, verCostos: true, niveles: { DASHBOARD: 'EDITAR', PLANTA: 'EDITAR' } },
      { usuarioId: TEC_ID, username: 'tec.l2', rolBase: 'AUDITOR', esAdmin: false, verCostos: true, niveles: { DASHBOARD: 'VER', PLANTA: 'NO' } },
    ]);
  });
});

describe('PUT /api/admin/roles/:usuarioId', () => {
  const put = (id: string, body: unknown, rol = ['ADMINISTRADOR']) => request(app).put(`/api/admin/roles/${id}`).set(auth(rol)).send(body as object);

  it('401 sin sesión y 403 para otros roles', async () => {
    expect((await request(app).put(`/api/admin/roles/${TEC_ID}`).send(cuerpo)).status).toBe(401);
    expect((await put(TEC_ID, cuerpo, ['TECNICO'])).status).toBe(403);
    expect(guardarMatriz).not.toHaveBeenCalled();
  });

  it('valida matriz vacía, nivel inválido, motivo corto y usuario mal formado (400, sin llamar al SP)', async () => {
    expect((await put(TEC_ID, { ...cuerpo, matriz: [] })).status).toBe(400);
    expect((await put(TEC_ID, { ...cuerpo, matriz: [{ pestana: 'PLANTA', nivel: 'TODO' }] })).status).toBe(400);
    expect((await put(TEC_ID, { ...cuerpo, motivo: 'corto' })).status).toBe(400);
    expect((await put('no-es-uuid', cuerpo)).status).toBe(400);
    expect(guardarMatriz).not.toHaveBeenCalled();
  });

  it('guarda con el actor de la sesión y responde con el GET completo', async () => {
    const r = await put(TEC_ID, cuerpo);
    expect(r.status).toBe(200);
    expect(guardarMatriz).toHaveBeenCalledWith(ADMIN_ID, TEC_ID, cuerpo.motivo, JSON.stringify(cuerpo.matriz), expect.anything());
    expect(r.body.filas).toHaveLength(2);
  });

  it('mapea los THROW del procedimiento: 50400→400 y 50404→404 con el mensaje', async () => {
    guardarMatriz.mockRejectedValueOnce(new ReglaError(400, 'Hay una pestana que no existe en el catalogo PESTANA.'));
    const a = await put(TEC_ID, cuerpo);
    expect(a.status).toBe(400);
    expect(a.body).toEqual({ error: 'Hay una pestana que no existe en el catalogo PESTANA.' });
    guardarMatriz.mockRejectedValueOnce(new ReglaError(404, 'El usuario no existe.'));
    const b = await put(TEC_ID, cuerpo);
    expect(b.status).toBe(404);
    expect(b.body).toEqual({ error: 'El usuario no existe.' });
  });
});
