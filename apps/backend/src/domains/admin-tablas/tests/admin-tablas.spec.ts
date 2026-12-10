import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import { ReglaError } from '../../identity/identity.repository';
import { TAB_SEC } from '../tablas.catalogo';

const { leerConteos, leerColumnas, leerFilas, leerParametros, guardarParametro } = vi.hoisted(() => ({
  leerConteos: vi.fn(),
  leerColumnas: vi.fn(),
  leerFilas: vi.fn(),
  leerParametros: vi.fn(),
  guardarParametro: vi.fn(),
}));
vi.mock('../admin-tablas.repository', async (orig) => ({
  ...(await orig<typeof import('../admin-tablas.repository')>()),
  leerConteos, leerColumnas, leerFilas, leerParametros, guardarParametro,
}));

const ADMIN_ID = '11111111-1111-1111-1111-111111111111';
const app = createApp();
const auth = (rol: string[]) => ({
  Authorization: `Bearer ${jwt.sign({ userId: ADMIN_ID, username: 'adm', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`,
});
const admin = auth(['ADMINISTRADOR']);
const cuerpo = { clave: 'PORCENTAJE_EVENTO', ambito: 'GLOBAL', ambitoId: null, valor: '5', vigenteDesde: null, motivo: 'Ajuste acordado con planta' };

beforeEach(() => {
  leerConteos.mockReset().mockResolvedValue([{ tabla: 'Usuarios', filas: 4 }, { tabla: 'Motores', filas: '12' }]);
  leerColumnas.mockReset().mockResolvedValue([
    { nombre: 'usuario_id', tipo: 'uniqueidentifier', nula: 0, es_clave: 1 },
    { nombre: 'username', tipo: 'varchar', nula: 0, es_clave: 0 },
    { nombre: 'password_hash', tipo: 'nvarchar', nula: 0, es_clave: 0 },
    { nombre: 'Token_Reset', tipo: 'nvarchar', nula: 1, es_clave: 0 },
    { nombre: 'creado_en', tipo: 'datetime2', nula: 0, es_clave: 0 },
    { nombre: 'sello', tipo: 'varbinary', nula: 1, es_clave: 0 },
  ]);
  leerFilas.mockReset().mockResolvedValue([['u-1', 'adm', new Date('2026-12-01T05:00:00Z'), Buffer.from([1])]]);
  leerParametros.mockReset().mockResolvedValue([
    { param_hist_id: 3, clave: 'X', valor: '1', ambito: 'GLOBAL', ambito_id: null, vigente_desde: new Date('2026-12-01T05:00:00Z'), vigente_hasta: null, motivo: 'm', cambiado_por: 'adm' },
  ]);
  guardarParametro.mockReset().mockResolvedValue(undefined);
});

describe('seguridad', () => {
  it('401 sin sesión y 403 para otros roles en los 4 endpoints', async () => {
    for (const [m, u] of [['get', '/api/admin/tablas'], ['get', '/api/admin/tablas/Usuarios'], ['get', '/api/admin/parametros'], ['post', '/api/admin/parametros']] as const) {
      expect((await request(app)[m](u)).status).toBe(401);
      expect((await request(app)[m](u).set(auth(['TECNICO']))).status).toBe(403);
    }
    expect(leerFilas).not.toHaveBeenCalled();
    expect(guardarParametro).not.toHaveBeenCalled();
  });
});

describe('GET /api/admin/tablas', () => {
  it('catálogo: 8 sectores, todas las tablas de la lista blanca y conteos', async () => {
    const r = await request(app).get('/api/admin/tablas').set(admin);
    expect(r.status).toBe(200);
    expect(r.body.sectores).toHaveLength(8);
    const tablas = r.body.sectores.flatMap((s: { tablas: unknown[] }) => s.tablas);
    expect(tablas).toHaveLength(TAB_SEC.flatMap((s) => s[2]).length);
    expect(tablas).toHaveLength(60);
    expect(tablas.find((t: { tabla: string }) => t.tabla === 'Motores')).toMatchObject({ edicion: 'VAE', vaciaPermitida: false, filas: 12 });
    expect(tablas.find((t: { tabla: string }) => t.tabla === 'Roles').filas).toBeNull();
  });
});

describe('GET /api/admin/tablas/:tabla', () => {
  it('tabla fuera de la lista blanca → 404 sin tocar la base', async () => {
    for (const t of ['sys.objects', 'Auditoria', 'Usuarios%3BDROP', 'usuarios']) {
      expect((await request(app).get(`/api/admin/tablas/${t}`).set(admin)).status).toBe(404);
    }
    expect(leerColumnas).not.toHaveBeenCalled();
    expect(leerFilas).not.toHaveBeenCalled();
  });

  it('excluye columnas sensibles y normaliza valores', async () => {
    const r = await request(app).get('/api/admin/tablas/Usuarios').set(admin);
    expect(r.status).toBe(200);
    expect(r.body.columnas.map((c: { nombre: string }) => c.nombre)).toEqual(['usuario_id', 'username', 'creado_en', 'sello']);
    expect(r.body.columnas[0]).toEqual({ nombre: 'usuario_id', tipo: 'uniqueidentifier', nula: false, esClave: true });
    expect(r.body.filas).toEqual([['u-1', 'adm', '2026-12-01T05:00:00.000Z', '(binario)']]);
    expect(r.body.total).toBe(4);
    expect(r.body.limite).toBe(200);
  });

  it('el SELECT dinámico excluye las sensibles y usa QUOTENAME', async () => {
    const { SQL_FILAS, PATRONES_SENSIBLES } = await import('../admin-tablas.repository');
    for (const p of PATRONES_SENSIBLES) expect(SQL_FILAS).toContain(`NOT LIKE '%${p}%'`);
    expect(SQL_FILAS).toContain('QUOTENAME(@tabla)');
    expect(SQL_FILAS).toContain('QUOTENAME(c.COLUMN_NAME)');
  });

  it('límite acotado a 1–500, por defecto 200', async () => {
    for (const [q, esperado] of [['', 200], ['?limite=9999', 500], ['?limite=0', 1], ['?limite=-5', 1], ['?limite=abc', 200], ['?limite=50', 50]] as const) {
      leerFilas.mockClear();
      const r = await request(app).get(`/api/admin/tablas/Usuarios${q}`).set(admin);
      expect(r.status).toBe(200);
      expect(r.body.limite).toBe(esperado);
      expect(leerFilas).toHaveBeenCalledWith('Usuarios', esperado);
    }
  });
});

describe('parámetros', () => {
  it('GET: vigentes por defecto, todos=1 trae el historial, filtro de ámbito validado', async () => {
    const r = await request(app).get('/api/admin/parametros').set(admin);
    expect(r.status).toBe(200);
    expect(leerParametros).toHaveBeenLastCalledWith(null, null, false);
    expect(r.body.filas[0]).toEqual({
      id: 3, clave: 'X', valor: '1', ambito: 'GLOBAL', ambitoId: null,
      vigenteDesde: '2026-12-01T05:00:00.000Z', vigenteHasta: null, motivo: 'm', cambiadoPor: 'adm',
    });
    await request(app).get('/api/admin/parametros?ambito=linea&ambitoId=L1&todos=1').set(admin);
    expect(leerParametros).toHaveBeenLastCalledWith('LINEA', 'L1', true);
    expect((await request(app).get('/api/admin/parametros?ambito=NOPE').set(admin)).status).toBe(400);
  });

  it('POST valida clave, ámbito, GLOBAL/ambitoId, valor y motivo ≥ 10', async () => {
    const malos = [
      { ...cuerpo, clave: '' }, { ...cuerpo, clave: 'a b;--' }, { ...cuerpo, ambito: 'XX' },
      { ...cuerpo, ambitoId: 'L1' }, { ...cuerpo, ambito: 'LINEA', ambitoId: null },
      { ...cuerpo, valor: '' }, { ...cuerpo, motivo: 'corto' }, { ...cuerpo, vigenteDesde: 'no-fecha' },
    ];
    for (const b of malos) expect((await request(app).post('/api/admin/parametros').set(admin).send(b)).status).toBe(400);
    expect(guardarParametro).not.toHaveBeenCalled();
  });

  it('POST guarda con el usuario de la sesión y devuelve vigentes', async () => {
    const r = await request(app).post('/api/admin/parametros').set(admin).send({ ...cuerpo, ambito: 'linea', ambitoId: 'L1', vigenteDesde: '2026-12-10T05:00:00Z' });
    expect(r.status).toBe(200);
    expect(guardarParametro).toHaveBeenCalledWith(
      ADMIN_ID,
      expect.objectContaining({ clave: 'PORCENTAJE_EVENTO', ambito: 'LINEA', ambitoId: 'L1', valor: '5', vigenteDesde: new Date('2026-12-10T05:00:00Z') }),
      expect.anything(),
    );
    expect(leerParametros).toHaveBeenLastCalledWith(null, null, false);
    expect(r.body.filas).toHaveLength(1);
  });

  it('POST mapea errores del procedimiento (400/403/404) con su mensaje', async () => {
    for (const s of [400, 403, 404]) {
      guardarParametro.mockRejectedValueOnce(new ReglaError(s, `Mensaje ${s}`));
      const r = await request(app).post('/api/admin/parametros').set(admin).send(cuerpo);
      expect(r.status).toBe(s);
      expect(r.body).toEqual({ error: `Mensaje ${s}` });
    }
  });
});
