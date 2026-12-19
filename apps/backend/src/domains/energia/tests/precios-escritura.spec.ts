import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import { PlantaError } from '../../admin-planta/admin-planta.db';

const { ejecutarSp } = vi.hoisted(() => ({ ejecutarSp: vi.fn() }));
vi.mock('../../admin-planta/admin-planta.db', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../../admin-planta/admin-planta.db')>()),
  ejecutarSp,
}));
vi.mock('../../identity/identity.service', async (importOriginal) => {
  const real = await importOriginal<typeof import('../../identity/identity.service')>();
  return {
    ...real,
    verificarPasswordPropia: vi.fn(async (_id: string, password: string) => {
      if (password !== 'clave-buena') throw new real.PasswordActualError();
    }),
  };
});

const app = createApp();
const auth = (rol: string[]) => ({
  Authorization: `Bearer ${jwt.sign({ userId: '1', username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`,
});
const admin = auth(['ADMINISTRADOR']);

const PRECIO = { productoId: 3, formatoId: 2, calidad: 'PRIMERA', copM2: 41500, desde: '2026-12-01', hasta: null, motivo: 'Ajuste de lista de diciembre', password_actual: 'clave-buena' };
const TARIFA = { copKwh: 780.5, desde: '2026-12-01', hasta: null, motivo: 'Nueva factura del comercializador', password_actual: 'clave-buena' };
const RUTAS: [string, Record<string, unknown>][] = [['/api/energia/precios-producto', PRECIO], ['/api/energia/tarifas', TARIFA]];

beforeEach(() => {
  ejecutarSp.mockReset();
  ejecutarSp.mockResolvedValue({ recordset: [{ precio_id: 9 }], recordsets: [] });
});

describe.each(RUTAS)('PUT %s', (url, cuerpo) => {
  it('401 sin token y 403 si no es administrador', async () => {
    expect((await request(app).put(url).send(cuerpo)).status).toBe(401);
    for (const rol of ['GERENTE', 'DIRECTOR_PRODUCCION', 'TECNICO']) {
      expect((await request(app).put(url).set(auth([rol])).send(cuerpo)).status).toBe(403);
    }
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('clave mala o ausente: no llega al procedimiento', async () => {
    const mala = await request(app).put(url).set(admin).send({ ...cuerpo, password_actual: 'otra' });
    expect(mala.status).toBe(403);
    const falta = await request(app).put(url).set(admin).send({ ...cuerpo, password_actual: undefined });
    expect(falta.status).toBe(400);
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('400 con cuerpo malo (valor, fechas, motivo)', async () => {
    const campo = 'copM2' in cuerpo ? 'copM2' : 'copKwh';
    for (const mal of [{ [campo]: 0 }, { [campo]: '10' }, { desde: '01/12/2026' }, { hasta: '2026-11-01' }, { motivo: 'corto' }]) {
      const r = await request(app).put(url).set(admin).send({ ...cuerpo, ...mal });
      expect(r.status).toBe(400);
      expect(typeof r.body.error).toBe('string');
    }
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('error del procedimiento 409 → 409 con su mensaje', async () => {
    ejecutarSp.mockRejectedValue(new PlantaError(409, 'La vigencia se traslapa con otra.', null));
    const r = await request(app).put(url).set(admin).send(cuerpo);
    expect(r.status).toBe(409);
    expect(r.body.error).toBe('La vigencia se traslapa con otra.');
  });
});

describe('llamada al procedimiento', () => {
  const val = (llamada: unknown[], n: string) => (llamada[1] as [string, unknown, unknown][]).find((p) => p[0] === n)?.[2];

  it('precio: produccion.guardar_precio_producto con fuente, es_estimado 0 y planta NULL', async () => {
    const r = await request(app).put('/api/energia/precios-producto').set(admin).send({ ...PRECIO, calidad: 'primera' });
    expect(r.status).toBe(200);
    expect(r.body).toEqual({ precio_id: 9 });
    const c = ejecutarSp.mock.calls[0];
    expect(c[0]).toBe('produccion.guardar_precio_producto');
    expect([val(c, 'producto_id'), val(c, 'formato_id'), val(c, 'calidad'), val(c, 'cop_m2'), val(c, 'desde'), val(c, 'hasta')]).toEqual([3, 2, 'PRIMERA', 41500, '2026-12-01', null]);
    expect([val(c, 'fuente'), val(c, 'es_estimado'), val(c, 'planta_num'), val(c, 'motivo'), val(c, 'actor_id')]).toEqual(['Energía › Precios', 0, null, PRECIO.motivo, '1']);
  });

  it('precio «todos»: producto y formato null', async () => {
    await request(app).put('/api/energia/precios-producto').set(admin).send({ ...PRECIO, productoId: null, formatoId: null });
    const c = ejecutarSp.mock.calls[0];
    expect([val(c, 'producto_id'), val(c, 'formato_id')]).toEqual([null, null]);
  });

  it('tarifa: energia.guardar_tarifa_energia con franja UNICA por omisión', async () => {
    const r = await request(app).put('/api/energia/tarifas').set(admin).send({ ...TARIFA, hasta: '2026-12-31' });
    expect(r.status).toBe(200);
    const c = ejecutarSp.mock.calls[0];
    expect(c[0]).toBe('energia.guardar_tarifa_energia');
    expect([val(c, 'cop_kwh'), val(c, 'franja'), val(c, 'hasta'), val(c, 'fuente'), val(c, 'es_estimado'), val(c, 'motivo')]).toEqual([780.5, 'UNICA', '2026-12-31', 'Energía › Precios', 0, TARIFA.motivo]);
  });
});
