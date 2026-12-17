import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../app';

/* Pesos (COP) por rol: sin verCostos el servidor los manda en null (Energía, Bandeja, Gráficas) */

const energia = vi.hoisted(() => ({ leerEnergiaC3: vi.fn() }));
vi.mock('../domains/energia/energia.service', async (orig) => ({ ...(await orig<object>()), ...energia }));
const repo = vi.hoisted(() => ({ listarCasos: vi.fn(), listarCausas: vi.fn(), leerCorteSobrecarga: vi.fn() }));
vi.mock('../domains/bandeja/bandeja.repository', async (orig) => ({ ...(await orig<object>()), ...repo }));
const grafRepo = vi.hoisted(() => ({ leerObjetos: vi.fn(), leerSeries: vi.fn(), leerBandas: vi.fn() }));
vi.mock('../domains/graficas/graficas.repository', async (orig) => ({ ...(await orig<object>()), ...grafRepo }));

import { estado } from './permisosFalso';
const SERIES = '/api/graficas/series?amb=C&obj=CERO-011&vars=cop,precio,corr&desde=2026-07-01&hasta=2026-07-01&agr=h';
const app = createApp();
const ID = '44444444-4444-4444-4444-444444444444';
const token = (rol: string[]) => `Bearer ${jwt.sign({ userId: ID, username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`;
// Con y sin pesos según el contrato: [rol, verCostos]
const ROLES: [string, boolean][] = [
  ['ADMINISTRADOR', true], ['GERENTE', true], ['ING_MANTENIMIENTO', true], ['DIRECTOR_PRODUCCION', true], ['TECNICO', false], ['TECNICO_OPERATIVO', false],
];

const fila = {
  origen: 'PARO', clave: '4521', instante: new Date('2026-07-21T13:00:00Z'), fin: new Date('2026-07-21T14:00:00Z'),
  tipo_raw: 'LINEA', estado_raw: 'CONFIRMADO', resuelto: 1, prioridad: 'ALTA', detalle: 'Dejo de enviar', causa_id: null, causa_sugerida_id: null,
  causa_codigo: null, refuerzos: null, valor_antes: null, valor_despues: null, origen_frecuencia: null, motivo: null, caudal_lh: null,
  falla_sigla: null, falla_descripcion: null, equipo_num: 165, inversor_num: null, cero: 'CERO-013', caja_num: 11, caja: 'L1-C01', linea: 1,
  posicion_en_caja: 2, rol: 'BOMBA', lote_codigo: 'L-1', producto: 'P', formato: 'F', precio_m2: 12000, piezas_min: 10, area_m2: 0.5,
};

beforeEach(() => {
  energia.leerEnergiaC3.mockReset().mockResolvedValue({ ok: true });
  repo.listarCasos.mockReset().mockResolvedValue([fila]);
  repo.listarCausas.mockReset().mockResolvedValue([]);
  repo.leerCorteSobrecarga.mockReset().mockResolvedValue(null);
  grafRepo.leerObjetos.mockReset().mockResolvedValue({ mes: [{ desde: '2026-07-01', hasta: '2026-07-31' }], objetos: [] });
  grafRepo.leerBandas.mockReset().mockResolvedValue([]);
  grafRepo.leerSeries.mockReset().mockResolvedValue([
    { t: new Date('2026-07-01T00:00:00Z'), var_id: 'cop', valor: 5000 },
    { t: new Date('2026-07-01T00:00:00Z'), var_id: 'precio', valor: 600 },
    { t: new Date('2026-07-01T00:00:00Z'), var_id: 'corr', valor: 12 },
  ]);
});

describe('pesos por rol', () => {
  it.each(ROLES)('Energía %s: verCostos=%s llega al servicio', async (rol, ver) => {
    const r = await request(app).get('/api/energia/c3').set('Authorization', token([rol]));
    expect(r.status).toBe(200);
    expect(energia.leerEnergiaC3).toHaveBeenCalledWith(expect.anything(), ver);
  });

  it.each(ROLES.filter(([r]) => r !== 'TECNICO_OPERATIVO'))('Bandeja %s: precio y total en COP solo con verCostos', async (rol, ver) => {
    const r = await request(app).get('/api/bandeja').set('Authorization', token([rol]));
    expect(r.status).toBe(200);
    expect(r.body.verCostos).toBe(ver);
    const costo = r.body.casos[0].costo;
    expect(costo.m2Perdidos).toBe(300); // 60 min × 10 piezas/min × 0.5 m²: no es pesos
    expect(costo.precioM2).toBe(ver ? 12000 : null);
    expect(costo.total).toBe(ver ? 3600000 : null);
    expect(JSON.stringify(r.body).includes('12000')).toBe(ver);
  });

  it.each(ROLES.filter(([r]) => !['TECNICO', 'TECNICO_OPERATIVO'].includes(r)))('Gráficas %s: cop, copop y precio llegan con pesos', async (rol) => {
    const r = await request(app).get(SERIES).set('Authorization', token([rol]));
    expect(r.status).toBe(200);
    expect(r.body.puntos.find((p: { v: Record<string, unknown> }) => p.v.corr === 12).v).toMatchObject({ cop: 5000, precio: 600, corr: 12 });
  });

  it('Gráficas: sin verCostos (usuario con GRAFICAS propia y rol sin pesos) cop y precio salen en null y lo demás no', async () => {
    estado.propios.set(ID, { GRAFICAS: 'VER' });
    const r = await request(app).get(SERIES).set('Authorization', token(['TECNICO']));
    expect(r.status).toBe(200);
    expect(r.body.puntos.find((p: { v: Record<string, unknown> }) => p.v.corr === 12).v).toMatchObject({ cop: null, precio: null, corr: 12 });
  });
});
