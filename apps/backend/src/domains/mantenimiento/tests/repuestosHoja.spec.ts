import ExcelJS from 'exceljs';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { compararHoja, leerHojaRepuestos, leerPrecio } from '../repuestosHoja';
import type { RepuestoBase } from '../repuestosHoja';

const repo = vi.hoisted(() => ({ leerRepuestosConPrecio: vi.fn(), guardarHojaRepuestos: vi.fn() }));
vi.mock('../mantenimiento.repository', async (orig) => ({ ...(await orig<object>()), ...repo }));
import { guardarHojaRepuestos, validarHojaRepuestos } from '../mantenimiento.service';

async function hoja(filas: unknown[][]): Promise<Buffer> {
  const wb = new ExcelJS.Workbook();
  const h = wb.addWorksheet('Datos');
  for (const f of filas) h.addRow(f);
  return Buffer.from(await wb.xlsx.writeBuffer());
}
const base = (o: Record<string, [number | null, string | null]>) => new Map<string, RepuestoBase>(Object.entries(o).map(([k, [precio, desde]]) => [k, { codigo: k, precio, desde }]));

describe('leerPrecio', () => {
  it('formatos de Colombia y de Excel', () => {
    expect(leerPrecio(1500)).toBe(1500);
    expect(leerPrecio('1.234,50')).toBe(1234.5);
    expect(leerPrecio('$ 1,234.5')).toBe(1234.5);
    expect(leerPrecio('12.500')).toBe(12500);
    expect(leerPrecio('1234')).toBe(1234);
    expect(leerPrecio('abc')).toBeNull();
  });
});

describe('leerHojaRepuestos', () => {
  it('reconoce encabezados sin importar mayúsculas ni tildes y pone el código en mayúsculas', async () => {
    const l = await leerHojaRepuestos(await hoja([['Código', 'NOMBRE', 'Precio', 'Unidad', 'Genérico'], ['rod-1', 'Rodamiento', 1500, 'und', 'ROD'], [null, null, null]]));
    expect(l.faltan).toEqual([]);
    expect(l.filas).toEqual([{ fila: 2, codigo: 'ROD-1', nombre: 'Rodamiento', precio: 1500, unidad: 'UND', generico: 'ROD' }]);
  });
  it('avisa las columnas que faltan', async () => {
    const l = await leerHojaRepuestos(await hoja([['codigo', 'nombre'], ['A', 'B']]));
    expect(l.faltan).toEqual(['precio']);
  });
  it('errores por fila: precio vacío, código inválido y repetido', async () => {
    const l = await leerHojaRepuestos(await hoja([['codigo', 'nombre', 'precio'], ['A1', 'Uno', 'x'], ['B 2', 'Dos', 5], ['C3', 'Tres', 7], ['c3', 'Tres', 8]]));
    expect(l.errores.map((e) => e.fila)).toEqual([2, 3, 5]);
    expect(l.filas).toHaveLength(1);
  });
  it('archivo que no es xlsx: 400', async () => {
    await expect(leerHojaRepuestos(Buffer.from('a,b,c'))).rejects.toMatchObject({ status: 400 });
  });
});

describe('compararHoja', () => {
  const lect = { faltan: [], errores: [], filas: [
    { fila: 2, codigo: 'NUEVO', nombre: 'N', precio: 10 },
    { fila: 3, codigo: 'IGUAL', nombre: 'I', precio: 100 },
    { fila: 4, codigo: 'CAMBIA', nombre: 'C', precio: 250 },
    { fila: 5, codigo: 'SINPRECIO', nombre: 'S', precio: 5 },
    { fila: 6, codigo: 'HOY', nombre: 'H', precio: 9 },
    { fila: 7, codigo: 'NG', nombre: 'G', precio: 9, generico: 'NOEXISTE' },
  ] };
  it('separa nuevos, cambiados, iguales y errores', () => {
    const r = compararHoja(lect, base({ IGUAL: [100, '2026-01-01'], CAMBIA: [200, '2026-01-01'], SINPRECIO: [null, null], HOY: [1, '2026-12-18'] }), '2026-12-18');
    expect(r.nuevos.map((x) => x.codigo)).toEqual(['NUEVO']);
    expect(r.iguales).toBe(1);
    expect(r.cambiados).toEqual([
      { fila: 4, codigo: 'CAMBIA', nombre: 'C', precioActual: 200, precioNuevo: 250 },
      { fila: 5, codigo: 'SINPRECIO', nombre: 'S', precioActual: null, precioNuevo: 5 },
    ]);
    expect(r.errores.map((e) => e.fila)).toEqual([6, 7]);
  });
});

describe('servicio', () => {
  beforeEach(() => {
    repo.leerRepuestosConPrecio.mockReset().mockResolvedValue([{ codigo: 'A', precio: 100, desde: '2026-01-01' }, { codigo: 'GEN', precio: null, desde: null }]);
    repo.guardarHojaRepuestos.mockReset().mockResolvedValue({ creados: 1, actualizados: 1 });
  });
  it('validar no guarda', async () => {
    const r = await validarHojaRepuestos(await hoja([['codigo', 'nombre', 'precio'], ['A', 'a', 150], ['B', 'b', 20]]));
    expect(r.cambiados).toHaveLength(1);
    expect(r.nuevos).toHaveLength(1);
    expect(repo.guardarHojaRepuestos).not.toHaveBeenCalled();
  });
  it('guardar revalida y guarda con el actor', async () => {
    const r = await guardarHojaRepuestos({ nuevos: [{ fila: 3, codigo: 'B', nombre: 'b', precio: 20, generico: 'GEN' }], cambiados: [{ fila: 2, codigo: 'A', precioNuevo: 150 }] }, 'u1', '1.1.1.1');
    expect(r).toEqual({ creados: 1, actualizados: 1 });
    expect(repo.guardarHojaRepuestos).toHaveBeenCalledWith(expect.objectContaining({ actorId: 'u1', cambiados: [{ codigo: 'A', precio: 150 }] }));
  });
  it('guardar rechaza lo que el cliente manda mal', async () => {
    const malos = [
      { nuevos: [{ codigo: 'A', nombre: 'x', precio: 1 }], cambiados: [] },
      { nuevos: [{ codigo: 'b', nombre: 'x', precio: 1 }], cambiados: [] },
      { nuevos: [{ codigo: 'B', nombre: 'x', precio: -1 }], cambiados: [] },
      { nuevos: [], cambiados: [{ codigo: 'ZZ', precioNuevo: 5 }] },
      { nuevos: [], cambiados: [{ codigo: 'A', precioNuevo: 100 }] },
      { nuevos: [], cambiados: [] },
    ];
    for (const b of malos) await expect(guardarHojaRepuestos(b, 'u1', null), JSON.stringify(b)).rejects.toMatchObject({ status: 400 });
    expect(repo.guardarHojaRepuestos).not.toHaveBeenCalled();
  });
});
