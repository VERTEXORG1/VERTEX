import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { codificar, comprimir, decodificar, descomprimir, huella, leer, literalSql, serializar } from '../archivo-formato';

type Fila = Record<string, unknown>;
const res = (...sets: Fila[][]) => ({ recordset: sets[0] ?? [], recordsets: sets });

const { ejecutarSp, consultar } = vi.hoisted(() => ({ ejecutarSp: vi.fn(), consultar: vi.fn() }));
vi.mock('../../admin-planta/admin-planta.db', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../../admin-planta/admin-planta.db')>()),
  ejecutarSp,
}));
vi.mock('../retencion.db', () => ({ consultar }));

import { cerrarMes, primerDia, reimportar } from '../retencion.service';

const ACTOR = '11111111-1111-1111-1111-111111111111';

describe('formato del archivo mensual', () => {
  it('codifica nulos, binarios, fechas, booleanos y texto con separadores y vuelve igual', () => {
    expect(codificar(null)).toBe('\\N');
    expect(codificar(Buffer.from([0xab, 0x01]))).toBe('\\xAB01');
    expect(codificar(new Date('2025-02-10T00:05:00Z'))).toBe('2025-02-10T00:05:00.000');
    expect(codificar(true)).toBe('1');
    const raro = 'a;b\\c\nd';
    expect(decodificar(codificar(raro))).toBe(raro);
    expect(decodificar('\\N')).toBeNull();
    expect(decodificar('\\xAB01')).toEqual({ hex: 'AB01' });
  });

  it('serializa, comprime, verifica huella y lee el mismo contenido', () => {
    const texto = serializar('2025-02-01', 1, [
      { nombre: 'LecturasInversor5min', columnas: ['instante', 'inversor_num', 'falla_bits'], filas: [{ instante: new Date('2025-02-10T00:00:00Z'), inversor_num: 3, falla_bits: null }] },
      { nombre: 'BloquesEstado', columnas: ['equipo_num', 'clase', 'inicio'], filas: [] },
    ]);
    const gz = comprimir(texto);
    expect(huella(gz)).toHaveLength(32);
    const c = leer(descomprimir(gz));
    expect(c).toMatchObject({ version: 'VX-CSV-1', mes: '2025-02-01', linea: 1 });
    expect(c.escalas).toContain('chz=0.01 Hz');
    expect(c.tablas[0].filas).toEqual([['2025-02-10T00:00:00.000', '3', null]]);
    expect(c.tablas[1].filas).toEqual([]);
  });

  it('rechaza un archivo truncado o con otra versión', () => {
    const texto = serializar('2025-02-01', null, [{ nombre: 'LecturasNodo5min', columnas: ['a'], filas: [{ a: 1 }, { a: 2 }] }]);
    expect(() => leer(texto.replace(/fin;2\n$/, ''))).toThrow(/incompleto|campos/);
    expect(() => leer(texto.replace('fin;2', 'fin;3'))).toThrow(/3 filas/);
    expect(() => leer(texto.replace('VX-CSV-1', 'VX-CSV-9'))).toThrow(/formato/);
  });

  it('literales T-SQL: comillas dobladas, binario y NULL', () => {
    expect(literalSql("O'Hara")).toBe("N'O''Hara'");
    expect(literalSql({ hex: 'AB' })).toBe('0xAB');
    expect(literalSql(null)).toBe('NULL');
  });

  it('valida el mes', () => {
    expect(primerDia('2025-02').toISOString()).toBe('2025-02-01T00:00:00.000Z');
    expect(() => primerDia('2025-13')).toThrow();
  });
});

describe('reimportar', () => {
  beforeEach(() => consultar.mockReset());

  it('no reimporta si la huella no coincide', async () => {
    const gz = comprimir(serializar('2025-02-01', 1, []));
    await expect(reimportar('VERTEX_RESTAURA_X', gz, Buffer.alloc(32))).rejects.toThrow(/huella/);
    expect(consultar).not.toHaveBeenCalled();
  });

  it('inserta en lotes en la base temporal', async () => {
    consultar.mockResolvedValue({ recordset: [], columnas: [] });
    const filas = Array.from({ length: 501 }, (_, i) => ({ instante: `2025-02-10T00:00:${i % 60}`, caja_num: 1 }));
    const gz = comprimir(serializar('2025-02-01', null, [{ nombre: 'LecturasNodo5min', columnas: ['instante', 'caja_num'], filas }]));
    const r = await reimportar('VERTEX_RESTAURA_X', gz, huella(gz));
    expect(r).toEqual({ linea: null, filas: 501 });
    expect(consultar).toHaveBeenCalledTimes(2);
    expect(consultar.mock.calls[0][0]).toMatch(/^INSERT INTO \[VERTEX_RESTAURA_X\]\.v2\.\[LecturasNodo5min\] \(\[instante\], \[caja_num\]\)/);
  });

  it('rechaza tablas que no son de detalle', async () => {
    const gz = comprimir(serializar('2025-02-01', null, [{ nombre: 'Usuarios', columnas: ['a'], filas: [{ a: 1 }] }]));
    await expect(reimportar('VERTEX_RESTAURA_X', gz, huella(gz))).rejects.toThrow(/desconocida/);
  });
});

describe('cerrarMes (flujo completo con base simulada)', () => {
  let dir: string;
  // Base simulada: una línea con 2 lecturas del inversor y 1 de nodo; la base temporal recibe los INSERT
  let temporal: Record<string, number>;

  beforeEach(async () => {
    dir = await mkdtemp(join(tmpdir(), 'vx-ret-'));
    temporal = {};
    ejecutarSp.mockReset();
    consultar.mockReset();
    consultar.mockImplementation(async (texto: string) => {
      if (texto === 'SELECT DB_NAME() AS base') return { recordset: [{ base: 'VERTEX_PRUEBA' }], columnas: ['base'] };
      if (texto.startsWith('SELECT DB_ID(')) return { recordset: [{ id: null }], columnas: ['id'] };
      if (texto.includes('CHECKSUM_AGG')) return { recordset: [{ filas: 0, suma: 0 }], columnas: ['filas', 'suma'] };
      if (texto.startsWith('SELECT DISTINCT l.numero')) return { recordset: [{ linea: 1 }], columnas: ['linea'] };
      if (texto.includes('FROM v2.LecturasInversor5min x') && texto.includes('l.numero = @linea'))
        return { recordset: [{ instante: new Date('2025-02-10T00:00:00Z'), inversor_num: 1 }, { instante: new Date('2025-02-10T00:05:00Z'), inversor_num: 1 }], columnas: ['instante', 'inversor_num'] };
      if (texto.includes('FROM v2.LecturasNodo5min x')) return { recordset: [{ instante: new Date('2025-02-10T00:00:00Z'), caja_num: 7, bssid: Buffer.from('a1b2c3d4e5f6', 'hex') }], columnas: ['instante', 'caja_num', 'bssid'] };
      const m = /^INSERT INTO \[[^\]]+\]\.v2\.\[(\w+)\][^]*VALUES\n([^]*)$/.exec(texto);
      if (m) temporal[m[1]] = (temporal[m[1]] ?? 0) + m[2].split('),\n(').length;
      return { recordset: [], columnas: [] };
    });
    let id = 0;
    ejecutarSp.mockImplementation(async (nombre: string) => {
      if (nombre === 'dbo.sp_vx_archivo_mensual_registrar_v2') return res([{ archivo_id: ++id }]);
      if (nombre === 'dbo.sp_vx_restauracion_comparar_v2') {
        const filas = Object.values(temporal).reduce((s, n) => s + n, 0);
        return res([{ concepto: 'FILAS_DATOS', clave: '', esperado: 3, obtenido: filas, diferencia: filas - 3 }]);
      }
      if (nombre === 'dbo.sp_vx_cierre_mes_archivar_v2') return res([{ estado: 'ARCHIVADO' }]);
      if (nombre === 'dbo.sp_vx_purga_ejecutar_v2') return res([{ resultado: 'OK', filas_purgadas: 3 }]);
      return res([]);
    });
  });
  afterEach(async () => rm(dir, { recursive: true, force: true }));

  it('exporta por línea y planta, copia a los 4 destinos, restaura con diferencia 0, archiva y purga', async () => {
    const r = await cerrarMes(ACTOR, '2025-02', dir);
    expect(r.archivos.map((a) => [a.linea, a.filas])).toEqual([[1, 2], [null, 1]]);
    const registros = ejecutarSp.mock.calls.filter((c) => c[0] === 'dbo.sp_vx_archivo_mensual_registrar_v2');
    expect(registros).toHaveLength(2);
    const copias = ejecutarSp.mock.calls.filter((c) => c[0] === 'dbo.sp_vx_copia_archivo_registrar_v2');
    expect(copias).toHaveLength(8);
    expect(copias.every((c) => c[1].find((p: unknown[]) => p[0] === 'huella_ok')[2] === true)).toBe(true);
    expect(r.restauracion).toMatchObject({ filas: 3, diferencias: [] });
    expect(r.archivado).toEqual({ estado: 'ARCHIVADO' });
    expect(r.purga).toMatchObject({ resultado: 'OK' });
    // la base temporal se crea y se borra
    const textos = consultar.mock.calls.map((c) => c[0] as string);
    expect(textos.some((t) => /^CREATE DATABASE \[VERTEX_RESTAURA_202502_[0-9a-f]{6}\]$/.test(t))).toBe(true);
    expect(textos.at(-1)).toMatch(/DROP DATABASE \[VERTEX_RESTAURA_202502_/);
    // la huella registrada es la del archivo en disco
    const gz = await readFile(join(dir, 'VERTEX_202502_L1_VX-CSV-1.csv.gz'));
    expect(registros[0][1].find((p: unknown[]) => p[0] === 'huella_sha256')[2]).toEqual(huella(gz));
  });

  it('con diferencias no archiva ni purga, y borra la base temporal', async () => {
    ejecutarSp.mockImplementation(async (nombre: string) => {
      if (nombre === 'dbo.sp_vx_archivo_mensual_registrar_v2') return res([{ archivo_id: 1 }]);
      if (nombre === 'dbo.sp_vx_restauracion_comparar_v2') return res([{ concepto: 'KWH_TOMA', clave: '1', esperado: 1, obtenido: 0.9, diferencia: -0.1 }]);
      return res([]);
    });
    const r = await cerrarMes(ACTOR, '2025-02', dir);
    expect(r.restauracion.diferencias).toHaveLength(1);
    expect(r.archivado).toBeNull();
    expect(ejecutarSp.mock.calls.some((c) => c[0] === 'dbo.sp_vx_cierre_mes_archivar_v2' || c[0] === 'dbo.sp_vx_purga_ejecutar_v2')).toBe(false);
    expect((consultar.mock.calls.at(-1)?.[0] as string) ?? '').toMatch(/DROP DATABASE/);
  });

  it('fuera de VERTEX_PRUEBA no exporta ni purga', async () => {
    const original = consultar.getMockImplementation()!;
    consultar.mockImplementation(async (texto: string) =>
      texto === 'SELECT DB_NAME() AS base' ? { recordset: [{ base: 'VERTEX_DEMO' }], columnas: ['base'] } : original(texto));
    await expect(cerrarMes(ACTOR, '2025-02', dir)).rejects.toThrow(/solo corre en VERTEX_PRUEBA/);
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('una suma de verificación distinta en una tabla cuenta como diferencia y no archiva', async () => {
    const original = consultar.getMockImplementation()!;
    consultar.mockImplementation(async (texto: string) =>
      texto.includes('CHECKSUM_AGG') && texto.includes('[VERTEX_RESTAURA_') && texto.includes('[BloquesEstado]')
        ? { recordset: [{ filas: 0, suma: 123 }], columnas: ['filas', 'suma'] }
        : original(texto));
    const r = await cerrarMes(ACTOR, '2025-02', dir);
    expect(r.restauracion.diferencias).toEqual([expect.objectContaining({ concepto: 'TABLA_SUMA', clave: 'BloquesEstado' })]);
    expect(r.archivado).toBeNull();
  });

  it('si la base temporal ya existe no la crea ni la borra', async () => {
    const original = consultar.getMockImplementation()!;
    consultar.mockImplementation(async (texto: string) =>
      texto.startsWith('SELECT DB_ID(') ? { recordset: [{ id: 9 }], columnas: ['id'] } : original(texto));
    await expect(cerrarMes(ACTOR, '2025-02', dir)).rejects.toThrow(/ya existe/);
    const textos = consultar.mock.calls.map((c) => c[0] as string);
    expect(textos.some((t) => /CREATE DATABASE|DROP DATABASE/.test(t))).toBe(false);
  });

  it('una copia alterada detiene la restauración y no archiva', async () => {
    const original = ejecutarSp.getMockImplementation()!;
    ejecutarSp.mockImplementation(async (nombre: string, p: unknown[][]) => {
      if (nombre === 'dbo.sp_vx_copia_archivo_registrar_v2' && p.find((x) => x[0] === 'destino')?.[2] === 'USB')
        await writeFile(join(dir, 'copias', 'USB', 'VERTEX_202502_L1_VX-CSV-1.csv.gz'), 'dañado');
      return original(nombre, p);
    });
    await expect(cerrarMes(ACTOR, '2025-02', dir)).rejects.toThrow(/no coincide/);
    expect(ejecutarSp.mock.calls.some((c) => c[0] === 'dbo.sp_vx_cierre_mes_archivar_v2')).toBe(false);
  });
});
