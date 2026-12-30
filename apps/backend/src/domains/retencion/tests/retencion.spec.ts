import { copyFile, mkdtemp, readdir, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { gunzipSync, gzipSync } from 'node:zlib';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import sql from 'mssql';
import { convertirValor, tipoMssql } from '../carga-masiva';
import { codificar, decodificar, huella, leer, partirLineas, serializar } from '../archivo-formato';

type Fila = Record<string, unknown>;
const res = (...sets: Fila[][]) => ({ recordset: sets[0] ?? [], recordsets: sets });

const { ejecutarSp, consultar, cargaMasiva } = vi.hoisted(() => ({ ejecutarSp: vi.fn(), consultar: vi.fn(), cargaMasiva: vi.fn() }));
vi.mock('../../admin-planta/admin-planta.db', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../../admin-planta/admin-planta.db')>()),
  ejecutarSp,
}));
vi.mock('../retencion.db', () => ({ consultar, cargaMasiva, conLoginRetencion: (fn: () => Promise<unknown>) => fn() }));

import { exportarLinea, exportarMes, primerDia, reimportar, restaurarYComparar } from '../retencion.service';

const comprimir = (texto: string) => gzipSync(Buffer.from(texto, 'utf8'), { level: 9 });
const descomprimir = (datos: Buffer) => gunzipSync(datos).toString('utf8');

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
      { nombre: 'LecturasInversor5Min', columnas: ['instante', 'inversor_num', 'falla_bits'], filas: [{ instante: new Date('2025-02-10T00:00:00Z'), inversor_num: 3, falla_bits: null }] },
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
    const texto = serializar('2025-02-01', null, [{ nombre: 'LecturasNodo5Min', columnas: ['a'], filas: [{ a: 1 }, { a: 2 }] }]);
    expect(() => leer(texto.replace(/fin;2\n$/, ''))).toThrow(/incompleto|campos/);
    expect(() => leer(texto.replace('fin;2', 'fin;3'))).toThrow(/3 filas/);
    expect(() => leer(texto.replace('VX-CSV-1', 'VX-CSV-9'))).toThrow(/formato/);
  });

  it('valida el mes', () => {
    expect(primerDia('2025-02').toISOString()).toBe('2025-02-01T00:00:00.000Z');
    expect(() => primerDia('2025-13')).toThrow();
  });
});


const col = (name: string, tipo: string, extra: Partial<Record<string, unknown>> = {}) => ({ name, tipo, max_length: 8, precision: 0, scale: 0, is_nullable: 1, ...extra });
const COLUMNAS_SIM: Record<string, unknown[]> = {
  LecturasNodo5Min: [col('instante', 'datetime2', { scale: 0 }), col('caja_num', 'smallint'), col('bssid', 'binary', { max_length: 6 })],
  LecturasInversor5Min: [col('instante', 'datetime2', { scale: 0 }), col('inversor_num', 'smallint')],
};
const respuestaColumnas = (texto: string, params: unknown[][] = []) => {
  if (!texto.includes('sys.columns')) return null;
  const tabla = /\.(?:red|planta)\.\[(\w+)\]/.exec(String(params[0]?.[2]))?.[1] ?? '';
  return { recordset: COLUMNAS_SIM[tabla] ?? [], columnas: [] };
};

describe('reimportar', () => {
  let dir: string;
  beforeEach(async () => {
    consultar.mockReset();
    cargaMasiva.mockReset();
    dir = await mkdtemp(join(tmpdir(), 'vx-rei-'));
  });
  afterEach(async () => rm(dir, { recursive: true, force: true }));
  const enDisco = async (datos: Buffer) => {
    const ruta = join(dir, 'a.csv.gz');
    await writeFile(ruta, datos);
    return ruta;
  };
  const conColumnas = () => consultar.mockImplementation(async (t: string, p: unknown[][]) => respuestaColumnas(t, p) ?? { recordset: [], columnas: [] });
  const nodos = (n: number) => Array.from({ length: n }, (_, i) => ({ instante: `2025-02-10T00:00:${String(i % 60).padStart(2, '0')}`, caja_num: 1 }));
  const archivoNodos = (n: number) => serializar('2025-02-01', null, [{ nombre: 'LecturasNodo5Min', columnas: ['instante', 'caja_num'], filas: nodos(n) }]);

  it('no reimporta si la huella no coincide', async () => {
    const gz = comprimir(serializar('2025-02-01', 1, []));
    await expect(reimportar('VERTEX_RESTAURA_X', await enDisco(gz), Buffer.alloc(32))).rejects.toThrow(/huella/);
    expect(consultar).not.toHaveBeenCalled();
  });

  it('carga en lote masivo en la base temporal', async () => {
    consultar.mockImplementation(async (t: string, p: unknown[][]) => respuestaColumnas(t, p) ?? { recordset: [], columnas: [] });
    const filas = Array.from({ length: 501 }, (_, i) => ({ instante: `2025-02-10T00:00:${String(i % 60).padStart(2, '0')}`, caja_num: 1 }));
    const gz = comprimir(serializar('2025-02-01', null, [{ nombre: 'LecturasNodo5Min', columnas: ['instante', 'caja_num'], filas }]));
    const r = await reimportar('VERTEX_RESTAURA_X', await enDisco(gz), huella(gz));
    expect(r).toEqual({ linea: null, filas: 501 });
    expect(cargaMasiva).toHaveBeenCalledTimes(1);
    const tabla = cargaMasiva.mock.calls[0][0];
    expect([tabla.database, tabla.schema, tabla.name]).toEqual(['VERTEX_RESTAURA_X', 'red', 'LecturasNodo5Min']);
    expect(tabla.create).toBe(false);
    expect(tabla.rows).toHaveLength(501);
    expect([...tabla.columns].map((c: { name: string }) => c.name)).toEqual(['instante', 'caja_num']);
  });

  it('rechaza tablas que no son de detalle', async () => {
    const gz = comprimir(serializar('2025-02-01', null, [{ nombre: 'Usuarios', columnas: ['a'], filas: [{ a: 1 }] }]));
    await expect(reimportar('VERTEX_RESTAURA_X', await enDisco(gz), huella(gz))).rejects.toThrow(/desconocida/);
  });

  it('con la huella alterada no carga nada, aunque el archivo sea válido', async () => {
    conColumnas();
    const gz = comprimir(archivoNodos(10));
    const otra = huella(comprimir(archivoNodos(11)));
    await expect(reimportar('VERTEX_RESTAURA_X', await enDisco(gz), otra)).rejects.toThrow(/huella/);
    expect(consultar).not.toHaveBeenCalled();
    expect(cargaMasiva).not.toHaveBeenCalled();
  });

  it('rechaza un archivo truncado sin «fin» y uno con el total cambiado', async () => {
    conColumnas();
    for (const [texto, error] of [[archivoNodos(3).replace(/fin;3\n$/, ''), /incompleto/], [archivoNodos(3).replace('fin;3', 'fin;4'), /4 filas/]] as const) {
      const gz = comprimir(texto);
      await expect(reimportar('VERTEX_RESTAURA_X', await enDisco(gz), huella(gz))).rejects.toThrow(error);
    }
  });

  it('carga más de 5.000 filas en lotes de 5.000', async () => {
    conColumnas();
    const gz = comprimir(archivoNodos(12_001));
    const r = await reimportar('VERTEX_RESTAURA_X', await enDisco(gz), huella(gz));
    expect(r.filas).toBe(12_001);
    expect(cargaMasiva.mock.calls.map((x) => x[0].rows.length)).toEqual([5000, 5000, 2001]);
  });

  it('separa solo por «\\n» y no corta caracteres partidos entre trozos', async () => {
    const texto = 'año;ñandú\r\u2028 €\n😀 fin\nsin salto';
    const bytes = Buffer.from(texto, 'utf8');
    for (const paso of [1, 2, 3, 5]) {
      const trozos = Array.from({ length: Math.ceil(bytes.length / paso) }, (_, i) => bytes.subarray(i * paso, (i + 1) * paso));
      const lineas: string[] = [];
      for await (const grupo of partirLineas(trozos)) lineas.push(...grupo);
      expect(lineas, `trozos de ${paso}`).toEqual(texto.split('\n'));
    }
  });
});

const DATOS_BASE = (): Record<string, Fila[]> => ({
  LecturasInversor5Min: [{ instante: new Date('2025-02-10T00:00:00Z'), inversor_num: 1 }, { instante: new Date('2025-02-10T00:05:00Z'), inversor_num: 1 }],
  LecturasNodo5Min: [{ instante: new Date('2025-02-10T00:00:00Z'), caja_num: 7, bssid: Buffer.from('a1b2c3d4e5f6', 'hex') }],
  BloquesEstado: [],
});
const COLUMNAS_BASE: Record<string, string[]> = {
  LecturasInversor5Min: ['instante', 'inversor_num'],
  LecturasNodo5Min: ['instante', 'caja_num', 'bssid'],
  BloquesEstado: ['inicio'],
};
/** Conteo o filas de una tabla de detalle en [@mes, @sig); el inversor solo tiene datos en la línea 1 */
function responderDetalle(texto: string, params: unknown[][], datos: Record<string, Fila[]>, columnas = COLUMNAS_BASE) {
  const tabla = /FROM (?:red|planta)\.(\w+) x/.exec(texto)?.[1];
  if (!tabla) return { recordset: [], columnas: [] };
  const [desde, hasta] = [params[0][2] as Date, params[1][2] as Date];
  const filas = texto.includes('l.numero IS NULL') ? [] : datos[tabla].filter((f) => {
    const t = (f.instante ?? f.inicio) as Date;
    return t >= desde && t < hasta;
  });
  if (texto.startsWith('SELECT COUNT_BIG(*)')) return { recordset: [{ filas: String(filas.length) }], columnas: ['filas'] };
  return { recordset: filas, columnas: columnas[tabla] };
}

describe('exportar y restaurar (con base simulada)', () => {
  let datos: Record<string, Fila[]>;
  let dir: string;
  // Base simulada: una línea con 2 lecturas del inversor y 1 de nodo; la base temporal recibe los INSERT
  let temporal: Record<string, number>;

  beforeEach(async () => {
    dir = await mkdtemp(join(tmpdir(), 'vx-ret-'));
    temporal = {};
    datos = DATOS_BASE();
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
      if (texto.startsWith('SELECT DB_ID(')) return { recordset: [{ id: null }], columnas: ['id'] };
      if (texto.includes('CHECKSUM_AGG')) return { recordset: [{ filas: 0, suma: 0 }], columnas: ['filas', 'suma'] };
      if (texto.startsWith('SELECT DISTINCT l.numero')) return { recordset: [{ linea: 1 }], columnas: ['linea'] };
      return responderDetalle(texto, params, datos);
    });
    let id = 0;
    ejecutarSp.mockImplementation(async (nombre: string) => {
      if (nombre === 'retencion.registrar_archivo_mensual') return res([{ archivo_id: ++id }]);
      return res([]);
    });
  });
  afterEach(async () => rm(dir, { recursive: true, force: true }));

  const comparar = async () => {
    const archivos = await exportarMes(ACTOR, '2025-02', dir);
    return { archivos, r: await restaurarYComparar('2025-02', archivos) };
  };

  it('exporta por línea y planta, restaura con diferencia 0 y borra la base temporal', async () => {
    const { archivos, r } = await comparar();
    expect(archivos.map((a) => [a.linea, a.filas])).toEqual([[1, 2], [null, 1]]);
    const registros = ejecutarSp.mock.calls.filter((c) => c[0] === 'retencion.registrar_archivo_mensual');
    expect(registros).toHaveLength(2);
    expect(r).toMatchObject({ filas: 3, diferencias: [] });
    const textos = consultar.mock.calls.map((c) => c[0] as string);
    expect(textos.some((t) => /^CREATE DATABASE \[VERTEX_RESTAURA_202502_[0-9a-f]{6}\]$/.test(t))).toBe(true);
    expect(textos.at(-1)).toMatch(/DROP DATABASE \[VERTEX_RESTAURA_202502_/);
    // la huella registrada es la del archivo en disco
    const gz = await readFile(join(dir, 'VERTEX_202502_L1_VX-CSV-1.csv.gz'));
    expect(registros[0][1].find((p: unknown[]) => p[0] === 'huella_sha256')[2]).toEqual(huella(gz));
  });

  it('informa las diferencias del procedimiento y borra la base temporal', async () => {
    const original = consultar.getMockImplementation()!;
    consultar.mockImplementation(async (texto: string, ...resto: unknown[]) =>
      texto.includes('retencion.comparar_restauracion')
        ? { recordset: [{ concepto: 'KWH_PUNTO', clave: '1', esperado: 1, obtenido: 0.9, diferencia: -0.1 }], columnas: [] }
        : original(texto, ...resto),
    );
    expect((await comparar()).r.diferencias).toHaveLength(1);
    expect((consultar.mock.calls.at(-1)?.[0] as string) ?? '').toMatch(/DROP DATABASE/);
  });

  it('una suma de verificación distinta en una tabla cuenta como diferencia', async () => {
    const original = consultar.getMockImplementation()!;
    consultar.mockImplementation(async (texto: string, ...resto: unknown[]) =>
      texto.includes('CHECKSUM_AGG') && texto.includes('[VERTEX_RESTAURA_') && texto.includes('[BloquesEstado]')
        ? { recordset: [{ filas: 0, suma: 123 }], columnas: ['filas', 'suma'] }
        : original(texto, ...resto));
    expect((await comparar()).r.diferencias).toEqual([expect.objectContaining({ concepto: 'TABLA_SUMA', clave: 'BloquesEstado' })]);
  });

  it('si la base temporal ya existe no la crea ni la borra', async () => {
    const original = consultar.getMockImplementation()!;
    consultar.mockImplementation(async (texto: string, ...resto: unknown[]) =>
      texto.startsWith('SELECT DB_ID(') ? { recordset: [{ id: 9 }], columnas: ['id'] } : original(texto, ...resto));
    await expect(comparar()).rejects.toThrow(/ya existe/);
    const textos = consultar.mock.calls.map((c) => c[0] as string);
    expect(textos.some((t) => /CREATE DATABASE|DROP DATABASE/.test(t))).toBe(false);
  });

  it('el archivo descomprimido es igual byte a byte al serializado y vuelve con los mismos valores', async () => {
    const raro = 'a;b\\c\\N\nd\re — año ñ 😀'.repeat(7);
    const filas: Fila[] = Array.from({ length: 6000 }, (_, i) => ({
      instante: new Date(Date.UTC(2025, 1, 1 + (i % 28), 0, 0, Math.floor(i / 28) % 60)),
      caja_num: i % 3 === 0 ? null : 7,
      bssid: Buffer.from('a1b2c3d4e5f6', 'hex'),
      nota: `${i} ${raro}`,
    })).sort((a, b) => a.instante.getTime() - b.instante.getTime());
    datos.LecturasNodo5Min = filas;
    const columnas = { ...COLUMNAS_BASE, LecturasNodo5Min: ['instante', 'caja_num', 'bssid', 'nota'] };
    const sim = [...COLUMNAS_SIM.LecturasNodo5Min];
    COLUMNAS_SIM.LecturasNodo5Min = [...sim, col('nota', 'nvarchar', { max_length: -1 })];
    try {
      consultar.mockImplementation(async (t: string, p: unknown[][]) => respuestaColumnas(t, p) ?? responderDetalle(t, p, datos, columnas));
      const a = await exportarLinea('2025-02', null, dir);
      const gz = await readFile(a.ruta);
      expect(a).toMatchObject({ filas: 6000, tamano: gz.length, huella: huella(gz), tablas: ['LecturasNodo5Min'] });
      expect(gunzipSync(gz).equals(Buffer.from(serializar('2025-02-01', null, [
        { nombre: 'LecturasInversor5Min', columnas: columnas.LecturasInversor5Min, filas: [] },
        { nombre: 'LecturasNodo5Min', columnas: columnas.LecturasNodo5Min, filas },
        { nombre: 'BloquesEstado', columnas: columnas.BloquesEstado, filas: [] },
      ]), 'utf8'))).toBe(true);
      expect(await readdir(dir)).toEqual([a.nombre]);
      expect(await reimportar('VERTEX_RESTAURA_X', a.ruta, a.huella)).toEqual({ linea: null, filas: 6000 });
      const cargadas = cargaMasiva.mock.calls.flatMap((x) => [...x[0].rows] as unknown[][]);
      expect(cargadas).toEqual(filas.map((f) => [f.instante, f.caja_num, f.bssid, f.nota]));
    } finally {
      COLUMNAS_SIM.LecturasNodo5Min = sim;
    }
  });

  it('si las filas escritas no coinciden con el conteo falla sin dejar archivo ni temporal', async () => {
    const original = consultar.getMockImplementation()!;
    consultar.mockImplementation(async (texto: string, ...resto: unknown[]) =>
      texto.startsWith('SELECT COUNT_BIG(*) AS filas FROM red.LecturasInversor5Min')
        ? { recordset: [{ filas: '3' }], columnas: ['filas'] }
        : original(texto, ...resto));
    await expect(exportarLinea('2025-02', 1, dir)).rejects.toThrow(/contaron 3 filas y se escribieron 2/);
    expect(await readdir(dir)).toEqual([]);
  });

  it('una línea sin filas se escribe; la planta sin filas no, y devuelve filas 0', async () => {
    datos = { LecturasInversor5Min: [], LecturasNodo5Min: [], BloquesEstado: [] };
    const l = await exportarLinea('2025-02', 1, dir);
    const p = await exportarLinea('2025-02', null, dir);
    expect([l.filas, p.filas, p.tablas]).toEqual([0, 0, []]);
    expect(await readdir(dir)).toEqual([l.nombre]);
    expect(descomprimir(await readFile(l.ruta))).toBe(serializar('2025-02-01', 1, [{ nombre: 'LecturasInversor5Min', columnas: ['instante', 'inversor_num'], filas: [] }]));
  });

  it('una copia alterada detiene la restauración', async () => {
    const [a] = await exportarMes(ACTOR, '2025-02', dir);
    const buena = join(dir, 'buena.gz'), mala = join(dir, 'mala.gz');
    await copyFile(a.ruta, buena);
    await writeFile(mala, 'dañado');
    await expect(restaurarYComparar('2025-02', [{ ...a, copias: [buena, mala] }])).rejects.toThrow(/no coincide/);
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
