import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../app';
import { estado } from './permisosFalso';

/* Con solo una de las áreas LINEAS / MANTENIMIENTO: el árbol y los CEROS de la otra no salen. Sin base. */

vi.mock('../shared/middleware/area', async (orig) => {
  const real = await orig<typeof import('../shared/middleware/area')>();
  const { permisosDe } = await import('../shared/permisos');
  // CERO-001 en una línea, CERO-002 en un banco
  const cerosDeArea = async (a: string) => new Set([a === 'LINEAS' ? 'CERO-001' : 'CERO-002']);
  const ceroDeSuArea = (codigoDe: (req: never) => unknown) => async (req: never, res: never, next: () => void) => {
    const negada = real.areaNegada(await permisosDe((req as { usuario: { userId: string } }).usuario.userId));
    if (negada && (await cerosDeArea(negada)).has(String(codigoDe(req) ?? ''))) {
      (res as unknown as { status: (n: number) => { json: (b: unknown) => void } }).status(403).json({ error: 'No tienes permiso para esta área.' });
      return;
    }
    next();
  };
  return { ...real, cerosDeArea, ceroDeSuArea };
});
vi.mock('../domains/arbol/arbol.service', async (orig) => ({
  ...(await orig<object>()),
  leerArbol: vi.fn(async () => ({ lineas: [{ numero: 1 }], fuera: [{ clave: 'BANCO_1' }] })),
}));
const ok = (_req: unknown, res: { json: (b: unknown) => void }) => res.json({ ok: true });
vi.mock('../domains/series/series.controller', () => ({ getSeries: (q: unknown, r: never) => ok(q, r), getResumen: (q: unknown, r: never) => ok(q, r) }));
vi.mock('../domains/periodo/periodo.controller', () => ({ getMomento: (q: unknown, r: never) => ok(q, r), getCero: (q: unknown, r: never) => ok(q, r) }));

const app = createApp();
const ID = '44444444-4444-4444-4444-444444444444';
const auth = `Bearer ${jwt.sign({ userId: ID, username: 'u', email: null, rol: ['TECNICO'] }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`;
const pedir = (ruta: string) => request(app).get(ruta).set('Authorization', auth);

describe('áreas de planta', () => {
  beforeEach(() => estado.areas.set(ID, { MANTENIMIENTO: 'NO' }));

  it('sin MANTENIMIENTO: árbol sin bancos y 403 en el CERO del banco', async () => {
    expect((await pedir('/api/arbol')).body).toEqual({ lineas: [{ numero: 1 }], fuera: [] });
    expect((await pedir('/api/series?cero=CERO-002')).status).toBe(403);
    expect((await pedir('/api/periodo/cero?cero=CERO-002')).status).toBe(403);
    expect((await pedir('/api/equipos/CERO-002/bloques')).status).toBe(403);
    expect((await pedir('/api/series?cero=CERO-001')).status).toBe(200);
    expect((await pedir('/api/periodo/momento?linea=1')).status).toBe(200);
  });

  it('sin LINEAS: árbol sin líneas y 403 en el CERO de línea', async () => {
    estado.areas.set(ID, { LINEAS: 'NO' });
    expect((await pedir('/api/arbol')).body).toEqual({ lineas: [], fuera: [{ clave: 'BANCO_1' }] });
    expect((await pedir('/api/series?cero=CERO-001')).status).toBe(403);
    expect((await pedir('/api/periodo/momento?linea=1')).status).toBe(403);
    expect((await pedir('/api/series?cero=CERO-002')).status).toBe(200);
  });
});
