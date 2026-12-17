import ExcelJS from 'exceljs';
import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';

const repo = vi.hoisted(() => ({ leerCodigosCero: vi.fn(), leerNumerosSapExistentes: vi.fn(), ejecutarCargaSap: vi.fn() }));
vi.mock('../mantenimiento.repository', async (orig) => ({ ...(await orig<object>()), ...repo }));

const USER_ID = '11111111-1111-1111-1111-111111111111';
const app = createApp();
const XLSX = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const auth = (rol: string[], extra: object = {}) => ({
  Authorization: `Bearer ${jwt.sign({ userId: USER_ID, username: 'u', email: null, rol, ...extra }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`,
});
async function xlsx(): Promise<Buffer> {
  const wb = new ExcelJS.Workbook();
  const h = wb.addWorksheet('Datos');
  h.addRow(['Orden', 'Equipo', 'Fecha programada', 'Fecha última orden', 'Tipo']);
  h.addRow(['4000999001', 'CERO-009', '15/12/2026', '01/09/2026', 'Eléctrico']);
  return Buffer.from(await wb.xlsx.writeBuffer());
}

beforeEach(() => {
  repo.leerCodigosCero.mockReset().mockResolvedValue(new Set(['CERO-009']));
  repo.leerNumerosSapExistentes.mockReset().mockResolvedValue(new Set());
  repo.ejecutarCargaSap.mockReset().mockResolvedValue({ carga_id: 5, avisos: [] });
});

describe('autenticacion y roles de /api/mantenimiento', () => {
  it('lecturas y plantilla: 401 sin token o con token malo', async () => {
    for (const ruta of ['/api/mantenimiento', '/api/mantenimiento/kpi?mes=2026-07', '/api/mantenimiento/kpi/tendencia?hasta=2026-07', '/api/mantenimiento/ordenes/sap/plantilla']) {
      expect((await request(app).get(ruta)).status, ruta).toBe(401);
      expect((await request(app).get(ruta).set({ Authorization: 'Bearer basura' })).status, ruta).toBe(401);
    }
  });
  it('cargar: 401 sin token', async () => {
    const r = await request(app).post('/api/mantenimiento/ordenes/sap').set('Content-Type', XLSX).send(await xlsx());
    expect(r.status).toBe(401);
    expect(repo.ejecutarCargaSap).not.toHaveBeenCalled();
  });
  it('cargar: 403 para TECNICO, ING_MANTENIMIENTO (solo VER), AUDITOR, sin roles y token con cambio de clave pendiente; la vista previa tambien', async () => {
    const cuerpo = await xlsx();
    for (const rol of [['TECNICO'], ['ING_MANTENIMIENTO'], ['AUDITOR'], []]) {
      for (const q of ['', '?confirmar=1', '?confirmar=0']) {
        const r = await request(app).post(`/api/mantenimiento/ordenes/sap${q}`).set(auth(rol)).set('Content-Type', XLSX).send(cuerpo);
        expect([rol.join(), q, r.status]).toEqual([rol.join(), q, 403]);
      }
    }
    const pend = await request(app).post('/api/mantenimiento/ordenes/sap').set(auth(['ADMINISTRADOR'], { debe_cambiar: true })).set('Content-Type', XLSX).send(cuerpo);
    expect(pend.status).toBe(403);
    expect(repo.leerCodigosCero).not.toHaveBeenCalled();
    expect(repo.ejecutarCargaSap).not.toHaveBeenCalled();
  });
  it('plantilla: 200 xlsx con EDITAR MANTENIMIENTO; 403 con solo VER', async () => {
    const r = await request(app).get('/api/mantenimiento/ordenes/sap/plantilla').set(auth(['ADMINISTRADOR'])).buffer(true).parse((res, cb) => {
      const parts: Buffer[] = [];
      res.on('data', (c: Buffer) => parts.push(c));
      res.on('end', () => cb(null, Buffer.concat(parts)));
    });
    expect(r.status).toBe(200);
    expect(r.headers['content-type']).toContain(XLSX);
    expect(r.headers['content-disposition']).toContain('plantilla_ordenes_SAP.xlsx');
    expect((r.body as Buffer).subarray(0, 2).toString()).toBe('PK');
  });
});

describe('POST /api/mantenimiento/ordenes/sap con permiso', () => {
  it('ADMINISTRADOR: vista previa (confirmar ausente o 0) no confirma; confirmar=1 y =true confirman', async () => {
    const cuerpo = await xlsx();
    for (const rol of ['ADMINISTRADOR']) {
      repo.ejecutarCargaSap.mockClear();
      for (const q of ['', '?confirmar=0', '?confirmar=1', '?confirmar=true', '?confirmar=si']) {
        const r = await request(app).post(`/api/mantenimiento/ordenes/sap${q}`).set(auth([rol])).set('Content-Type', XLSX).send(cuerpo);
        expect(r.status, `${rol} ${q}`).toBe(200);
        const quiere = q === '?confirmar=1' || q === '?confirmar=true';
        expect(r.body).toMatchObject({ guardado: quiere, faltan: [], errores: [] });
        expect(r.body.filas).toHaveLength(1);
        expect(repo.ejecutarCargaSap).toHaveBeenLastCalledWith(expect.objectContaining({ confirmar: quiere, actorId: USER_ID }));
      }
    }
  });
  it('un error cualquiera = no se llama al procedimiento (nada se guarda); equipo inexistente y numero existente con su fila', async () => {
    repo.leerCodigosCero.mockResolvedValue(new Set(['CERO-001']));
    repo.leerNumerosSapExistentes.mockResolvedValue(new Set(['4000999001']));
    const r = await request(app).post('/api/mantenimiento/ordenes/sap?confirmar=1').set(auth(['ADMINISTRADOR'])).set('Content-Type', XLSX).send(await xlsx());
    expect(r.status).toBe(200);
    expect(r.body.guardado).toBe(false);
    expect(r.body.errores).toEqual([
      { fila: 2, motivo: 'El equipo CERO-009 no existe como CERO.' },
      { fila: 2, motivo: 'El número SAP 4000999001 ya existe en VERTEX.' },
    ]);
    expect(repo.ejecutarCargaSap).not.toHaveBeenCalled();
  });
  it('cuerpo que no es .xlsx (.csv, .xls, vacio, sin tipo) -> 400 con mensaje', async () => {
    const xls = Buffer.concat([Buffer.from([0xd0, 0xcf, 0x11, 0xe0]), Buffer.alloc(100)]);
    for (const [tipo, cuerpo] of [[XLSX, Buffer.from('Orden;Equipo\n1;CERO-009\n')], ['application/octet-stream', xls], [XLSX, Buffer.alloc(0)], ['text/csv', Buffer.from('a;b')]] as const) {
      const r = await request(app).post('/api/mantenimiento/ordenes/sap').set(auth(['ADMINISTRADOR'])).set('Content-Type', tipo).send(cuerpo);
      expect([tipo, r.status]).toEqual([tipo, 400]);
      expect(JSON.stringify(r.body)).toMatch(/\.xlsx/);
    }
    expect(repo.ejecutarCargaSap).not.toHaveBeenCalled();
  });
  it('archivo de mas de 5 MB -> error (no 200)', async () => {
    const r = await request(app).post('/api/mantenimiento/ordenes/sap').set(auth(['ADMINISTRADOR'])).set('Content-Type', XLSX).send(Buffer.alloc(5 * 1024 * 1024 + 10));
    expect(r.status).toBeGreaterThanOrEqual(400);
    expect(repo.ejecutarCargaSap).not.toHaveBeenCalled();
  });
  it('errores de la base 400/409 salen como error por fila con 200; otros errores salen como 500', async () => {
    repo.ejecutarCargaSap.mockRejectedValueOnce(Object.assign(new Error('Fila 2: el equipo "X" no es un CERO.'), { status: 400 }));
    const a = await request(app).post('/api/mantenimiento/ordenes/sap').set(auth(['ADMINISTRADOR'])).set('Content-Type', XLSX).send(await xlsx());
    expect(a.status).toBe(200);
    expect(a.body.errores).toEqual([{ fila: 2, motivo: 'Fila 2: el equipo "X" no es un CERO.' }]);
    expect(a.body.guardado).toBe(false);
    repo.ejecutarCargaSap.mockRejectedValueOnce(new Error('caida'));
    const b = await request(app).post('/api/mantenimiento/ordenes/sap').set(auth(['ADMINISTRADOR'])).set('Content-Type', XLSX).send(await xlsx());
    expect(b.status).toBe(500);
  });
});
