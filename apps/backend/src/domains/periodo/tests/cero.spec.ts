import { beforeEach, describe, expect, it, vi } from 'vitest';

const r = vi.hoisted(() => ({ buscarCero: vi.fn(), ultimoTrabajo: vi.fn(), trabajoEnPeriodo: vi.fn(), lugarAlCierre: vi.fn() }));
vi.mock('../periodo.repository', () => r);

import { diaColombia, leerCero } from '../periodo.service';

const AHORA = new Date('2026-12-16T15:00:00Z');
const D = (s: string) => new Date(s);
const P = { desde: '2026-09-01', hasta: '2026-10-01' };

beforeEach(() => {
  r.buscarCero.mockReset().mockResolvedValue({ equipo_num: 212, codigo: 'CERO-060' });
  r.ultimoTrabajo.mockReset().mockResolvedValue({ linea: 2, instante: D('2026-09-18T20:00:00Z') });
  r.trabajoEnPeriodo.mockReset().mockResolvedValue([{ linea: 2, instante: D('2026-09-18T20:00:00Z') }]);
  r.lugarAlCierre.mockReset().mockResolvedValue('LINEA_5');
});

describe('leerCero', () => {
  it('trabajó en una línea', async () => {
    expect(await leerCero({ cero: 'CERO-060', ...P }, AHORA)).toEqual({
      cero: 'CERO-060', ultimo: { dia: '2026-09-18', linea: 2 },
      enPeriodo: { linea: 2, lineas: [2], lugarLinea: 5, banco: null },
    });
    expect(r.lugarAlCierre).toHaveBeenCalledWith(212, D('2026-10-01T00:00:00Z'), true);
  });

  it('trabajó en dos líneas: de la más antigua a la más reciente', async () => {
    r.trabajoEnPeriodo.mockResolvedValue([
      { linea: 4, instante: D('2026-09-20T10:00:00Z') },
      { linea: 1, instante: D('2026-09-05T10:00:00Z') },
    ]);
    const x = await leerCero({ cero: 'CERO-060', ...P }, AHORA);
    expect(x.enPeriodo).toMatchObject({ linea: 4, lineas: [1, 4] });
  });

  it('retirado antes del final: trabajó pero al cierre está en un banco', async () => {
    r.lugarAlCierre.mockResolvedValue('BANCO_2');
    const x = await leerCero({ cero: 'CERO-060', ...P }, AHORA);
    expect(x.enPeriodo).toEqual({ linea: 2, lineas: [2], lugarLinea: null, banco: 'BANCO_2' });
  });

  it('nunca trabajó', async () => {
    r.ultimoTrabajo.mockResolvedValue(null);
    r.trabajoEnPeriodo.mockResolvedValue([]);
    r.lugarAlCierre.mockResolvedValue('DISPONIBLES');
    expect(await leerCero({ cero: 'CERO-060', ...P }, AHORA)).toEqual({
      cero: 'CERO-060', ultimo: null, enPeriodo: { linea: null, lineas: [], lugarLinea: null, banco: 'DISPONIBLES' },
    });
  });

  it('sin fechas: enPeriodo null y no consulta periodo ni lugar', async () => {
    const x = await leerCero({ cero: 'CERO-060' }, AHORA);
    expect(x.enPeriodo).toBeNull();
    expect(r.trabajoEnPeriodo).not.toHaveBeenCalled();
    expect(r.lugarAlCierre).not.toHaveBeenCalled();
  });

  it('hasta futuro: lugar vigente (pasado=false)', async () => {
    await leerCero({ cero: 'CERO-060', desde: '2026-12-01', hasta: '2026-12-31' }, AHORA);
    expect(r.lugarAlCierre).toHaveBeenCalledWith(212, D('2026-12-31T00:00:00Z'), false);
  });

  it.each([
    [{}], [{ cero: '' }], [{ cero: 'CERO 1; DROP' }], [{ cero: 'CERO-060', desde: '2026-09-01' }],
    [{ cero: 'CERO-060', desde: 'x', hasta: '2026-09-02' }], [{ cero: 'CERO-060', desde: '2026-10-01', hasta: '2026-09-01' }],
  ])('400 con entrada inválida %j', async (e) => {
    await expect(leerCero(e, AHORA)).rejects.toMatchObject({ status: 400 });
    expect(r.buscarCero).not.toHaveBeenCalled();
  });

  it('404 si el CERO no existe', async () => {
    r.buscarCero.mockResolvedValue(null);
    await expect(leerCero({ cero: 'CERO-999' }, AHORA)).rejects.toMatchObject({ status: 404 });
  });

  it('borde de medianoche de Colombia: el instante es el FIN de la ventana', () => {
    expect(diaColombia(D('2026-09-19T05:00:00Z'))).toBe('2026-09-18'); // ventana 23:55-00:00 -> día 18
    expect(diaColombia(D('2026-09-19T05:05:00Z'))).toBe('2026-09-19'); // ventana 00:00-00:05 -> día 19
  });
});
