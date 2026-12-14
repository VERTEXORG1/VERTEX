import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';

const repo = vi.hoisted(() => ({
  leerNodos: vi.fn(), leerAsignaciones: vi.fn(), leerAgregados: vi.fn(), leerUltimas: vi.fn(), leerBssid: vi.fn(),
  leerAps: vi.fn(), leerReceptores: vi.fn(), leerInterrupciones: vi.fn(), leerUltimaLectura: vi.fn(), leerCalendarioLineas: vi.fn(),
}));
vi.mock('../red.repository', () => repo);

import { leerRedC3 } from '../red.service';

const D = (s: string) => new Date(s);
const AHORA = D('2026-07-10T12:00:00Z');
const P = { desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z' };
const nodo = (caja_num: number, linea: number | null, posicion: number | null, extra = {}) =>
  ({ caja_num, nombre: null, tipo: 'CAJA', linea, caja: linea ? `L${linea}-C0${posicion}` : null, posicion, ...extra });
const agg = (caja_num: number, recibidas: number, recibidas_hoy: number) =>
  ({ caja_num, recibidas, rssi_prom: -70.04, rssi_min: -82, bajo: 3, reconexiones: 2, reinicios: 1, recibidas_hoy });

beforeEach(() => {
  Object.values(repo).forEach((m) => m.mockReset());
  repo.leerNodos.mockResolvedValue([nodo(5, 2, 1), nodo(3, 1, 2), nodo(2, 1, 1), nodo(4, 3, 1)]);
  repo.leerAsignaciones.mockResolvedValue([2, 3, 4, 5].map((n) => ({ caja_num: n, desde: D('2026-07-01T05:00:00Z'), hasta: null })));
  repo.leerAgregados.mockResolvedValue([agg(2, 100, 288), agg(3, 100, 100), agg(5, 50, 0)]);
  repo.leerUltimas.mockResolvedValue([
    { caja_num: 2, instante: D('2026-07-10T11:55:00Z'), rssi_prom_dbm: -60, cola: 4 },
    { caja_num: 3, instante: D('2026-07-10T11:50:00Z'), rssi_prom_dbm: -80, cola: 0 },
    { caja_num: 5, instante: D('2026-07-10T10:00:00Z'), rssi_prom_dbm: -60, cola: 1 },
  ]);
  repo.leerBssid.mockResolvedValue([
    { caja_num: 2, bssid: '02A0B1000001', n: 90 }, { caja_num: 2, bssid: '02A0B1000002', n: 10 },
    { caja_num: 3, bssid: '02A0B1000001', n: 100 }, { caja_num: 5, bssid: '02A0B1000002', n: 50 },
  ]);
  repo.leerAps.mockResolvedValue([
    { ap_id: 1, nombre: 'AP-1', bssid: '02A0B1000001', lado: 'Lado del banco mecanico' },
    { ap_id: 2, nombre: 'AP-2', bssid: '02A0B1000002', lado: null },
  ]);
  repo.leerReceptores.mockResolvedValue([]);
  repo.leerCalendarioLineas.mockResolvedValue([]);
  repo.leerInterrupciones.mockResolvedValue([{ clase: 'CORTE_ENERGIA', inicio: D('2026-07-09T10:00:00Z'), fin: null, duracion_min: null, linea: 2, cajas_afectadas: 3 }]);
  repo.leerUltimaLectura.mockResolvedValue(D('2026-07-21T13:00:00Z'));
});

describe('leerRedC3', () => {
  it('lineasApagadas: solo las que el calendario no-ACTIVA cubre entero', async () => {
    repo.leerCalendarioLineas.mockResolvedValue([
      { linea: 1, desde: D('2026-06-01T00:00:00Z'), hasta: null, estado: 'APAGADA_PROGRAMA' },
      { linea: 2, desde: D('2026-07-05T00:00:00Z'), hasta: null, estado: 'APAGADA_PROGRAMA' },
      { linea: 3, desde: D('2026-06-01T00:00:00Z'), hasta: D('2026-07-20T00:00:00Z'), estado: 'PARO_PROGRAMADO' },
      { linea: 3, desde: D('2026-07-20T00:00:00Z'), hasta: null, estado: 'PARO_PROGRAMADO' },
      { linea: 4, desde: D('2026-06-01T00:00:00Z'), hasta: null, estado: 'ACTIVA' },
    ]);
    const r = await leerRedC3(P, AHORA);
    expect(r.lineasApagadas).toEqual([1, 3]);
    expect(repo.leerCalendarioLineas).toHaveBeenCalledWith(D(P.desde), D(P.hasta));
  });

  it('lineasApagadas vacio sin calendario', async () => {
    expect((await leerRedC3(P, AHORA)).lineasApagadas).toEqual([]);
  });

  it('estado sin/debil/ok, orden y resumen', async () => {
    const r = await leerRedC3(P, AHORA);
    expect(r.nodos.map((n) => n.nodoNum)).toEqual([2, 3, 5, 4]); // línea, posición
    const por = Object.fromEntries(r.nodos.map((n) => [n.nodoNum, n]));
    expect(por[2]).toMatchObject({ estado: 'ok', rssiAhora: -60, cola: 4, ap: 'AP-1', linea: 1, caja: 'L1-C01', cajaPosicion: 1, nombre: 'ND-2', rssiProm: -70, rssiMin: -82 });
    expect(por[3].estado).toBe('debil');
    expect(por[5].estado).toBe('sin'); // última lectura hace 2 h
    expect(por[4]).toMatchObject({ estado: 'sin', ultimaLectura: null, rssiAhora: null, rssiProm: null, ventanasBajo: null, ap: null, ventanasRecibidas: 0 });
    expect(r.resumen).toMatchObject({ nodos: 4, conSenal: 2, debiles: 1, sinSenal: 2 });
    // ref = última lectura (11:55); la del nodo 5 (10:00) queda fuera de los 15 min
  });

  it('ref = fin de los datos: período ya cerrado no deja todo en sin', async () => {
    repo.leerUltimas.mockResolvedValue([{ caja_num: 2, instante: D('2026-07-21T13:00:00Z'), rssi_prom_dbm: -60, cola: 0 }, { caja_num: 3, instante: D('2026-07-21T12:55:00Z'), rssi_prom_dbm: -80, cola: 0 }]);
    const r = await leerRedC3(P, D('2026-12-10T00:00:00Z'));
    expect(r.resumen).toMatchObject({ conSenal: 2, debiles: 1, sinSenal: 2 });
    expect(r.dias7[6]).toBe('2026-07-21');
  });

  it('ventanas esperadas y ventanasHoyPct', async () => {
    const r = await leerRedC3(P, AHORA);
    // período hasta la última lectura (10/07 11:55): 9 d 6 h 55 min
    expect(r.nodos.find((n) => n.nodoNum === 2)!.ventanasEsperadas).toBe(Math.floor((D('2026-07-10T11:55:00Z').getTime() - D('2026-07-01T05:00:00Z').getTime()) / 300_000));
    // último día: 288 esperadas por nodo × 4 nodos asignados = 1152; recibidas hoy 288+100+0
    expect(r.resumen.ventanasHoyPct).toBe(33.7);
  });

  it('ventanasHoyPct null sin esperadas', async () => {
    repo.leerAsignaciones.mockResolvedValue([]);
    expect((await leerRedC3(P, AHORA)).resumen.ventanasHoyPct).toBeNull();
  });

  it('APs con sus líneas, receptores, interrupciones y dias7', async () => {
    const r = await leerRedC3(P, AHORA);
    expect(r.aps).toEqual([
      { nombre: 'AP-1', bssid: '02A0B1000001', lado: 'Lado del banco mecanico', lineas: [1] },
      { nombre: 'AP-2', bssid: '02A0B1000002', lado: null, lineas: [2] },
    ]);
    expect(r.receptores).toEqual([]);
    expect(r.interrupciones[0]).toMatchObject({ clase: 'CORTE_ENERGIA', fin: null, linea: 2, cajasAfectadas: 3 });
    expect(r.dias7).toEqual(['2026-07-04', '2026-07-05', '2026-07-06', '2026-07-07', '2026-07-08', '2026-07-09', '2026-07-10']);
  });

  it('sin período: mes de la última lectura', async () => {
    const r = await leerRedC3({}, AHORA);
    expect(r.desde).toBe('2026-07-01T05:00:00.000Z');
    expect(r.hasta).toBe('2026-08-01T05:00:00.000Z');
  });

  it('400 en español', async () => {
    await expect(leerRedC3({ desde: 'x', hasta: 'y' }, AHORA)).rejects.toMatchObject({ status: 400, message: expect.stringMatching(/ISO/) });
    await expect(leerRedC3({ desde: P.hasta, hasta: P.desde }, AHORA)).rejects.toMatchObject({ status: 400 });
    await expect(leerRedC3({ desde: '2026-01-01', hasta: '2026-06-01' }, AHORA)).rejects.toMatchObject({ status: 400 });
    await expect(leerRedC3({ desde: P.desde }, AHORA)).rejects.toMatchObject({ status: 400 });
  });
});

describe('HTTP', () => {
  const app = createApp();
  const token = jwt.sign({ userId: '11111111-1111-1111-1111-111111111111', username: 'u', email: null, rol: ['TECNICO'] }, process.env.JWT_SECRET as string, { expiresIn: '1h' });
  it('401 sin sesión', async () => {
    expect((await request(app).get('/api/red/c3')).status).toBe(401);
  });
  it('200 y 400 con sesión', async () => {
    const ok = await request(app).get('/api/red/c3').query(P).set('Authorization', `Bearer ${token}`);
    expect(ok.status).toBe(200);
    expect(ok.body.nodos).toHaveLength(4);
    const mal = await request(app).get('/api/red/c3').query({ desde: 'x', hasta: 'y' }).set('Authorization', `Bearer ${token}`);
    expect(mal.status).toBe(400);
    expect(mal.body.error).toMatch(/ISO/);
  });
});
