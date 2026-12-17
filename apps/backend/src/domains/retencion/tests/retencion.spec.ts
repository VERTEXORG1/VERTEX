import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import sql from 'mssql';
import { convertirValor, tipoMssql } from '../carga-masiva';
import { codificar, comprimir, decodificar, descomprimir, huella, leer, literalSql, serializar } from '../archivo-formato';

type Fila = Record<string, unknown>;
const res = (...sets: Fila[][]) => ({ recordset: sets[0] ?? [], recordsets: sets });

const { ejecutarSp, consultar, cargaMasiva } = vi.hoisted(() => ({ ejecutarSp: vi.fn(), consultar: vi.fn(), cargaMasiva: vi.fn() }));
vi.mock('../../admin-planta/admin-planta.db', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../../admin-planta/admin-planta.db')>()),
  ejecutarSp,
}));
vi.mock('../retencion.db', () => ({ consultar, cargaMasiva, conLoginRetencion: (fn: () => Promise<unknown>) => fn() }));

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


const col = (name: string, tipo: string, extra: Partial<Record<string, unknown>> = {}) => ({ name, tipo, max_length: 8, precision: 0, scale: 0, is_nullable: 1, ...extra });
const COLUMNAS_SIM: Record<string, unknown[]> = {
  LecturasNodo5min: [col('instante', 'datetime2', { scale: 0 }), col('caja_num', 'smallint'), col('bssid', 'binary', { max_length: 6 })],
  LecturasInversor5min: [col('instante', 'datetime2', { scale: 0 }), col('inversor_num', 'smallint')],
};
const respuestaColumnas = (texto: string, params: unknown[][] = []) => {
  if (!texto.includes('sys.columns')) return null;
  const tabla = /\.v2\.\[(\w+)\]/.exec(String(params[0]?.[2]))?.[1] ?? '';
  return { recordset: COLUMNAS_SIM[tabla] ?? [], columnas: [] };
};

describe('reimportar', () => {
  beforeEach(() => { consultar.mockReset(); cargaMasiva.mockReset(); });

  it('no reimporta si la huella no coincide', async () => {
    const gz = comprimir(serializar('2025-02-01', 1, []));
    await expect(reimportar('VERTEX_RESTAURA_X', gz, Buffer.alloc(32))).rejects.toThrow(/huella/);
    expect(consultar).not.toHaveBeenCalled();
  });

  it('carga en lote masivo en la base temporal', async () => {
    consultar.mockImplementation(async (t: string, p: unknown[][]) => respuestaColumnas(t, p) ?? { recordset: [], columnas: [] });
    const filas = Array.from({ length: 501 }, (_, i) => ({ instante: `2025-02-10T00:00:${String(i % 60).padStart(2, '0')}`, caja_num: 1 }));
    const gz = comprimir(serializar('2025-02-01', null, [{ nombre: 'LecturasNodo5min', columnas: ['instante', 'caja_num'], filas }]));
    const r = await reimportar('VERTEX_RESTAURA_X', gz, huella(gz));
    expect(r).toEqual({ linea: null, filas: 501 });
    expect(cargaMasiva).toHaveBeenCalledTimes(1);
    const tabla = cargaMasiva.mock.calls[0][0];
    expect([tabla.database, tabla.schema, tabla.name]).toEqual(['VERTEX_RESTAURA_X', 'v2', 'LecturasNodo5min']);
    expect(tabla.create).toBe(false);
    expect(tabla.rows).toHaveLength(501);
    expect([...tabla.columns].map((c: { name: string }) => c.name)).toEqual(['instante', 'caja_num']);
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
    cargaMasiva.mockReset();
    cargaMasiva.mockImplementation(async (t: { name: string; rows: unknown[] }) => {
      const n = t.name;
      temporal[n] = (temporal[n] ?? 0) + t.rows.length;
    });
    consultar.mockImplementation(async (texto: string, params: unknown[][]) => {
      const rc = respuestaColumnas(texto, params);
      if (rc) return rc;
      if (texto === 'SELECT DB_NAME() AS base') return { recordset: [{ base: 'VERTEX_PRUEBA' }], columnas: ['base'] };
      if (texto.startsWith('SELECT DB_ID(')) return { recordset: [{ id: null }], columnas: ['id'] };
      if (texto.includes('CHECKSUM_AGG')) return { recordset: [{ filas: 0, suma: 0 }], columnas: ['filas', 'suma'] };
      if (texto.startsWith('SELECT DISTINCT l.numero')) return { recordset: [{ linea: 1 }], columnas: ['linea'] };
      if (texto.includes('FROM v2.LecturasInversor5min x') && texto.includes('l.numero = @linea'))
        return { recordset: [{ instante: new Date('2025-02-10T00:00:00Z'), inversor_num: 1 }, { instante: new Date('2025-02-10T00:05:00Z'), inversor_num: 1 }], columnas: ['instante', 'inversor_num'] };
      if (texto.includes('FROM v2.LecturasNodo5min x')) return { recordset: [{ instante: new Date('2025-02-10T00:00:00Z'), caja_num: 7, bssid: Buffer.from('a1b2c3d4e5f6', 'hex') }], columnas: ['instante', 'caja_num', 'bssid'] };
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
      return res([]);
    });
    const original = consultar.getMockImplementation()!;
    consultar.mockImplementation(async (texto: string, ...resto: unknown[]) =>
      texto.includes('sp_vx_restauracion_comparar_v2')
        ? { recordset: [{ concepto: 'KWH_TOMA', clave: '1', esperado: 1, obtenido: 0.9, diferencia: -0.1 }], columnas: [] }
        : original(texto, ...resto),
    );
    const r = await cerrarMes(ACTOR, '2025-02', dir);
    expect(r.restauracion.diferencias).toHaveLength(1);
    expect(r.archivado).toBeNull();
    expect(ejecutarSp.mock.calls.some((c) => c[0] === 'dbo.sp_vx_cierre_mes_archivar_v2' || c[0] === 'dbo.sp_vx_purga_ejecutar_v2')).toBe(false);
    expect((consultar.mock.calls.at(-1)?.[0] as string) ?? '').toMatch(/DROP DATABASE/);
  });

  it('fuera de VERTEX_PRUEBA no exporta ni purga', async () => {
    const original = consultar.getMockImplementation()!;
    consultar.mockImplementation(async (texto: string, ...resto: unknown[]) =>
      texto === 'SELECT DB_NAME() AS base' ? { recordset: [{ base: 'VERTEX_DEMO' }], columnas: ['base'] } : original(texto, ...resto));
    await expect(cerrarMes(ACTOR, '2025-02', dir)).rejects.toThrow(/solo corre en VERTEX_PRUEBA/);
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('una suma de verificación distinta en una tabla cuenta como diferencia y no archiva', async () => {
    const original = consultar.getMockImplementation()!;
    consultar.mockImplementation(async (texto: string, ...resto: unknown[]) =>
      texto.includes('CHECKSUM_AGG') && texto.includes('[VERTEX_RESTAURA_') && texto.includes('[BloquesEstado]')
        ? { recordset: [{ filas: 0, suma: 123 }], columnas: ['filas', 'suma'] }
        : original(texto, ...resto));
    const r = await cerrarMes(ACTOR, '2025-02', dir);
    expect(r.restauracion.diferencias).toEqual([expect.objectContaining({ concepto: 'TABLA_SUMA', clave: 'BloquesEstado' })]);
    expect(r.archivado).toBeNull();
  });

  it('si la base temporal ya existe no la crea ni la borra', async () => {
    const original = consultar.getMockImplementation()!;
    consultar.mockImplementation(async (texto: string, ...resto: unknown[]) =>
      texto.startsWith('SELECT DB_ID(') ? { recordset: [{ id: 9 }], columnas: ['id'] } : original(texto, ...resto));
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

describe('carga masiva: conversión por tipo', () => {
  const c = (tipo: string, extra: Record<string, unknown> = {}) => ({ name: 'x', tipo, max_length: 8, precision: 0, scale: 0, is_nullable: 1, ...extra });

  it('decimal conserva el valor y rechaza lo que cambiaría', () => {
    expect(convertirValor('12.3', c('decimal', { precision: 12, scale: 1 }))).toBe(12.3);
    expect(convertirValor('-0.5', c('decimal', { precision: 12, scale: 1 }))).toBe(-0.5);
    expect(() => convertirValor('12.34', c('decimal', { precision: 12, scale: 1 }))).toThrow(/no convertible/);
    expect(() => convertirValor('1234567890123456', c('decimal', { precision: 18, scale: 0 }))).toThrow();
  });
  it('datetime2 llega como Date UTC sin corrimiento', () => {
    const d = convertirValor('2026-07-01T05:10:00.000', c('datetime2', { scale: 3 })) as Date;
    expect(d.toISOString()).toBe('2026-07-01T05:10:00.000Z');
    expect(convertirValor('2026-07-01T05:10:00.125', c('datetime2', { scale: 3 }))).toEqual(new Date('2026-07-01T05:10:00.125Z'));
    expect(() => convertirValor('2026-07-01 05:10', c('datetime2', { scale: 0 }))).toThrow();
    expect(() => convertirValor('2026-07-01T05:10:00.000', c('datetime2', { scale: 7 }))).toThrow(/milisegundos/);
  });
  it('NULL solo en columnas que lo admiten', () => {
    expect(convertirValor(null, c('smallint'))).toBeNull();
    expect(() => convertirValor(null, c('smallint', { is_nullable: 0 }))).toThrow(/NULL/);
  });
  it('bit, enteros, binarios y texto', () => {
    expect(convertirValor('1', c('bit'))).toBe(true);
    expect(convertirValor('0', c('bit'))).toBe(false);
    expect(() => convertirValor('2', c('bit'))).toThrow();
    expect(convertirValor('-32768', c('smallint'))).toBe(-32768);
    expect(() => convertirValor('1.5', c('int'))).toThrow();
    expect(convertirValor({ hex: 'A1B2' }, c('binary', { max_length: 2 }))).toEqual(Buffer.from([0xa1, 0xb2]));
    expect(() => convertirValor({ hex: 'A1B2' }, c('int'))).toThrow();
    expect(convertirValor("O'Hara;x", c('varchar'))).toBe("O'Hara;x");
  });
  it('tipos de mssql exactos y tipo desconocido falla', () => {
    expect(tipoMssql(c('datetime2', { scale: 3 }))).toEqual(sql.DateTime2(3));
    expect(tipoMssql(c('decimal', { precision: 12, scale: 4 }))).toEqual(sql.Decimal(12, 4));
    expect(tipoMssql(c('nvarchar', { max_length: 400 }))).toEqual(sql.NVarChar(200));
    expect(tipoMssql(c('varchar', { max_length: -1 }))).toEqual(sql.VarChar(sql.MAX));
    expect(() => tipoMssql(c('xml'))).toThrow(/sin conversión/);
  });
});
