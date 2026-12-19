import jwt from 'jsonwebtoken';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';
import { createApp } from '../app';

/* Carga de la hoja de repuestos: roles permitidos y límite de 5 MB solo en esa ruta. Controlador y reautenticación simulados. */

vi.mock('../shared/middleware/reauthenticate', async (orig) => ({ ...(await orig<object>()), reauthenticate: (_q: unknown, _r: unknown, next: () => void) => next() }));
vi.mock('../domains/mantenimiento/mantenimiento.controller', () => {
  const ok = (req: { body?: unknown }, res: { json: (b: unknown) => void }) => res.json({ ok: true, n: JSON.stringify(req.body ?? '').length });
  return Object.fromEntries(['getMantenimiento', 'getKpi', 'getKpiTendencia', 'getPlantillaSap', 'postOrdenesSap', 'postValidarHojaRepuestos', 'postHojaRepuestos'].map((n) => [n, ok]));
});

const app = createApp();
const ID = '44444444-4444-4444-4444-444444444444';
const token = (rol: string[]) => `Bearer ${jwt.sign({ userId: ID, username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`;
const MSG = { error: 'No tienes permiso para cargar repuestos.' };

describe('hoja de repuestos: roles', () => {
  for (const [rol, esperado] of [['ADMINISTRADOR', 200], ['ING_MANT_MECANICO', 200], ['ING_MANT_ELECTRICO', 200], ['ING_MANTENIMIENTO', 403], ['TECNICO', 403], ['CONSULTA', 403]] as const) {
    it(`${rol} → ${esperado}`, async () => {
      const r = await request(app).post('/api/mantenimiento/repuestos/hoja').set('Authorization', token([rol])).send({ password_actual: 'x', filas: [] });
      expect(r.status).toBe(esperado);
      if (esperado === 403) expect(r.body).toEqual(MSG);
      const v = await request(app).post('/api/mantenimiento/repuestos/hoja/validar').set('Authorization', token([rol])).set('Content-Type', 'application/octet-stream').send(Buffer.from('x'));
      expect(v.status).toBe(esperado);
    });
  }
  it('sin token → 401', async () => {
    expect((await request(app).post('/api/mantenimiento/repuestos/hoja').send({})).status).toBe(401);
  });
});

describe('hoja de repuestos: límite de JSON', () => {
  const grande = (bytes: number) => ({ password_actual: 'x', filas: 'a'.repeat(bytes) });
  it('acepta ~1 MB en la ruta de la hoja y rechaza más de 5 MB', async () => {
    const t = token(['ADMINISTRADOR']);
    expect((await request(app).post('/api/mantenimiento/repuestos/hoja').set('Authorization', t).send(grande(1_000_000))).status).toBe(200);
    expect((await request(app).post('/api/mantenimiento/repuestos/hoja').set('Authorization', t).send(grande(5_500_000))).status).toBe(413);
  });
  it('las demás rutas siguen con 100 kb', async () => {
    const r = await request(app).post('/api/identity/login').send({ username: 'a'.repeat(200_000), password: 'x' });
    expect(r.status).toBe(413);
  });
});
