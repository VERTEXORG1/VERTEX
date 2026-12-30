import jwt from 'jsonwebtoken';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';

// No database: the equipment lookup is faked
vi.mock('../equipos.service', async (importOriginal) => {
  const real = await importOriginal<typeof import('../equipos.service')>();
  return {
    ...real,
    findEquipo: vi.fn(async (codigo: string) =>
      codigo === 'CERO-010' ? { codigo, nombre: 'Equipo de prueba', area: 'Area de prueba' } : null,
    ),
    findEquipos: vi.fn(async () => [
      { codigo: 'CERO-010', nombre: 'Equipo 10', sistema: 'L1', caja: 'L1-C01', punto: 1, equipo_num: 10, perfil: 'CERO_SIMPLE', rol: null, lugar: null, tiene_postdata: true, inversor_num: 1, sistema_id: 1 },
      { codigo: 'CERO-030', nombre: 'Equipo 30', sistema: null, caja: null, punto: null, disponible: true, equipo_num: 30, perfil: 'CERO_SIMPLE', rol: null, lugar: null, tiene_postdata: true, inversor_num: null, sistema_id: null },
    ]),
  };
});

const app = createApp();
const token = (extra: object = {}) =>
  jwt.sign({ userId: '1', username: 'operador', email: null, rol: ['CONSULTA'], ...extra }, process.env.JWT_SECRET as string, {
    expiresIn: '1h',
  });

const RUTAS = ['', '/bateria', '/bloques?dias=30', '/resumen?dias=30', '/mediciones?variable=CORRIENTE_MOTOR&dias=30'];

describe('/api/equipos exige sesión', () => {
  it.each(RUTAS)('sin token responde 401 en %s', async (ruta) => {
    const res = await request(app).get(`/api/equipos/CERO-010${ruta}`);
    expect(res.status).toBe(401);
    expect(res.body).toEqual({ error: 'Inicia sesión para continuar.' });
  });

  it('con token inválido responde 401', async () => {
    const res = await request(app).get('/api/equipos/CERO-010').set('Authorization', 'Bearer basura');
    expect(res.status).toBe(401);
    expect(res.body).toEqual({ error: 'Tu sesión terminó; vuelve a iniciar sesión.' });
  });

  it('con token de contraseña temporal responde 403', async () => {
    const res = await request(app)
      .get('/api/equipos/CERO-010')
      .set('Authorization', `Bearer ${token({ debe_cambiar: true })}`);
    expect(res.status).toBe(403);
  });

  it('con token válido responde 200', async () => {
    const res = await request(app).get('/api/equipos/CERO-010').set('Authorization', `Bearer ${token()}`);
    expect(res.status).toBe(200);
    expect(res.body).toMatchObject({ encontrado: true, codigo: 'CERO-010' });
  });

  it('con token válido y equipo inexistente responde 404', async () => {
    const res = await request(app).get('/api/equipos/NO-EXISTE').set('Authorization', `Bearer ${token()}`);
    expect(res.status).toBe(404);
  });
});

describe('GET /api/equipos (lista para el árbol)', () => {
  it('sin token responde 401', async () => {
    const res = await request(app).get('/api/equipos');
    expect(res.status).toBe(401);
  });

  it('con token de cualquier rol devuelve los CEROS con su sistema, caja y punto', async () => {
    const res = await request(app).get('/api/equipos').set('Authorization', `Bearer ${token()}`);
    expect(res.status).toBe(200);
    expect(res.body.equipos).toEqual([
      { codigo: 'CERO-010', nombre: 'Equipo 10', sistema: 'L1', caja: 'L1-C01', punto: 1, equipo_num: 10, perfil: 'CERO_SIMPLE', rol: null, lugar: null, tiene_postdata: true, inversor_num: 1, sistema_id: 1 },
      { codigo: 'CERO-030', nombre: 'Equipo 30', sistema: null, caja: null, punto: null, disponible: true, equipo_num: 30, perfil: 'CERO_SIMPLE', rol: null, lugar: null, tiene_postdata: true, inversor_num: null, sistema_id: null },
    ]);
  });

  it('sin base responde 503', async () => {
    const servicio = await import('../equipos.service');
    vi.mocked(servicio.findEquipos).mockRejectedValueOnce(new servicio.DbUnavailableError(null));
    const res = await request(app).get('/api/equipos').set('Authorization', `Bearer ${token()}`);
    expect(res.status).toBe(503);
    expect(res.body).toEqual({ mensaje: 'Sin conexión a la base de datos' });
  });
});
