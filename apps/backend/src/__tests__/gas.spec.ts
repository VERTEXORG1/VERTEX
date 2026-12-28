import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import jwt from 'jsonwebtoken';
import request from 'supertest';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from '../app';

/* Estación de GLP: pase, entrega de la maqueta y copia válida. Archivos inventados en una carpeta temporal. */

const app = createApp();
const clave = process.env.JWT_SECRET as string;
const sesion = jwt.sign({ userId: 'u1', username: 'u', email: null, rol: ['CONSULTA'] }, clave, { expiresIn: '1h' });
const auth = `Bearer ${sesion}`;
const NO_DISPONIBLE = { error: 'La estación de gas no está disponible.' };
const pagina = (n: number, extra = '') => `<!doctype html><script>window.ESTACION_VERSION=${n}</script>${extra}</html>\n`;
const datos = (n: number, extra = '') => `/* inventado */\nif ((window.ESTACION_VERSION || 0) < ${n}) { location.reload(); } else window.X = [1${extra}];\n`;

let carpeta: string;
const escribir = (nombre: string, texto: string) => writeFile(path.join(carpeta, nombre), texto);
const pedirPase = () => request(app).post('/api/gas/pase').set('Authorization', auth);
const version = () => request(app).get('/api/gas/version').set('Authorization', auth);

beforeAll(async () => {
  carpeta = await mkdtemp(path.join(tmpdir(), 'gas-'));
  process.env.GLP_DIR = carpeta;
  await escribir('ESTACION_GLP.html', pagina(5));
  await escribir('ESTACION_DATOS.js', datos(5));
  await escribir('otro.txt', 'no');
});
afterAll(async () => {
  delete process.env.GLP_DIR;
  await rm(carpeta, { recursive: true, force: true });
});

describe('estación de gas', () => {
  it('sin sesión → 401', async () => {
    expect((await request(app).post('/api/gas/pase')).status).toBe(401);
    expect((await request(app).get('/api/gas/version')).status).toBe(401);
  });

  it('pase inválido, vencido o token de sesión → 401; el pase no sirve de sesión', async () => {
    const vencido = jwt.sign({ tipo: 'gas', v: 5, exp: 1 }, clave);
    for (const malo of ['nada', sesion, vencido]) {
      const r = await request(app).get(`/api/gas/ver/${malo}/ESTACION_GLP.html`);
      expect(r.status).toBe(401);
      expect(typeof r.body.error).toBe('string');
    }
    const pase = (await pedirPase()).body.url.split('/')[4];
    expect((await request(app).get('/api/gas/version').set('Authorization', `Bearer ${pase}`)).status).toBe(401);
    expect((jwt.decode(pase) as { exp: number }).exp).toBe((jwt.decode(sesion) as { exp: number }).exp);
  });

  it('entrega los dos archivos con sus cabeceras', async () => {
    const { url, version: v } = (await pedirPase()).body;
    expect(v).toMatch(/^[0-9a-f]{16}$/);
    const html = await request(app).get(url);
    expect(html.status).toBe(200);
    expect(html.text).toBe(pagina(5));
    expect(html.headers['content-type']).toBe('text/html; charset=utf-8');
    const js = await request(app).get(url.replace('ESTACION_GLP.html', 'ESTACION_DATOS.js'));
    expect(js.text).toBe(datos(5));
    expect(js.headers['content-type']).toBe('text/javascript; charset=utf-8');
    for (const r of [html, js]) {
      expect(r.headers).toMatchObject({
        'cache-control': 'private, no-store',
        'x-content-type-options': 'nosniff',
        'referrer-policy': 'no-referrer',
        'content-security-policy': "frame-ancestors 'self'",
      });
    }
  });

  it('nombre fuera de la lista → 404 y ruta mal codificada sin rutas del disco', async () => {
    const base = (await pedirPase()).body.url.replace('ESTACION_GLP.html', '');
    for (const nombre of ['otro.txt', '..%2Fotro.txt', 'estacion_glp.html']) {
      expect((await request(app).get(base + nombre)).status).toBe(404);
    }
    const r = await request(app).get('/api/gas/ver/%E0%A4%A/ESTACION_GLP.html');
    expect(r.status).toBe(404);
    expect(r.body).toEqual({ error: 'Archivo no encontrado.' });
  });

  it('la versión cambia con el HTML; a medias se conserva la anterior', async () => {
    const antes = (await version()).body.version;
    await escribir('ESTACION_GLP.html', pagina(6, 'nuevo'));
    const despues = (await version()).body.version;
    expect(despues).not.toBe(antes);
    await escribir('ESTACION_GLP.html', '<!doctype html><script>window.ESTACION_VERSION=7');
    expect((await version()).body.version).toBe(despues);
    expect((await request(app).get((await pedirPase()).body.url)).text).toBe(pagina(6, 'nuevo'));
  });

  it('JS a medias conserva el anterior', async () => {
    const url = (await pedirPase()).body.url.replace('ESTACION_GLP.html', 'ESTACION_DATOS.js');
    await escribir('ESTACION_DATOS.js', datos(6, ',2'));
    expect((await request(app).get(url)).text).toBe(datos(6, ',2'));
    await escribir('ESTACION_DATOS.js', 'window.X = [1,2,');
    expect((await request(app).get(url)).text).toBe(datos(6, ',2'));
  });

  it('JS que exige una versión mayor que la del pase → script vacío', async () => {
    const url = (await pedirPase()).body.url.replace('ESTACION_GLP.html', 'ESTACION_DATOS.js');
    await escribir('ESTACION_DATOS.js', datos(99));
    const r = await request(app).get(url);
    expect(r.status).toBe(200);
    expect(r.text).toMatch(/^\/\*[^]*\*\/\s*$/);
    expect(r.text).not.toContain('reload');
  });

  it('carpeta ausente o sin GLP_DIR → 503 sin rutas', async () => {
    const url = (await pedirPase()).body.url;
    for (const dir of [path.join(carpeta, 'no-existe'), '']) {
      process.env.GLP_DIR = dir;
      for (const r of [await pedirPase(), await version(), await request(app).get(url)]) {
        expect(r.status).toBe(503);
        expect(r.body).toEqual(NO_DISPONIBLE);
      }
    }
    process.env.GLP_DIR = carpeta;
  });
});
