import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';

type Fila = Record<string, unknown>;
const res = (...sets: Fila[][]) => ({ recordset: sets[0] ?? [], recordsets: sets });

const { ejecutarSp } = vi.hoisted(() => ({ ejecutarSp: vi.fn() }));
vi.mock('../../admin-planta/admin-planta.db', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../../admin-planta/admin-planta.db')>()),
  ejecutarSp,
}));

const app = createApp();
const auth = (rol: string[]) => ({
  Authorization: `Bearer ${jwt.sign({ userId: '11111111-1111-1111-1111-111111111111', username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`,
});
const admin = auth(['ADMINISTRADOR']);
const RUTA = '/api/admin/auditoria';

const fila = {
  id: 'A9DB433E-F36B-1410-8D94-00DC4E3E9560',
  fuente: 'AUDITORIA',
  fecha: new Date('2026-12-01T13:12:00.000Z'),
  accion: 'LOGIN',
  categoria: 'INGRESO',
  area: 'SEG',
  origen: 'MANUAL',
  resultado: 'EXITO',
  usuario: 'admin.demo',
  entidad: 'Usuarios',
  entidad_id: 'x',
  cero: null,
  caja: null,
  sonda: null,
  valor_anterior: null,
  valor_nuevo: null,
  detalle: 'Inicio de sesión.',
  motivo: null,
  ip_origen: '10.0.0.1',
};

beforeEach(() => {
  ejecutarSp.mockReset();
  ejecutarSp.mockResolvedValue(
    res([fila], [{ cambios: 7, manuales: 5, automaticos: 2, fallos: 1 }], [{ todo: 9, seg: 4, pla: 3, aju: 0, pro: 0, man: 2 }]),
  );
});

const valores = () => {
  const params = (ejecutarSp.mock.calls[0] as [string, [string, unknown, unknown][]])[1];
  return (n: string) => params.find((p) => p[0] === n)?.[2];
};

describe('seguridad', () => {
  it('401 sin sesión y 403 sin ser administrador', async () => {
    expect((await request(app).get(RUTA)).status).toBe(401);
    expect((await request(app).get(RUTA).set(auth(['ING_MANTENIMIENTO']))).status).toBe(403);
    expect(ejecutarSp).not.toHaveBeenCalled();
  });
});

describe('validación (400)', () => {
  it.each([
    ['desde=2026-13-01'],
    ['desde=2026-02-30'],
    ['hasta=ayer'],
    ['desde=2026-12-05&hasta=2026-12-01'],
    ['area=XXX'],
    ['tam=0'],
    ['tam=201'],
    ['tam=abc'],
    ['desplazar=-1'],
    ['ingresos=2'],
  ])('%s', async (qs) => {
    const r = await request(app).get(`${RUTA}?${qs}`).set(admin);
    expect(r.status).toBe(400);
    expect(typeof r.body.mensaje).toBe('string');
    expect(ejecutarSp).not.toHaveBeenCalled();
  });
});

describe('GET /api/admin/auditoria', () => {
  it('convierte los días de Colombia a UTC y pasa los parámetros', async () => {
    const r = await request(app).get(`${RUTA}?desde=2026-12-01&hasta=2026-12-01&area=seg&tam=10&desplazar=20&ingresos=0&usuario=ana`).set(admin);
    expect(r.status).toBe(200);
    expect(ejecutarSp.mock.calls[0][0]).toBe('dbo.sp_vx_auditoria_listar_v2');
    const v = valores();
    expect((v('desde') as Date).toISOString()).toBe('2026-12-01T05:00:00.000Z');
    expect((v('hasta') as Date).toISOString()).toBe('2026-12-02T05:00:00.000Z');
    expect(v('area')).toBe('SEG');
    expect(v('tam')).toBe(10);
    expect(v('desplazar')).toBe(20);
    expect(v('incluir_ingresos')).toBe(false);
    expect(v('usuario')).toBe('ana');
  });

  it('valores por defecto sin filtros', async () => {
    await request(app).get(RUTA).set(admin);
    const v = valores();
    expect(v('desde')).toBeNull();
    expect(v('hasta')).toBeNull();
    expect(v('area')).toBeNull();
    expect(v('tam')).toBe(25);
    expect(v('desplazar')).toBe(0);
    expect(v('incluir_ingresos')).toBe(true);
  });

  it('devuelve la forma del contrato sin ip_origen', async () => {
    const r = await request(app).get(RUTA).set(admin);
    expect(r.status).toBe(200);
    expect(r.body.contadores).toEqual({ cambios: 7, manuales: 5, automaticos: 2, fallos: 1 });
    expect(r.body.porArea).toEqual({ todo: 9, SEG: 4, PLA: 3, AJU: 0, PRO: 0, MAN: 2 });
    expect(r.body).toMatchObject({ desplazar: 0, tam: 25 });
    expect(r.body.filas).toHaveLength(1);
    expect(r.body.filas[0].fecha).toBe('2026-12-01T13:12:00.000Z');
    expect(r.body.filas[0].id).toBe(fila.id);
    expect(r.body.filas[0]).not.toHaveProperty('ip_origen');
    expect(Object.keys(r.body.filas[0])).toHaveLength(18);
  });
});
