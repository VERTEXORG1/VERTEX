import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import { ReglaError } from '../../identity/identity.repository';

const { leerMatriz, leerPestanas, leerRolesUsuarios, guardarMatriz, leerCargaOrdenes, leerAreas, leerRoles, guardarMatrizRol, guardarPermisoAccion, leerNivelesGas, guardarPermisoAreaUsuario } = vi.hoisted(() => ({
  leerNivelesGas: vi.fn(),
  guardarPermisoAreaUsuario: vi.fn(),
  guardarPermisoAccion: vi.fn(),
  leerCargaOrdenes: vi.fn(),
  leerAreas: vi.fn(),
  leerRoles: vi.fn(),
  guardarMatrizRol: vi.fn(),
  leerMatriz: vi.fn(),
  leerPestanas: vi.fn(),
  leerRolesUsuarios: vi.fn(),
  guardarMatriz: vi.fn(),
}));
vi.mock('../admin-roles.repository', () => ({ leerMatriz, leerPestanas, leerRolesUsuarios, guardarMatriz, leerCargaOrdenes, leerAreas, leerRoles, guardarMatrizRol, guardarPermisoAccion, leerNivelesGas, guardarPermisoAreaUsuario }));
vi.mock('../../identity/identity.service', async (orig) => ({
  ...(await orig<object>()),
  verificarPasswordPropia: vi.fn(async (_id: string, password: string) => {
    if (password !== 'clave-ok') throw new ReglaError(403, 'La contraseña no es correcta.');
  }),
}));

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
  guardarMatrizRol.mockReset().mockResolvedValue(undefined);
  guardarPermisoAccion.mockReset().mockResolvedValue(undefined);
  guardarPermisoAreaUsuario.mockReset().mockResolvedValue(undefined);
  leerNivelesGas.mockReset().mockResolvedValue([
    { usuario_id: TEC_ID, propio: false, nivel: 'VER' },
    { usuario_id: TEC_ID, propio: false, nivel: 'EDITAR' },
    { usuario_id: TEC_ID, propio: true, nivel: 'VER' },
  ]);
  leerCargaOrdenes.mockReset().mockResolvedValue([{ usuario_id: TEC_ID }]);
  leerAreas.mockReset().mockResolvedValue([
    { codigo: 'LINEAS', nombre: 'Líneas', orden: 1 },
    { codigo: 'MANTENIMIENTO', nombre: 'Mantenimiento', orden: 2 },
  ]);
  leerRoles.mockReset().mockResolvedValue([
    { codigo: 'ADMINISTRADOR', nombre: 'Administrador', area: null, nivel: null, ver_costos: 0 },
    { codigo: 'TECNICO', nombre: 'Técnico', area: 'LINEAS', nivel: 'VER', ver_costos: 0 },
    { codigo: 'TECNICO', nombre: 'Técnico', area: 'MANTENIMIENTO', nivel: 'EDITAR', ver_costos: 0 },
    { codigo: 'GERENTE', nombre: 'Gerente', area: null, nivel: null, ver_costos: 1 },
    { codigo: 'ING_MANT_MECANICO', nombre: 'Ing. mecánico', area: null, nivel: null, ver_costos: 0, cargar_ordenes: 1 },
  ]);
});

describe('GET /api/admin/roles', () => {
  it('401 sin sesión y 403 para otros roles', async () => {
    expect((await request(app).get('/api/admin/roles')).status).toBe(401);
    expect((await request(app).get('/api/admin/roles').set(auth(['TECNICO']))).status).toBe(403);
    expect(leerMatriz).not.toHaveBeenCalled();
  });

  it('arma pestañas y filas: áreas por rol, niveles guardados (NULL→NO), admin todo EDITAR', async () => {
    const r = await request(app).get('/api/admin/roles').set(auth(['ADMINISTRADOR']));
    expect(r.status).toBe(200);
    expect(r.body.areas.map((a: { codigo: string }) => a.codigo)).toEqual(['LINEAS', 'MANTENIMIENTO']);
    expect(r.body.pestanas).toEqual([
      { codigo: 'DASHBOARD', nombre: 'Dashboard', orden: 1 },
      { codigo: 'PLANTA', nombre: 'Planta', orden: 2 },
    ]);
    expect(r.body.filas).toEqual([
      { usuarioId: ADMIN_ID, username: 'adm', rolBase: 'ADMINISTRADOR', esAdmin: true, verCostos: true, cargarOrdenes: true, niveles: { DASHBOARD: 'EDITAR', PLANTA: 'EDITAR' }, gas: { propio: null, rol: 'EDITAR' } },
      { usuarioId: TEC_ID, username: 'tec.l2', rolBase: 'AUDITOR', esAdmin: false, verCostos: true, cargarOrdenes: true, niveles: { DASHBOARD: 'VER', PLANTA: 'NO' }, gas: { propio: 'VER', rol: 'EDITAR' } },
    ]);
    expect(r.body.roles).toEqual([
      { codigo: 'ADMINISTRADOR', nombre: 'Administrador', esAdmin: true, verCostos: true, cargarOrdenes: true, areas: { LINEAS: 'EDITAR', MANTENIMIENTO: 'EDITAR' } },
      { codigo: 'TECNICO', nombre: 'Técnico', esAdmin: false, verCostos: false, cargarOrdenes: false, areas: { LINEAS: 'VER', MANTENIMIENTO: 'EDITAR' } },
      { codigo: 'GERENTE', nombre: 'Gerente', esAdmin: false, verCostos: true, cargarOrdenes: false, areas: { LINEAS: 'NO', MANTENIMIENTO: 'NO' } },
      { codigo: 'ING_MANT_MECANICO', nombre: 'Ing. mecánico', esAdmin: false, verCostos: false, cargarOrdenes: true, areas: { LINEAS: 'NO', MANTENIMIENTO: 'NO' } },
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

describe('PUT /api/admin/roles/rol/:codigo', () => {
  const putUsuario = (body: unknown) => request(app).put(`/api/admin/roles/${TEC_ID}`).set(auth(['ADMINISTRADOR'])).send(body as object);
  const putRol = (codigo: string, body: unknown, rol = ['ADMINISTRADOR']) => request(app).put(`/api/admin/roles/rol/${codigo}`).set(auth(rol)).send(body as object);
  const delRol = { matriz: [{ area: 'MANTENIMIENTO', nivel: 'VER' }], motivo: 'Rol TECNICO: Mantenimiento pasa a «Ver»' };

  it('HEREDA → 400 (usuario y rol); el rol pide áreas y exige ADMINISTRADOR (401/403)', async () => {
    expect((await putUsuario({ ...cuerpo, matriz: [{ pestana: 'PLANTA', nivel: 'HEREDA' }] })).status).toBe(400);
    expect(guardarMatriz).not.toHaveBeenCalled();
    expect((await putRol('TECNICO', { ...delRol, matriz: [{ area: 'LINEAS', nivel: 'HEREDA' }] })).status).toBe(400);
    expect((await putRol('TECNICO', { ...delRol, matriz: [{ pestana: 'PLANTA', nivel: 'VER' }] })).status).toBe(400);
    expect((await putRol('TECNICO', { ...delRol, motivo: 'corto' })).status).toBe(400);
    expect((await putRol('mal codigo!', delRol)).status).toBe(400);
    expect((await request(app).put('/api/admin/roles/rol/TECNICO').send(delRol)).status).toBe(401);
    expect((await putRol('TECNICO', delRol, ['GERENTE'])).status).toBe(403);
    expect(guardarMatrizRol).not.toHaveBeenCalled();
  });

  it('guarda el rol con el actor de la sesión (sin chocar con /roles/:usuarioId) y devuelve el GET completo', async () => {
    const r = await putRol('TECNICO', delRol);
    expect(r.status).toBe(200);
    expect(guardarMatrizRol).toHaveBeenCalledWith(ADMIN_ID, 'TECNICO', delRol.motivo, JSON.stringify(delRol.matriz), expect.anything());
    expect(guardarMatriz).not.toHaveBeenCalled();
    expect(r.body.roles).toHaveLength(4);
  });

  it('los THROW del procedimiento del rol: 50404 → 404, 50400 → 400', async () => {
    guardarMatrizRol.mockRejectedValueOnce(new ReglaError(404, 'El rol no existe.'));
    expect((await putRol('NADA', delRol)).status).toBe(404);
    guardarMatrizRol.mockRejectedValueOnce(new ReglaError(400, 'El rol ADMINISTRADOR no se edita.'));
    expect((await putRol('ADMINISTRADOR', delRol)).status).toBe(400);
  });
});

describe('PUT /api/admin/roles/accion', () => {
  const put = (body: unknown, rol = ['ADMINISTRADOR']) => request(app).put('/api/admin/roles/accion').set(auth(rol)).send(body as object);
  const porRol = { rolCodigo: 'ING_MANT_MECANICO', accion: 'CARGAR_ORDENES_MANT', permitido: true, password_actual: 'clave-ok' };

  it('401 sin sesión, 403 para otros roles, 400 sin clave y 403 con clave mala (sin llamar al SP)', async () => {
    expect((await request(app).put('/api/admin/roles/accion').send(porRol)).status).toBe(401);
    expect((await put(porRol, ['TECNICO'])).status).toBe(403);
    expect((await put({ ...porRol, password_actual: undefined })).status).toBe(400);
    expect((await put({ ...porRol, password_actual: 'mala' })).status).toBe(403);
    expect(guardarPermisoAccion).not.toHaveBeenCalled();
  });

  it('valida lista blanca, rol XOR usuario, uuid y booleano (400)', async () => {
    expect((await put({ ...porRol, accion: 'BORRAR_TODO' })).status).toBe(400);
    expect((await put({ ...porRol, usuarioId: TEC_ID })).status).toBe(400);
    expect((await put({ ...porRol, rolCodigo: undefined })).status).toBe(400);
    expect((await put({ ...porRol, rolCodigo: undefined, usuarioId: 'no-uuid' })).status).toBe(400);
    expect((await put({ ...porRol, permitido: 'si' })).status).toBe(400);
    expect(guardarPermisoAccion).not.toHaveBeenCalled();
  });

  it('guarda por rol y por usuario con el actor de la sesión y devuelve el GET completo', async () => {
    const a = await put(porRol);
    expect(a.status).toBe(200);
    expect(guardarPermisoAccion).toHaveBeenCalledWith(ADMIN_ID, 'ING_MANT_MECANICO', null, 'CARGAR_ORDENES_MANT', true, expect.anything());
    expect(a.body.roles).toHaveLength(4);
    const b = await put({ usuarioId: TEC_ID, accion: 'CARGAR_ORDENES_MANT', permitido: false, password_actual: 'clave-ok' });
    expect(b.status).toBe(200);
    expect(guardarPermisoAccion).toHaveBeenLastCalledWith(ADMIN_ID, null, TEC_ID, 'CARGAR_ORDENES_MANT', false, expect.anything());
  });
});

describe('PUT /api/admin/roles/area-usuario', () => {
  const put = (body: unknown, rol = ['ADMINISTRADOR']) => request(app).put('/api/admin/roles/area-usuario').set(auth(rol)).send(body as object);
  const gas = { usuarioId: TEC_ID, area: 'INSUMOS_GAS', nivel: 'VER' };

  it('401, 403 y 400 con usuario, área o nivel malos o ausentes (sin llamar al SP)', async () => {
    expect((await request(app).put('/api/admin/roles/area-usuario').send(gas)).status).toBe(401);
    expect((await put(gas, ['TECNICO'])).status).toBe(403);
    expect((await put({ ...gas, usuarioId: 'no-uuid' })).status).toBe(400);
    expect((await put({ ...gas, area: 'LINEAS' })).status).toBe(400);
    expect((await put({ ...gas, nivel: 'TODO' })).status).toBe(400);
    expect((await put({ ...gas, nivel: undefined })).status).toBe(400);
    expect(guardarPermisoAreaUsuario).not.toHaveBeenCalled();
  });

  it('guarda sin pedir clave, admite null (seguir al rol) y devuelve el GET completo con gas', async () => {
    const a = await put(gas);
    expect(a.status).toBe(200);
    expect(guardarPermisoAreaUsuario).toHaveBeenCalledWith(ADMIN_ID, TEC_ID, 'INSUMOS_GAS', 'VER', expect.anything());
    expect(a.body.filas[1].gas).toEqual({ propio: 'VER', rol: 'EDITAR' });
    expect((await put({ ...gas, nivel: null })).status).toBe(200);
    expect(guardarPermisoAreaUsuario).toHaveBeenLastCalledWith(ADMIN_ID, TEC_ID, 'INSUMOS_GAS', null, expect.anything());
    expect(guardarMatriz).not.toHaveBeenCalled();
  });
});
