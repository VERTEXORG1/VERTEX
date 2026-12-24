import { createHash } from 'node:crypto';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { Readable } from 'node:stream';
import jwt from 'jsonwebtoken';
import request from 'supertest';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import type { ArchivoCierre, CierreMes } from '../../admin-espacio/admin-espacio.service';
import { estadoCierre, iniciarCierre, iniciarCopiaCorreo, listarCierresPantalla } from '../cierre.service';
import { agrupar, ESPERA_ENVIADOS, TOPE_MENSAJE } from '../correo.cierre';

interface Correo { messageId: string; subject: string; text: string; attachments: { filename: string; path: string }[] }
const m = vi.hoisted(() => ({
  ejecutarSp: vi.fn(),
  listarCierres: vi.fn(),
  consultar: vi.fn(),
  restaurarYComparar: vi.fn(),
  archivarMes: vi.fn(),
  sendMail: vi.fn(),
  enviados: [] as unknown[],
  fallo: '' as '' | 'distinto' | 'ausente' | 'sin-mensaje',
}));
vi.mock('../../admin-planta/admin-planta.db', async (o) => ({ ...(await o<typeof import('../../admin-planta/admin-planta.db')>()), ejecutarSp: m.ejecutarSp }));
vi.mock('../../admin-espacio/admin-espacio.service', async (o) => ({ ...(await o<typeof import('../../admin-espacio/admin-espacio.service')>()), listarCierres: m.listarCierres }));
vi.mock('../retencion.db', async (o) => ({ ...(await o<typeof import('../retencion.db')>()), consultar: m.consultar }));
vi.mock('../retencion.service', async (o) => ({ ...(await o<typeof import('../retencion.service')>()), restaurarYComparar: m.restaurarYComparar, archivarMes: m.archivarMes }));
vi.mock('nodemailer', () => ({ createTransport: () => ({ sendMail: m.sendMail, close: () => {} }) }));
vi.mock('imapflow', () => ({
  ImapFlow: class {
    on() {}
    async connect() {}
    async noop() {}
    async logout() {}
    close() {}
    async list() {
      return [{ path: 'Enviados', specialUse: '\\Sent' }];
    }
    async getMailboxLock() {
      return { release: () => {} };
    }
    async search(q: { header: Record<string, string> }) {
      const i = (m.enviados as Correo[]).findIndex((c) => c.messageId === q.header['message-id']);
      return i < 0 || m.fallo === 'sin-mensaje' ? [] : [i + 1];
    }
    async fetchOne(uid: string) {
      const adj = (m.enviados as Correo[])[Number(uid) - 1].attachments.slice(m.fallo === 'ausente' ? 1 : 0);
      return { bodyStructure: { childNodes: [{ part: '1' }, ...adj.map((a, n) => ({ part: String(n + 2), dispositionParameters: { filename: a.filename } }))] } };
    }
    async download(uid: string, part: string) {
      const adj = (m.enviados as Correo[])[Number(uid) - 1].attachments.slice(m.fallo === 'ausente' ? 1 : 0);
      const datos = await readFile(adj[Number(part) - 2].path);
      return { content: Readable.from([m.fallo === 'distinto' ? Buffer.from('otro') : datos]) };
    }
  },
}));

const ACTOR = '11111111-1111-1111-1111-111111111111';
const MES = '2026-07';
const DATOS = Buffer.from('datos');
const HUELLA = createHash('sha256').update(DATOS).digest('hex');
const FECHA = '2026-09-01T00:00:00.000Z';
let dir = '';
let base: CierreMes[] = [];

const archivo = (id: number, drive = true): ArchivoCierre => ({
  archivoId: id,
  linea: id,
  lineaCodigo: `L${id}`,
  tipo: 'DATOS_5MIN',
  nombreArchivo: `VERTEX_202607_L${id}.csv.gz`,
  huellaHex: HUELLA,
  tamanoBytes: DATOS.length,
  filas: 1,
  generadoEn: FECHA,
  copiasRequeridas: 4,
  copiasVerificadas: drive ? 1 : 0,
  destinosFaltantes: ['CORREO_2', 'USB'],
  copias: drive ? [{ destino: 'DRIVE', copiadoEn: FECHA, verificadoEn: FECHA, huellaOk: true, referencia: null, nota: null }] : [],
});
const restauracion = () =>
  writeFile(join(dir, 'VERTEX_202607_restauracion.json'), JSON.stringify({ mes: MES, fecha: FECHA, archivos: base[0].archivos.map((a) => ({ nombre: a.nombreArchivo, huella: a.huellaHex })) }));
const fila = async () => (await listarCierresPantalla()).find((x) => x.mes === MES)!;
const terminar = () => vi.waitFor(() => expect(estadoCierre(MES).estado).not.toBe('EN_CURSO'));
const registros = () => m.ejecutarSp.mock.calls.map((c) => Object.fromEntries((c[1] as [string, unknown, unknown][]).map(([k, , v]) => [k, v])));
const enviarYEsperar = async () => {
  await iniciarCopiaCorreo(ACTOR, MES, 'CORREO_1');
  await terminar();
  return estadoCierre(MES);
};

beforeEach(async () => {
  dir = await mkdtemp(join(tmpdir(), 'vertex-correo-'));
  vi.stubEnv('RETENCION_DIR', dir);
  vi.stubEnv('CORREO_USUARIO', 'origen@example.test');
  vi.stubEnv('CORREO_CLAVE', 'clave-de-prueba');
  vi.stubEnv('CORREO_1', 'uno@example.test');
  vi.stubEnv('CORREO_2', 'dos@example.test');
  Object.assign(ESPERA_ENVIADOS, { intentos: 3, intervaloMs: 1 });
  base = [{ mes: MES, estado: 'COMPILADO', archivadoEn: null, compiladoEn: FECHA, restauracionOk: false, filasDetalle: 5, archivos: [1, 2, 3, 4, 5].map((i) => archivo(i)) }];
  for (const a of base[0].archivos) await writeFile(join(dir, a.nombreArchivo), DATOS);
  m.enviados.length = 0;
  m.fallo = '';
  for (const f of [m.ejecutarSp, m.listarCierres, m.consultar, m.restaurarYComparar, m.archivarMes, m.sendMail]) f.mockReset();
  m.consultar.mockResolvedValue({ recordset: [{ desde: new Date('2026-07-01T00:00:00Z'), hasta: new Date('2026-07-31T00:00:00Z') }] });
  m.listarCierres.mockImplementation(async () => structuredClone(base));
  m.restaurarYComparar.mockResolvedValue({ diferencias: [] });
  m.sendMail.mockImplementation(async (c: Correo) => {
    m.enviados.push(c);
    return { rejected: [] };
  });
});

afterEach(async () => {
  vi.unstubAllEnvs();
  await rm(dir, { recursive: true, force: true });
});

describe('copia del cierre por correo', () => {
  it('agrupa en orden hasta el tope y rechaza un archivo que solo lo supera', () => {
    const a = (nombre: string, mb: number) => ({ nombre, tamano: mb * 1024 * 1024 });
    expect(agrupar([a('a', 10), a('b', 7), a('c', 1), a('d', 17), a('e', 2)]).map((g) => g.map((x) => x.nombre))).toEqual([['a', 'b'], ['c'], ['d'], ['e']]);
    expect(() => agrupar([{ nombre: 'z', tamano: TOPE_MENSAJE + 1 }])).toThrow('demasiado grande');
  });

  it('éxito: envía, comprueba, registra los 5 y archiva', async () => {
    const e = await enviarYEsperar();
    expect(e).toMatchObject({ estado: 'LISTO', paso: 'CORREO', mensaje: 'Correo 1 verificado. Mes 2026-07 archivado' });
    expect(m.enviados[0]).toMatchObject({ to: 'uno@example.test', subject: 'VERTEX · cierre 2026-07 · parte 1 de 1' });
    expect((m.enviados[0] as Correo).text).toContain(HUELLA);
    expect(registros().map((r) => [r.archivo_id, r.destino, r.huella_ok])).toEqual([1, 2, 3, 4, 5].map((i) => [i, 'CORREO_1', true]));
    expect(m.archivarMes).toHaveBeenCalledTimes(1);
  });

  it('si faltan copias lo dice', async () => {
    const { PlantaError } = await import('../../admin-planta/admin-planta.db');
    m.archivarMes.mockRejectedValue(new PlantaError(409, 'Faltan copias', null));
    expect((await enviarYEsperar()).mensaje).toBe('Correo 1 verificado. Faltan copias en: Correo 2, USB');
  });

  it('huella local distinta o archivo ausente: no envía', async () => {
    await writeFile(join(dir, 'VERTEX_202607_L3.csv.gz'), 'cambiado');
    expect(await enviarYEsperar()).toMatchObject({ estado: 'ERROR', mensaje: expect.stringContaining('No se envió nada') });
    await rm(join(dir, 'VERTEX_202607_L3.csv.gz'));
    expect((await enviarYEsperar()).estado).toBe('ERROR');
    expect(m.sendMail).not.toHaveBeenCalled();
    expect(m.ejecutarSp).not.toHaveBeenCalled();
  });

  it.each([
    ['distinto', 'no coincide'],
    ['ausente', 'Falta el adjunto'],
    ['sin-mensaje', 'no apareció'],
  ] as const)('en Enviados %s: no registra', async (fallo, texto) => {
    m.fallo = fallo;
    expect(await enviarYEsperar()).toMatchObject({ estado: 'ERROR', mensaje: expect.stringContaining(texto) });
    expect(m.ejecutarSp).not.toHaveBeenCalled();
    expect(m.archivarMes).not.toHaveBeenCalled();
  });

  it('destinatario rechazado o fallo de envío: no registra ni muestra direcciones o clave', async () => {
    m.sendMail.mockResolvedValueOnce({ rejected: ['uno@example.test'] });
    expect((await enviarYEsperar()).mensaje).toContain('rechazó');
    m.sendMail.mockRejectedValueOnce(Object.assign(new Error('550 uno@example.test clave-de-prueba'), { code: 'EENVELOPE' }));
    expect((await enviarYEsperar()).mensaje).toBe('No se pudo enviar el correo (EENVELOPE).');
    expect(m.ejecutarSp).not.toHaveBeenCalled();
  });

  it('sin configuración → 503 y no arranca ninguna tarea', async () => {
    vi.stubEnv('CORREO_CLAVE', '');
    await expect(iniciarCopiaCorreo(ACTOR, MES, 'CORREO_2')).rejects.toMatchObject({ status: 503, message: 'El correo no está configurado en el servidor.' });
    expect(m.sendMail).not.toHaveBeenCalled();
  });

  it('excluye otra copia o un cierre y los pasos hechos siguen hechos mientras envía', async () => {
    await restauracion();
    let soltar!: () => void;
    const espera = new Promise<void>((r) => (soltar = r));
    m.sendMail.mockImplementation(async (c: Correo) => {
      await espera;
      m.enviados.push(c);
      return { rejected: [] };
    });
    const r = await Promise.allSettled([iniciarCopiaCorreo(ACTOR, MES, 'CORREO_1'), iniciarCopiaCorreo(ACTOR, MES, 'CORREO_2')]);
    expect(r.map((x) => x.status)).toEqual(['fulfilled', 'rejected']);
    await expect(iniciarCierre(ACTOR, MES)).rejects.toMatchObject({ status: 409, message: 'Cierre en curso' });
    const f = await fila();
    expect(f).toMatchObject({ enCurso: 'CORREO', puedeCerrar: false, motivo: 'Cierre en curso' });
    expect(Object.values(f.pasos).map((p) => p.hecho)).toEqual([true, true, true, true]);
    soltar();
    await terminar();
  });

  it('«Mes cerrado» solo con Drive y restauración hechos y sin archivar', async () => {
    // Sin restauración
    expect(await fila()).toMatchObject({ puedeCerrar: true, motivo: null });
    await restauracion();
    expect(await fila()).toMatchObject({ puedeCerrar: false, motivo: 'Mes cerrado' });
    await expect(iniciarCierre(ACTOR, MES)).rejects.toMatchObject({ status: 409, message: 'Mes cerrado' });
    // Sin Drive
    base[0].archivos = base[0].archivos.map((a) => ({ ...a, copias: [] }));
    expect(await fila()).toMatchObject({ puedeCerrar: true, motivo: null });
    base[0].estado = 'ARCHIVADO';
    expect((await fila()).motivo).toBe('Mes archivado');
  });

  it('rutas: correo valida el destino y responde 202; copias queda solo para USB', async () => {
    const app = createApp();
    const admin = { Authorization: `Bearer ${jwt.sign({ userId: ACTOR, username: 'u', email: null, rol: ['ADMINISTRADOR'] }, process.env.JWT_SECRET as string)}` };
    const post = (ruta: string, body: object) => request(app).post(`/api/admin/cierres/${MES}/${ruta}`).set(admin).send(body);
    expect((await post('copias/correo', { destino: 'USB' })).status).toBe(400);
    for (const destino of ['CORREO_1', 'CORREO_2']) expect((await post('copias', { destino, huellaConfirmada: true })).status).toBe(400);
    expect(m.ejecutarSp).not.toHaveBeenCalled();
    const usb = await post('copias', { destino: 'USB', huellaConfirmada: true });
    expect(usb.status).toBe(200);
    expect(usb.body.copias).toHaveLength(5);
    expect(registros()[0]).toMatchObject({ destino: 'USB', nota: 'USB verificada por la consola' });
    const r = await post('copias/correo', { destino: 'CORREO_2' });
    expect([r.status, r.body]).toEqual([202, { mes: MES, estado: 'EN_CURSO' }]);
    await terminar();
  });
});
