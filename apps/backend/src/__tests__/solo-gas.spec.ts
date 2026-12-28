import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import http from 'node:http';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import path from 'node:path';
import jwt from 'jsonwebtoken';
import request from 'supertest';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from '../app';
import { estado } from './permisosFalso';

/* Usuario sin áreas de planta (CONSULTA_GLP): solo la estación de gas; el resto del API responde 403 (lista blanca). Sin base. */

const app = createApp();
const clave = process.env.JWT_SECRET as string;
const token = (rol: string[], extra: object = {}) =>
  `Bearer ${jwt.sign({ userId: 'u-glp', username: 'u', email: null, rol, ...extra }, clave, { expiresIn: '1h' })}`;
const NEGADO = { error: 'Tu usuario solo puede consultar la estación de GLP.' };

type Metodo = 'get' | 'post' | 'put' | 'patch' | 'delete';
const pedir = (metodo: Metodo, ruta: string, auth: string) => request(app)[metodo](ruta).set('Authorization', auth);

// Al menos una ruta de cada router de app.ts, lectura y escritura
const NEGADAS: [Metodo, string][] = [
  ['get', '/api/arbol'],
  ['get', '/api/equipos'],
  ['get', '/api/equipos/CERO-1'],
  ['get', '/api/equipos/CERO-1/mediciones'],
  ['get', '/api/equipos/CERO-1/ficha'],
  ['get', '/api/periodo/momento'],
  ['get', '/api/periodo/cero'],
  ['get', '/api/series'],
  ['get', '/api/dashboard/resumen'],
  ['get', '/api/bandeja'],
  ['post', '/api/bandeja/caso/1/gestionar'],
  ['get', '/api/mantenimiento'],
  ['post', '/api/mantenimiento/ordenes/sap'],
  ['post', '/api/mantenimiento/repuestos/hoja'],
  ['get', '/api/energia/vista'],
  ['put', '/api/energia/tarifas'],
  ['get', '/api/red/vista'],
  ['get', '/api/graficas/objetos'],
  ['delete', '/api/graficas/vistas/1'],
  ['get', '/api/produccion/vista'],
  ['post', '/api/produccion/programa'],
  ['put', '/api/produccion/config'],
  ['get', '/api/admin/sondas'],
  ['get', '/api/admin/distribucion'],
  ['patch', '/api/admin/cajas/C1'],
  ['get', '/api/admin/cambios-estado'],
  ['get', '/api/admin/auditoria'],
  ['get', '/api/admin/espacio'],
  ['post', '/api/admin/cierres/2026-01/purgar'],
  ['get', '/api/admin/modelos'],
  ['put', '/api/admin/roles/rol/TECNICO'],
  ['post', '/api/admin/tablas/x/filas'],
  ['get', '/api/identity/usuarios'],
  ['get', '/api/identity/roles'],
  ['post', '/api/identity/usuarios'],
  ['post', '/api/identity/usuarios/1/restablecer'],
];

let carpeta: string;
beforeAll(async () => {
  carpeta = await mkdtemp(path.join(tmpdir(), 'solo-gas-'));
  process.env.GLP_DIR = carpeta;
  await writeFile(path.join(carpeta, 'ESTACION_GLP.html'), '<!doctype html><script>window.ESTACION_VERSION=1</script></html>\n');
});
afterAll(async () => {
  delete process.env.GLP_DIR;
  await rm(carpeta, { recursive: true, force: true });
});

describe('rol CONSULTA_GLP', () => {
  it.each(NEGADAS)('%s %s → 403', async (metodo, ruta) => {
    const r = await pedir(metodo, ruta, token(['CONSULTA_GLP']));
    expect(r.status).toBe(403);
    expect(r.body).toEqual(NEGADO);
  });

  it('sin ningún área: ni la estación de gas', async () => {
    const auth = token([]);
    for (const [metodo, ruta] of [...NEGADAS, ['post', '/api/gas/pase'], ['get', '/api/gas/version']] as [Metodo, string][]) {
      expect((await pedir(metodo, ruta, auth)).status, ruta).toBe(403);
    }
  });

  it('usuario de planta sin INSUMOS_GAS: gas 403', async () => {
    estado.areas.set('u-glp', { INSUMOS_GAS: 'NO' });
    const auth = token(['TECNICO']);
    expect((await pedir('post', '/api/gas/pase', auth)).status).toBe(403);
    expect((await pedir('get', '/api/gas/version', auth)).status).toBe(403);
  });

  it('pase, versión y permisos funcionan (también con barra final)', async () => {
    const auth = token(['CONSULTA_GLP']);
    const pase = await pedir('post', '/api/gas/pase', auth);
    expect(pase.status).toBe(200);
    expect((await request(app).get(pase.body.url)).status).toBe(200);
    expect((await pedir('get', '/api/gas/version', auth)).status).toBe(200);
    expect((await pedir('get', '/api/gas/version/', auth)).status).toBe(200);
    const permisos = await pedir('get', '/api/identity/permisos', auth);
    expect(permisos.body).toMatchObject({ esAdmin: false, verCostos: false, cargarOrdenes: false, areas: { LINEAS: 'NO', INSUMOS_GAS: 'VER' } });
    expect(permisos.body).not.toHaveProperty('roles');
    expect(new Set(Object.values(permisos.body.niveles))).toEqual(new Set(['NO']));
  });

  it('variantes de ruta y método no saltan el límite', async () => {
    const auth = token(['CONSULTA_GLP']);
    for (const ruta of ['/API/ARBOL', '/api/Arbol/', '/api/arbol/', '/api/arbol?x=/api/gas/version', '/API/GAS/VERSION']) {
      expect((await pedir('get', ruta, auth)).status, ruta).toBe(403);
    }
    // Sin que el cliente normalice los "..": no llega a ningún dato
    const servidor = app.listen(0);
    const { port } = servidor.address() as AddressInfo;
    for (const ruta of ['/api/gas/../arbol', '/api/gas/%2e%2e/arbol', '/api/gas/version/../../arbol', '/api//arbol', '//api/arbol']) {
      const estado = await new Promise<number>((ok, mal) => {
        http.get({ port, path: ruta, headers: { authorization: auth } }, (r) => { r.resume(); ok(r.statusCode!); }).on('error', mal);
      });
      expect([403, 404], ruta).toContain(estado);
    }
    servidor.close();
  });

  it('cambiar la clave solo con cambio pendiente', async () => {
    const sin = await pedir('post', '/api/identity/password/cambiar', token(['CONSULTA_GLP']));
    expect(sin.status).toBe(403);
    expect(sin.body).toEqual(NEGADO);
    const pendiente = token(['CONSULTA_GLP'], { debe_cambiar: true });
    // Pasa el filtro y la rechaza el controlador por el cuerpo vacío
    expect((await pedir('post', '/api/identity/password/cambiar', pendiente).send({})).status).toBe(400);
    expect((await pedir('get', '/api/gas/version', pendiente)).status).toBe(403);
    expect((await pedir('get', '/api/arbol', pendiente)).status).toBe(403);
  });

  it('un CONSULTA normal no cambia', async () => {
    const auth = token(['CONSULTA']);
    expect((await pedir('get', '/api/identity/permisos', auth)).body.areas.LINEAS).toBe('EDITAR');
    expect((await pedir('get', '/api/arbol', auth)).body).not.toEqual(NEGADO);
    expect((await pedir('post', '/api/identity/password/cambiar', auth).send({})).status).toBe(400);
  });
});
