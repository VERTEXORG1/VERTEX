import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import { ReglaError } from '../../identity/identity.repository';

const repo = vi.hoisted(() => ({
  leerObjetos: vi.fn(), leerSeries: vi.fn(), leerBandas: vi.fn(), listarVistas: vi.fn(), guardarVista: vi.fn(), borrarVista: vi.fn(),
}));
vi.mock('../graficas.repository', () => repo);

const ADMIN_ID = '11111111-1111-1111-1111-111111111111';
const app = createApp();
const auth = (rol: string[]) => ({
  Authorization: `Bearer ${jwt.sign({ userId: rol.includes('ADMINISTRADOR') ? ADMIN_ID : `22222222-2222-2222-2222-${String(rol.join('').length).padStart(12, '0')}`, username: 'adm', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`,
});
const ADM = auth(['ADMINISTRADOR']);
const D = (s: string) => new Date(s);
const SERIES = '/api/graficas/series?amb=C&obj=CERO-011&vars=corr,temp&desde=2026-07-01&hasta=2026-07-01&agr=h';
const J = { v: ['corr', 'temp'], amb: 'C', obj: 'CERO-011', agr: 'h', doble: false, eje: { temp: 'D' } };
const fila = { grafica_id: 7, nombre: 'Mi vista', variables_json: JSON.stringify(J), rango_desde: D('2026-07-01T00:00:00Z'), rango_hasta: D('2026-07-02T00:00:00Z'), creada_en: D('2026-07-10T12:00:00Z') };

beforeEach(() => {
  Object.values(repo).forEach((m) => m.mockReset());
  repo.leerObjetos.mockResolvedValue({
    mes: [{ desde: '2026-07-01', hasta: '2026-07-31' }],
    objetos: [
      { ambito: 'C', codigo: 'CERO-011', linea: 2 }, { ambito: 'C', codigo: 'CERO-001', linea: null },
      { ambito: 'K', codigo: 'L1-C01', linea: 1 }, { ambito: 'L', codigo: 'Línea 1', linea: 1 },
      { ambito: 'T', codigo: 'L1-T01', linea: 1 }, { ambito: 'P', codigo: 'Planta Cúcuta', linea: null },
    ],
  });
  repo.leerSeries.mockResolvedValue([]);
  repo.leerBandas.mockResolvedValue([]);
});

describe('permisos', () => {
  it('401 sin sesión y 403 con otro rol en todas las rutas', async () => {
    const rutas: [string, string][] = [['get', '/api/graficas/objetos'], ['get', SERIES], ['get', '/api/graficas/vistas'], ['post', '/api/graficas/vistas'], ['delete', '/api/graficas/vistas/1']];
    for (const [m, u] of rutas) {
      const r = (request(app) as unknown as Record<string, (u: string) => request.Test>)[m];
      expect((await r(u)).status).toBe(401);
      expect((await r(u).set(auth(['TECNICO']))).status).toBe(403);
    }
    expect(repo.leerObjetos).not.toHaveBeenCalled();
    expect(repo.listarVistas).not.toHaveBeenCalled();
  });
});

describe('GET /objetos', () => {
  it('agrupa por ámbito y devuelve el mes', async () => {
    const r = await request(app).get('/api/graficas/objetos').set(ADM);
    expect(r.status).toBe(200);
    expect(r.body.mes).toEqual({ desde: '2026-07-01', hasta: '2026-07-31' });
    expect(r.body.objetos.C).toEqual([{ codigo: 'CERO-011', linea: 2 }, { codigo: 'CERO-001', linea: null }]);
    expect(r.body.objetos.P).toEqual([{ codigo: 'Planta Cúcuta', linea: null }]);
    expect(r.body.objetos.T[0].codigo).toBe('L1-T01');
  });
});

describe('GET /series validaciones', () => {
  const q = (cambios: Record<string, string>) => {
    const p = new URLSearchParams({ amb: 'C', obj: 'CERO-011', vars: 'corr,temp', desde: '2026-07-01', hasta: '2026-07-02', agr: 'h', ...cambios });
    return `/api/graficas/series?${p}`;
  };
  it.each([
    ['ámbito inválido', { amb: 'X' }], ['agr inválida', { agr: 'x' }], ['sin obj', { obj: '' }], ['variable desconocida', { vars: 'corr,zzz' }],
    ['5 variables', { vars: 'corr,temp,frec,pot,volt' }], ['sin variables', { vars: '' }], ['fecha mala', { desde: '2026-07-32' }],
    ['hasta < desde', { desde: '2026-07-05', hasta: '2026-07-04' }], ['fuera del mes (antes)', { desde: '2026-06-30' }],
    ['fuera del mes (después)', { hasta: '2026-08-01' }],
  ])('400: %s', async (_n, cambios) => {
    const r = await request(app).get(q(cambios)).set(ADM);
    expect(r.status).toBe(400);
    expect(repo.leerSeries).not.toHaveBeenCalled();
  });
  it('acepta 1 variable', async () => {
    expect((await request(app).get(q({ vars: 'corr' })).set(ADM)).status).toBe(200);
  });
  it('50400 de la base → 400 y 50404 → 404', async () => {
    repo.leerSeries.mockRejectedValueOnce(new ReglaError(400, 'Rango invalido.'));
    expect((await request(app).get(SERIES).set(ADM)).status).toBe(400);
    repo.leerSeries.mockRejectedValueOnce(new ReglaError(404, 'El objeto no existe.'));
    const r = await request(app).get(SERIES).set(ADM);
    expect(r.status).toBe(404);
    expect(r.body.error).toBe('El objeto no existe.');
  });
});

describe('GET /series datos', () => {
  it('convierte días de Colombia a UTC, hasta +1 día exclusivo, pivota con todos los intervalos', async () => {
    repo.leerSeries.mockResolvedValue([
      { t: D('2026-07-01T05:00:00Z'), var_id: 'corr', valor: 5.5 }, { t: D('2026-07-01T05:00:00Z'), var_id: 'temp', valor: 61 },
      { t: D('2026-07-01T07:00:00Z'), var_id: 'corr', valor: 0 }, { t: D('2026-07-01T07:00:00Z'), var_id: 'temp', valor: null },
    ]);
    const r = await request(app).get(SERIES).set(ADM);
    expect(r.status).toBe(200);
    const [amb, obj, vars, desde, hasta, agr] = repo.leerSeries.mock.calls[0];
    expect([amb, obj, vars, agr]).toEqual(['C', 'CERO-011', 'corr,temp', 'h']);
    expect(desde.toISOString()).toBe('2026-07-01T05:00:00.000Z');
    expect(hasta.toISOString()).toBe('2026-07-02T05:00:00.000Z');
    expect(r.body).toMatchObject({ amb: 'C', obj: 'CERO-011', agr: 'h', desde: '2026-07-01T05:00:00.000Z', hasta: '2026-07-02T05:00:00.000Z', nota: null, noAplican: [] });
    expect(r.body.puntos).toHaveLength(24);
    expect(r.body.puntos[0]).toEqual({ t: '2026-07-01T05:00:00.000Z', v: { corr: 5.5, temp: 61 } });
    expect(r.body.puntos[1].v).toEqual({ corr: null, temp: null }); // intervalo vacío
    expect(r.body.puntos[2].v).toEqual({ corr: 0, temp: null });
  });

  it('día: un punto por día de Colombia', async () => {
    const r = await request(app).get(SERIES.replace('hasta=2026-07-01', 'hasta=2026-07-03').replace('agr=h', 'agr=d')).set(ADM);
    expect(r.body.puntos.map((p: { t: string }) => p.t)).toEqual(['2026-07-01T05:00:00.000Z', '2026-07-02T05:00:00.000Z', '2026-07-03T05:00:00.000Z']);
  });

  it('5 min recorta a las últimas 48 h y pone la nota', async () => {
    const r = await request(app).get(SERIES.replace('hasta=2026-07-01', 'hasta=2026-07-10').replace('agr=h', 'agr=5')).set(ADM);
    expect(r.status).toBe(200);
    expect(r.body.nota).toBe('Con 5 min se muestran las últimas 48 h del rango (576 puntos por variable).');
    expect(r.body.hasta).toBe('2026-07-11T05:00:00.000Z');
    expect(r.body.desde).toBe('2026-07-09T05:00:00.000Z');
    expect(r.body.puntos).toHaveLength(576);
    expect(repo.leerSeries.mock.calls[0][3].toISOString()).toBe('2026-07-09T05:00:00.000Z');
    expect(repo.leerBandas.mock.calls[0][2].toISOString()).toBe('2026-07-09T05:00:00.000Z');
  });

  it('5 min con rango de hasta 48 h no recorta ni pone nota', async () => {
    const r = await request(app).get(SERIES.replace('hasta=2026-07-01', 'hasta=2026-07-02').replace('agr=h', 'agr=5')).set(ADM);
    expect(r.body.nota).toBeNull();
    expect(r.body.desde).toBe('2026-07-01T05:00:00.000Z');
  });

  it('noAplican: no se piden a la base ni salen en los puntos', async () => {
    const r = await request(app).get(SERIES.replace('vars=corr,temp', 'vars=corr,bat,m2')).set(ADM); // bat solo K, m2 solo L/P
    expect(r.body.noAplican).toEqual(['bat', 'm2']);
    expect(repo.leerSeries.mock.calls[0][2]).toBe('corr');
    expect(r.body.puntos[0].v).toEqual({ corr: null });
  });

  it('si ninguna aplica no llama a la serie pero responde con intervalos vacíos', async () => {
    const r = await request(app).get(SERIES.replace('vars=corr,temp', 'vars=bat')).set(ADM);
    expect(r.status).toBe(200);
    expect(repo.leerSeries).not.toHaveBeenCalled();
    expect(r.body.noAplican).toEqual(['bat']);
    expect(r.body.puntos[0].v).toEqual({});
  });

  it('bandas por tipo', async () => {
    repo.leerBandas.mockResolvedValue([
      { tipo: 'lote', inicio: D('2026-07-01T06:00:00Z'), fin: D('2026-07-01T09:00:00Z'), texto: 'L2-2607-01 · Porcelanato' },
      { tipo: 'paro', inicio: D('2026-07-01T07:00:00Z'), fin: null, texto: 'Paro · sin clasificar' },
      { tipo: 'corte', inicio: D('2026-07-01T08:00:00Z'), fin: D('2026-07-01T08:10:00Z'), texto: 'Corte de energía · Planta' },
    ]);
    const r = await request(app).get(SERIES).set(ADM);
    expect(r.body.bandas.lotes).toEqual([{ inicio: '2026-07-01T06:00:00.000Z', fin: '2026-07-01T09:00:00.000Z', texto: 'L2-2607-01 · Porcelanato' }]);
    expect(r.body.bandas.paros).toEqual([{ inicio: '2026-07-01T07:00:00.000Z', fin: null, texto: 'Paro · sin clasificar' }]);
    expect(r.body.bandas.cortes).toHaveLength(1);
  });
});

describe('vistas', () => {
  it('GET lista las del usuario de la sesión', async () => {
    repo.listarVistas.mockResolvedValue([fila]);
    const r = await request(app).get('/api/graficas/vistas').set(ADM);
    expect(repo.listarVistas).toHaveBeenCalledWith(ADMIN_ID);
    expect(r.body).toEqual([{ id: 7, nombre: 'Mi vista', j: J, desde: '2026-07-01', hasta: '2026-07-02', creada: '2026-07-10T12:00:00.000Z' }]);
  });

  it('POST guarda con el usuario de la sesión y devuelve la vista', async () => {
    repo.guardarVista.mockResolvedValue(fila);
    const r = await request(app).post('/api/graficas/vistas').set(ADM).send({ nombre: '  Mi vista ', j: J, desde: '2026-07-01', hasta: '2026-07-02' });
    expect(r.status).toBe(200);
    expect(r.body.id).toBe(7);
    const [u, nombre, json, d, h] = repo.guardarVista.mock.calls[0];
    expect([u, nombre]).toEqual([ADMIN_ID, 'Mi vista']);
    expect(JSON.parse(json)).toEqual(J);
    expect([d.toISOString(), h.toISOString()]).toEqual(['2026-07-01T00:00:00.000Z', '2026-07-02T00:00:00.000Z']);
  });

  const ok = { nombre: 'x', j: J, desde: '2026-07-01', hasta: '2026-07-02' };
  it.each([
    ['sin nombre', { ...ok, nombre: ' ' }], ['nombre de 101', { ...ok, nombre: 'a'.repeat(101) }],
    ['1 variable', { ...ok, j: { ...J, v: ['corr'] } }], ['5 variables', { ...ok, j: { ...J, v: ['corr', 'temp', 'frec', 'pot', 'volt'] } }],
    ['variable desconocida', { ...ok, j: { ...J, v: ['corr', 'zzz'] } }], ['repetidas', { ...ok, j: { ...J, v: ['corr', 'corr'] } }],
    ['sin j', { ...ok, j: undefined }], ['amb mala', { ...ok, j: { ...J, amb: 'Z' } }], ['eje malo', { ...ok, j: { ...J, eje: { temp: 'X' } } }],
    ['fecha mala', { ...ok, desde: 'ayer' }], ['hasta < desde', { ...ok, desde: '2026-07-05', hasta: '2026-07-01' }],
  ])('POST 400: %s', async (_n, cuerpo) => {
    expect((await request(app).post('/api/graficas/vistas').set(ADM).send(cuerpo)).status).toBe(400);
    expect(repo.guardarVista).not.toHaveBeenCalled();
  });

  it('POST: 400 de la base se propaga', async () => {
    repo.guardarVista.mockRejectedValue(new ReglaError(400, 'Una vista lleva de 2 a 4 variables.'));
    expect((await request(app).post('/api/graficas/vistas').set(ADM).send(ok)).status).toBe(400);
  });

  it('DELETE 204, 404 si no es suya y 400 con id inválido', async () => {
    repo.borrarVista.mockResolvedValueOnce(undefined);
    expect((await request(app).delete('/api/graficas/vistas/7').set(ADM)).status).toBe(204);
    expect(repo.borrarVista).toHaveBeenCalledWith(ADMIN_ID, 7);
    repo.borrarVista.mockRejectedValueOnce(new ReglaError(404, 'La vista no existe.'));
    expect((await request(app).delete('/api/graficas/vistas/8').set(ADM)).status).toBe(404);
    expect((await request(app).delete('/api/graficas/vistas/abc').set(ADM)).status).toBe(400);
  });
});
