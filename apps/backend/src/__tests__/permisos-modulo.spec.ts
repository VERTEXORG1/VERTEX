import { beforeEach, describe, expect, it, vi } from 'vitest';

/* permisosDe real (sin base): lectura, caché de 30 s con promesa compartida, errores sin caché y vaciado */

const base = vi.hoisted(() => ({ query: vi.fn() }));
vi.mock('mssql', async (orig) => {
  const real = await orig<{ default: Record<string, unknown> }>();
  class Request {
    input() { return this; }
    query(t: string) { return base.query(t); }
  }
  return { ...real, default: { ...real.default, Request } };
});

const ID = '55555555-5555-5555-5555-555555555555';
const resultado = (cab: object, niveles: Record<string, string>, areas: Record<string, string> = { LINEAS: 'EDITAR' }) => ({
  recordsets: [
    [cab],
    Object.entries(niveles).map(([pestana, nivel]) => ({ pestana, nivel })),
    Object.entries(areas).map(([area, nivel]) => ({ area, nivel })),
  ],
});

let m: typeof import('../shared/permisos');
beforeEach(async () => {
  m = await vi.importActual<typeof import('../shared/permisos')>('../shared/permisos');
  m.vaciarCachePermisos();
  base.query.mockReset();
});

describe('permisosDe', () => {
  it('rol normal: niveles de la función de la base y verCostos; ADMINISTRACION siempre NO', async () => {
    base.query.mockResolvedValue(resultado({ activo: 1, roles: 'GERENTE', ver_costos: 1 }, { PRODUCCION: 'EDITAR', BANDEJA: 'VER', ADMINISTRACION: 'EDITAR' }));
    const p = await m.permisosDe(ID);
    expect(p).toMatchObject({ esAdmin: false, verCostos: true });
    expect(p.niveles).toMatchObject({ PRODUCCION: 'EDITAR', BANDEJA: 'VER', ENERGIA: 'NO', ADMINISTRACION: 'NO' });
    expect(p).toMatchObject({ activo: true, roles: ['GERENTE'], areas: { LINEAS: 'EDITAR', MANTENIMIENTO: 'NO' } });
  });
  it('administrador: todo EDITAR y verCostos', async () => {
    base.query.mockResolvedValue(resultado({ activo: 1, roles: 'ADMINISTRADOR', ver_costos: 0 }, {}));
    const p = await m.permisosDe(ID);
    expect(p).toMatchObject({ esAdmin: true, verCostos: true });
    expect(Object.values(p.niveles).every((n) => n === 'EDITAR')).toBe(true);
  });
  it('usuario inactivo o inexistente: todo NO, sin pesos, aunque la base devuelva niveles', async () => {
    base.query.mockResolvedValue(resultado({ activo: 0, roles: 'ADMINISTRADOR', ver_costos: 1 }, { PLANTA: 'EDITAR' }));
    const p = await m.permisosDe(ID);
    expect(p).toMatchObject({ esAdmin: false, verCostos: false });
    expect(Object.values(p.niveles).every((n) => n === 'NO')).toBe(true);
    base.query.mockResolvedValue({ recordsets: [[], []] });
    m.vaciarCachePermisos();
    expect((await m.permisosDe(ID)).verCostos).toBe(false);
  });
  it('peticiones simultáneas comparten una consulta; luego sirve de la caché; vaciar la renueva', async () => {
    base.query.mockResolvedValue(resultado({ activo: 1, roles: 'TECNICO', ver_costos: 0 }, { PLANTA: 'VER' }));
    await Promise.all([m.permisosDe(ID), m.permisosDe(ID.toUpperCase()), m.permisosDe(ID)]);
    await m.permisosDe(ID);
    expect(base.query).toHaveBeenCalledTimes(1);
    m.vaciarCachePermisos();
    await m.permisosDe(ID);
    expect(base.query).toHaveBeenCalledTimes(2);
  });
  it('la acción de cargar órdenes no vale sin el área MANTENIMIENTO', async () => {
    base.query.mockResolvedValue(resultado({ activo: 1, roles: 'TECNICO', cargar_ordenes: 1 }, {}));
    expect((await m.permisosDe(ID)).cargarOrdenes).toBe(false);
  });
  it('caduca a los 30 s', async () => {
    vi.useFakeTimers();
    try {
      base.query.mockResolvedValue(resultado({ activo: 1, roles: 'TECNICO', ver_costos: 0 }, {}));
      await m.permisosDe(ID);
      vi.advanceTimersByTime(29_000);
      await m.permisosDe(ID);
      expect(base.query).toHaveBeenCalledTimes(1);
      vi.advanceTimersByTime(2_000);
      await m.permisosDe(ID);
      expect(base.query).toHaveBeenCalledTimes(2);
    } finally {
      vi.useRealTimers();
    }
  });
  it('un fallo de la base es 503 (DbUnavailableError), no se guarda y la siguiente consulta reintenta', async () => {
    base.query.mockRejectedValueOnce(new Error('se cayó'));
    await expect(m.permisosDe(ID)).rejects.toMatchObject({ name: 'DbUnavailableError' });
    base.query.mockResolvedValue(resultado({ activo: 1, roles: 'TECNICO', ver_costos: 0 }, { PLANTA: 'VER' }));
    expect((await m.permisosDe(ID)).niveles.PLANTA).toBe('VER');
    expect(base.query).toHaveBeenCalledTimes(2);
  });
});
