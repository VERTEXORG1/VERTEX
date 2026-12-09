import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';

const { leerModelos, leerMapa } = vi.hoisted(() => ({ leerModelos: vi.fn(), leerMapa: vi.fn() }));
vi.mock('../admin-modelos.repository', () => ({ leerModelos, leerMapa }));

const app = createApp();
const auth = (rol: string[]) => ({
  Authorization: `Bearer ${jwt.sign({ userId: '11111111-1111-1111-1111-111111111111', username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`,
});

beforeEach(() => {
  leerModelos.mockReset().mockResolvedValue([
    { modelo_inversor_id: 1, marca: 'Danfoss', modelo: 'FC-51', protocolo: 'MODBUS_RTU', funciones_modbus: '03', baudios: 9600, paridad: 'N', notas: null, activo: true, inversores: 3 },
    { modelo_inversor_id: 2, marca: 'WEG', modelo: 'CFW', protocolo: 'OTRO', funciones_modbus: null, baudios: null, paridad: null, notas: 'x', activo: false, inversores: 0 },
  ]);
  leerMapa.mockReset().mockResolvedValue([
    { mapa_id: 7, modelo_inversor_id: 1, variable_codigo: 'CORRIENTE_MOTOR', variable_nombre: 'Corriente', unidad: 'A', registro: '40003', registro_alto: null, tipo_dato: 'UINT16', escala: 0.1, columna_lectura: 'corriente', confirmado: 1, vigente_desde: new Date('2026-01-01T00:00:00Z') },
  ]);
});

describe('GET /api/admin/modelos', () => {
  it('401 sin sesión y 403 para otros roles', async () => {
    expect((await request(app).get('/api/admin/modelos')).status).toBe(401);
    expect((await request(app).get('/api/admin/modelos').set(auth(['DIRECTOR_PRODUCCION']))).status).toBe(403);
    expect(leerModelos).not.toHaveBeenCalled();
  });

  it('devuelve cada modelo con su mapa vigente', async () => {
    const r = await request(app).get('/api/admin/modelos').set(auth(['ADMINISTRADOR']));
    expect(r.status).toBe(200);
    expect(r.body.modelos).toHaveLength(2);
    expect(r.body.modelos[0]).toMatchObject({ modeloInversorId: 1, marca: 'Danfoss', protocolo: 'MODBUS_RTU', baudios: 9600, inversores: 3, activo: true });
    expect(r.body.modelos[0].registros[0]).toEqual({
      mapaId: 7, variableCodigo: 'CORRIENTE_MOTOR', variableNombre: 'Corriente', unidad: 'A', registro: '40003', registroAlto: null,
      tipoDato: 'UINT16', escala: 0.1, columnaLectura: 'corriente', confirmado: true, vigenteDesde: '2026-01-01T00:00:00.000Z',
    });
    expect(r.body.modelos[1].registros).toEqual([]);
  });

  it('sin modelos devuelve lista vacía', async () => {
    leerModelos.mockResolvedValue([]);
    leerMapa.mockResolvedValue([]);
    const r = await request(app).get('/api/admin/modelos').set(auth(['ADMINISTRADOR']));
    expect(r.body).toEqual({ modelos: [] });
  });
});
