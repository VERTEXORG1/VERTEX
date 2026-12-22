import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

const repo = vi.hoisted(() => ({ leerLecturasPeriodo: vi.fn(), leerHuellaLotes: vi.fn() }));
vi.mock('../vista.repository', () => repo);
import { lecturasPeriodo, vaciarLecturas } from '../lecturasMemoria';

const D = (s: string) => new Date(s);
const DESDE = D('2026-08-01T05:00:00Z'), HASTA = D('2026-09-01T05:00:00Z'), AHORA = D('2026-12-22T12:00:00Z');
const datos = (kwh: number) => ({ lineas: [{ linea: 1, kwh }], lotes: [], ceros: [] });
const pedir = (ids = [1, 2], renovar = false) => lecturasPeriodo(DESDE, HASTA, AHORA, ids, renovar);

describe('kWh y CEROS de meses terminados en memoria', () => {
  beforeEach(() => {
    vi.useFakeTimers({ now: AHORA });
    vaciarLecturas();
    vi.resetAllMocks();
    repo.leerHuellaLotes.mockResolvedValue('a');
    let n = 0;
    repo.leerLecturasPeriodo.mockImplementation(async () => datos(++n));
  });
  afterEach(() => vi.useRealTimers());

  it('mes terminado: una sola consulta, también con visitas a la vez y con los lotes en otro orden', async () => {
    expect(await Promise.all([pedir(), pedir()])).toEqual([datos(1), datos(1)]);
    expect(await pedir([2, 1])).toEqual(datos(1));
    expect(repo.leerLecturasPeriodo).toHaveBeenCalledTimes(1);
  });
  it('mes en curso: siempre de la base', async () => {
    for (let i = 0; i < 2; i++) await lecturasPeriodo(DESDE, D('2027-01-01T05:00:00Z'), AHORA, [1]);
    expect(repo.leerLecturasPeriodo).toHaveBeenCalledTimes(2);
    expect(repo.leerHuellaLotes).not.toHaveBeenCalled();
  });
  it('se recalcula si cambia un lote, si piden otros lotes y a los 10 minutos', async () => {
    await pedir();
    repo.leerHuellaLotes.mockResolvedValue('b');
    expect(await pedir()).toEqual(datos(2));
    expect(await pedir([1, 2, 3])).toEqual(datos(3));
    vi.advanceTimersByTime(9 * 60_000);
    expect(await pedir()).toEqual(datos(2));
    vi.advanceTimersByTime(60_000);
    expect(await pedir()).toEqual(datos(4));
  });
  it('un error no se guarda; al renovar con error queda lo anterior', async () => {
    repo.leerLecturasPeriodo.mockRejectedValueOnce(new Error('x'));
    await expect(pedir()).rejects.toThrow('x');
    expect(await pedir()).toEqual(datos(1));
    repo.leerLecturasPeriodo.mockRejectedValueOnce(new Error('y'));
    await expect(pedir([1, 2], true)).rejects.toThrow('y');
    expect(await pedir()).toEqual(datos(1));
    expect(await pedir([1, 2], true)).toEqual(datos(2));
    expect(await pedir()).toEqual(datos(2));
  });
});
