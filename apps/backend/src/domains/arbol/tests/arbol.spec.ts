import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';

const { leerFilas } = vi.hoisted(() => ({ leerFilas: vi.fn() }));
vi.mock('../arbol.repository', () => ({ leerFilas }));

const app = createApp();
const token = (rol: string[]) =>
  `Bearer ${jwt.sign({ userId: '1', username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`;

const cero = (codigo: string, lugar: string, extra: object = {}) => ({
  codigo, motores: 1, lugar, caja_codigo: null, nodo_mac: null, estado: null, lote_codigo: null, lote_producto: null, rssi: null, rssi_ts: null, ...extra,
});

beforeEach(() => {
  leerFilas.mockReset();
  leerFilas.mockResolvedValue({
    datosHasta: new Date('2026-12-12T05:00:00Z'),
    apagadas: [2],
    nodos: [{ linea: 1, nodos: 10, con_senal: 9 }, { linea: 2, nodos: 10, con_senal: 0 }],
    lineas: [{ numero: 1, nombre: 'Línea 1' }],
    tramos: [
      { linea: 1, numero: 1, activo: true, caja_codigo: 'L1-C01', nodo_mac: 'A4CF12000027', equipo_codigo: 'MT-003' },
      { linea: 1, numero: 2, activo: 1, caja_codigo: null, nodo_mac: null },
    ],
    ceros: [
      cero('CERO-011', 'LINEA_1', {
        motores: 2,
        caja_codigo: 'L1-C07', nodo_mac: 'A4CF12000007', estado: 'MARCHA', lote_codigo: 'L1-2607-07', lote_producto: 'Marmol',
        rssi: -61, rssi_ts: new Date('2026-09-01T05:00:00Z'),
      }),
      cero('CERO-020', 'BANCO_2'),
      cero('CERO-001', 'DISPONIBLES'),
    ],
  });
});

describe('GET /api/arbol', () => {
  it('exige autenticación', async () => {
    expect((await request(app).get('/api/arbol')).status).toBe(401);
  });

  it('responde a cualquier rol autenticado con el contrato', async () => {
    const r = await request(app).get('/api/arbol').set('Authorization', token(['OPERADOR']));
    expect(r.status).toBe(200);
    expect(Number.isNaN(Date.parse(r.body.actualizado))).toBe(false);
    expect(r.body.lineas.map((l: { numero: number }) => l.numero)).toEqual([1, 2, 3, 4, 5, 6]);
    for (const l of r.body.lineas) {
      expect(l.tramos).toHaveLength(20);
      expect(l.tramos.map((t: { numero: number }) => t.numero)).toEqual(Array.from({ length: 20 }, (_, i) => i + 1));
    }
    const l1 = r.body.lineas[0];
    expect(l1.tramos[0]).toEqual({ numero: 1, activo: true, caja_codigo: 'L1-C01', nodo_mac: 'A4CF12000027', equipo_codigo: 'MT-003' });
    expect(l1.tramos[1].activo).toBe(true);
    expect(l1.tramos[2]).toEqual({ numero: 3, activo: false, caja_codigo: null, nodo_mac: null, equipo_codigo: null });
    expect(r.body.lineas[1].nombre).toBe('Línea 2');
    expect(r.body.datosHasta).toBe('2026-12-12T05:00:00.000Z');
    expect(r.body.lineas.map((l: { apagada: boolean }) => l.apagada)).toEqual([false, true, false, false, false, false]);
    expect(r.body.lineas[0]).toMatchObject({ nodos: 10, nodosConSenal: 9 });
    expect(r.body.lineas[1]).toMatchObject({ nodos: 10, nodosConSenal: 0 });
    expect(r.body.lineas[2]).toMatchObject({ nodos: 0, nodosConSenal: 0 });
    expect(l1.ceros).toEqual([
      {
        codigo: 'CERO-011', motores: 2, caja_codigo: 'L1-C07', nodo_mac: 'A4CF12000007', estado: 'MARCHA',
        lote: { codigo: 'L1-2607-07', producto: 'Marmol' }, rssi: -61, rssi_ts: '2026-09-01T05:00:00.000Z',
      },
    ]);
    expect(r.body.fuera.map((f: { clave: string }) => f.clave)).toEqual(['BANCO_1', 'BANCO_2', 'DISPONIBLES']);
    expect(r.body.fuera[0].ceros).toEqual([]);
    expect(r.body.fuera[1].ceros[0]).toMatchObject({ codigo: 'CERO-020', motores: 1, lote: null, rssi: null, rssi_ts: null, estado: null });
    expect(r.body.fuera[2].nombre).toBe('Disponibles');
  });
});
