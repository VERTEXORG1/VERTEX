import { createHash } from 'node:crypto';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { ArchivoCierre, CierreMes } from '../../admin-espacio/admin-espacio.service';
import { estadoCierre, iniciarCierre, listarCierresPantalla, obtenerCierre } from '../cierre.service';

const m = vi.hoisted(() => ({
  ejecutarSp: vi.fn(),
  listarCierres: vi.fn(),
  compilarMes: vi.fn(),
  consultar: vi.fn(),
  exportarMes: vi.fn(),
  restaurarYComparar: vi.fn(),
  archivarMes: vi.fn(),
  purgarMes: vi.fn(),
  copiarADrive: vi.fn(),
}));
vi.mock('../../admin-planta/admin-planta.db', async (o) => ({ ...(await o<typeof import('../../admin-planta/admin-planta.db')>()), ejecutarSp: m.ejecutarSp }));
vi.mock('../../admin-espacio/admin-espacio.service', async (o) => ({
  ...(await o<typeof import('../../admin-espacio/admin-espacio.service')>()),
  listarCierres: m.listarCierres,
  compilarMes: m.compilarMes,
}));
vi.mock('../retencion.db', async (o) => ({ ...(await o<typeof import('../retencion.db')>()), consultar: m.consultar }));
vi.mock('../retencion.service', async (o) => ({
  ...(await o<typeof import('../retencion.service')>()),
  exportarMes: m.exportarMes,
  restaurarYComparar: m.restaurarYComparar,
  archivarMes: m.archivarMes,
  purgarMes: m.purgarMes,
}));
vi.mock('../drive', () => ({ copiarADrive: m.copiarADrive }));

const ACTOR = '11111111-1111-1111-1111-111111111111';
const DATOS = Buffer.from('datos');
const HUELLA = createHash('sha256').update(DATOS).digest();
const FECHA = '2026-09-01T00:00:00.000Z';
let dir = '';
let base: CierreMes[] = [];

const archivo = (mes: string, id: number, drive = false): ArchivoCierre => ({
  archivoId: id,
  linea: 1,
  lineaCodigo: 'L1',
  tipo: 'DATOS_5MIN',
  nombreArchivo: `VERTEX_${mes.replace('-', '')}_L1.csv.gz`,
  huellaHex: HUELLA.toString('hex'),
  tamanoBytes: DATOS.length,
  filas: 1,
  generadoEn: FECHA,
  copiasRequeridas: 4,
  copiasVerificadas: drive ? 1 : 0,
  destinosFaltantes: [],
  copias: drive ? [{ destino: 'DRIVE', copiadoEn: FECHA, verificadoEn: FECHA, huellaOk: true, referencia: null, nota: null }] : [],
});
const compilado = (mes: string, archivos: ArchivoCierre[] = []): CierreMes => ({ mes, estado: 'COMPILADO', archivadoEn: null, compiladoEn: FECHA, restauracionOk: false, filasDetalle: 1, archivos });
const enDisco = (a: ArchivoCierre) => writeFile(join(dir, a.nombreArchivo), DATOS);
const json = (mes: string) => join(dir, `VERTEX_${mes.replace('-', '')}_restauracion.json`);
const guardarJson = (mes: string, huella = HUELLA.toString('hex')) =>
  writeFile(json(mes), JSON.stringify({ mes, fecha: FECHA, archivos: [{ nombre: `VERTEX_${mes.replace('-', '')}_L1.csv.gz`, huella }] }));
/** Mes con archivo en disco, copia en Drive y restauración vigente */
async function mesCerrado(mes: string, id: number) {
  const a = archivo(mes, id, true);
  await enDisco(a);
  await guardarJson(mes);
  return compilado(mes, [a]);
}
const fila = async (mes: string) => (await listarCierresPantalla()).find((x) => x.mes === mes)!;
const hechos = async (mes: string) => Object.values((await fila(mes)).pasos).map((p) => p.hecho);
const terminar = (mes: string) => vi.waitFor(() => expect(estadoCierre(mes).estado).not.toBe('EN_CURSO'));
function pendiente() {
  let soltar!: () => void;
  const promesa = new Promise<void>((r) => (soltar = r));
  return { promesa, soltar };
}

beforeEach(async () => {
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(new Date('2026-12-15T12:00:00Z'));
  dir = await mkdtemp(join(tmpdir(), 'vertex-cierres-'));
  vi.stubEnv('RETENCION_DIR', dir);
  base = [];
  for (const f of Object.values(m)) f.mockReset();
  m.consultar.mockResolvedValue({ recordset: [{ desde: new Date('2026-07-01T00:00:00Z'), hasta: new Date('2026-12-14T00:00:00Z') }] });
  m.listarCierres.mockImplementation(async () => structuredClone(base));
  m.compilarMes.mockImplementation(async (mes: string) => void base.push(compilado(mes)));
  m.exportarMes.mockImplementation(async (_a: string, mes: string) => {
    const a = archivo(mes, 1);
    await enDisco(a);
    base.find((c) => c.mes === mes)!.archivos = [a];
    return [{ archivoId: 1, nombre: a.nombreArchivo, ruta: join(dir, a.nombreArchivo), huella: HUELLA }];
  });
  m.copiarADrive.mockResolvedValue({ destino: 'DRIVE', huellaOk: true });
  m.restaurarYComparar.mockResolvedValue({ diferencias: [] });
  m.archivarMes.mockResolvedValue(null);
});

afterEach(async () => {
  vi.useRealTimers();
  vi.unstubAllEnvs();
  await rm(dir, { recursive: true, force: true });
});

describe('pantalla de cierres mensuales', () => {
  it('lista todos los meses con datos, el más reciente primero; sin compilar no hay nada hecho', async () => {
    const filas = await listarCierresPantalla();
    expect(filas.map((f) => f.mes)).toEqual(['2026-12', '2026-11', '2026-10', '2026-09', '2026-08', '2026-07']);
    expect(filas[5]).toMatchObject({ estado: 'SIN_COMPILAR', compilado: false, archivos: [], filasDetalle: null, restauracionOk: false, puedeCerrar: true, motivo: null, enCurso: null });
    expect(await hechos('2026-07')).toEqual([false, false, false, false]);
    expect(filas[0]).toMatchObject({ puedeCerrar: false, motivo: 'Mes sin terminar' });
  });

  it('base copiada sin archivos en disco: solo compilar hecho y archivos []', async () => {
    base = [compilado('2026-07', [archivo('2026-07', 1, true)])];
    expect(await hechos('2026-07')).toEqual([true, false, false, false]);
    expect((await fila('2026-07')).archivos).toEqual([]);
    expect((await obtenerCierre('2026-07')).archivos).toHaveLength(1);
  });

  it('orden: agosto espera a julio; los correos sin hacer no bloquean', async () => {
    expect((await fila('2026-08')).motivo).toBe('Primero julio');
    await expect(iniciarCierre(ACTOR, '2026-08')).rejects.toMatchObject({ status: 409, message: 'Primero julio' });
    base = [await mesCerrado('2026-07', 1)];
    expect(await hechos('2026-07')).toEqual([true, true, true, true]);
    expect(await fila('2026-07')).toMatchObject({ puedeCerrar: false, motivo: 'Mes cerrado' });
    expect((await fila('2026-08')).puedeCerrar).toBe(true);
    expect((await fila('2026-09')).motivo).toBe('Primero agosto');
  });

  it('mes archivado, mes sin terminar y mes sin datos', async () => {
    base = [{ ...compilado('2026-07', [archivo('2026-07', 1, true)]), estado: 'ARCHIVADO', archivadoEn: FECHA }];
    expect(await hechos('2026-07')).toEqual([true, true, true, true]);
    expect((await fila('2026-07')).motivo).toBe('Mes archivado');
    await expect(iniciarCierre(ACTOR, '2026-12')).rejects.toMatchObject({ status: 409, message: 'Mes sin terminar' });
    await expect(iniciarCierre(ACTOR, '2025-01')).rejects.toMatchObject({ status: 404 });
  });

  it('restauración: JSON válido, ilegible o de otra huella', async () => {
    base = [compilado('2026-07', [archivo('2026-07', 1)])];
    await guardarJson('2026-07');
    expect((await fila('2026-07')).pasos.restauracion).toEqual({ hecho: true, fecha: FECHA });
    await writeFile(json('2026-07'), '{roto');
    expect((await fila('2026-07')).pasos.restauracion).toEqual({ hecho: false, fecha: null });
    await guardarJson('2026-07', 'ab'.repeat(32));
    expect((await fila('2026-07')).pasos.restauracion.hecho).toBe(false);
  });

  it('cierre completo: compila, los pasos vuelven uno a uno y queda la restauración guardada; nunca purga', async () => {
    const compilar = pendiente();
    const restaurar = pendiente();
    m.compilarMes.mockImplementation(async (mes: string) => {
      await compilar.promesa;
      base.push(compilado(mes));
    });
    m.restaurarYComparar.mockImplementation(async () => {
      await restaurar.promesa;
      return { diferencias: [] };
    });
    await iniciarCierre(ACTOR, '2026-07');
    expect(estadoCierre('2026-07').paso).toBe('COMPILAR');
    expect(await fila('2026-07')).toMatchObject({ enCurso: 'COMPILAR', puedeCerrar: false, motivo: 'Cierre en curso' });
    expect((await fila('2026-08')).motivo).toBe('Cierre en curso');
    expect(await hechos('2026-07')).toEqual([false, false, false, false]);
    compilar.soltar();
    await vi.waitFor(() => expect(estadoCierre('2026-07').paso).toBe('RESTAURAR'));
    expect(await hechos('2026-07')).toEqual([true, true, true, false]);
    restaurar.soltar();
    await terminar('2026-07');
    expect(estadoCierre('2026-07').estado).toBe('LISTO');
    expect(JSON.parse(await readFile(json('2026-07'), 'utf8'))).toMatchObject({ mes: '2026-07', archivos: [{ huella: HUELLA.toString('hex') }] });
    expect((await fila('2026-07')).pasos.restauracion.hecho).toBe(true);
    expect(m.restaurarYComparar).toHaveBeenCalledTimes(1);
    expect(m.purgarMes).not.toHaveBeenCalled();
  });

  it('repetir un mes compilado: no compila, borra la restauración anterior y un fallo de Drive no sale como hecho', async () => {
    const a = archivo('2026-07', 1);
    await enDisco(a);
    await guardarJson('2026-07');
    base = [compilado('2026-07', [a])];
    const restaurar = pendiente();
    m.copiarADrive.mockRejectedValue(new Error('sin red'));
    m.restaurarYComparar.mockImplementation(async () => {
      await restaurar.promesa;
      return { diferencias: ['x'] };
    });
    await iniciarCierre(ACTOR, '2026-07');
    await vi.waitFor(() => expect(estadoCierre('2026-07').paso).toBe('RESTAURAR'));
    expect(await hechos('2026-07')).toEqual([true, true, false, false]);
    restaurar.soltar();
    await terminar('2026-07');
    expect(await hechos('2026-07')).toEqual([true, true, false, false]);
    expect(m.compilarMes).not.toHaveBeenCalled();
  });

  it('dos peticiones simultáneas abren un solo cierre', async () => {
    const r = await Promise.allSettled([iniciarCierre(ACTOR, '2026-07'), iniciarCierre(ACTOR, '2026-07')]);
    expect(r.map((x) => x.status)).toEqual(['fulfilled', 'rejected']);
    await terminar('2026-07');
    expect(m.compilarMes).toHaveBeenCalledTimes(1);
    expect(m.exportarMes).toHaveBeenCalledTimes(1);
    expect(m.purgarMes).not.toHaveBeenCalled();
  });
});
