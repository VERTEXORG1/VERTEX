import jwt from 'jsonwebtoken';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';
import { createApp } from '../app';
import { estado } from './permisosFalso';

/*
 * Tabla rol × ruta (permisos por pestaña, contrato 16/12/2026) a través de las rutas y middlewares reales.
 * Los controladores se sustituyen por un 200: aquí solo se prueba qué deja pasar cada ruta.
 */

const { mockControlador } = vi.hoisted(() => {
  const ok = (_req: unknown, res: { json: (b: unknown) => void }) => res.json({ ok: true });
  return { mockControlador: (nombres: string[]) => Object.fromEntries(nombres.map((n) => [n, ok])) };
});
vi.mock('../domains/bandeja/bandeja.controller', () => mockControlador(['getBandeja', 'getSerie', 'postGestionar']));
vi.mock('../domains/mantenimiento/mantenimiento.controller', () => mockControlador(['getMantenimiento', 'getKpi', 'getKpiTendencia', 'getPlantillaSap', 'postOrdenesSap', 'postValidarHojaRepuestos', 'postHojaRepuestos']));
vi.mock('../domains/produccion/produccion.controller', () =>
  mockControlador(['getLotes', 'getLote', 'postValidarPrograma', 'validarPrograma', 'validarModificarPrograma', 'validarAccion', 'exigirClave', 'pedirClave', 'validarInicioReal', 'postInicioReal', 'validarM2', 'validarCierre', 'validarConfig',
    'postPrograma', 'putPrograma', 'postAccion', 'postCierre', 'putM2', 'getConfig', 'putConfig']));
vi.mock('../domains/produccion/vista.controller', () => mockControlador(['getVistaProduccion', 'getDetalleLote', 'getHistorialLote']));
vi.mock('../domains/energia/energia.controller', () => mockControlador(['getVistaEnergia', 'putPrecioProducto', 'putTarifa']));
vi.mock('../domains/red/red.controller', () => mockControlador(['getVistaRed']));
vi.mock('../domains/graficas/graficas.controller', () => mockControlador(['getObjetos', 'getSeries', 'getVistas', 'postVista', 'deleteVista']));
vi.mock('../domains/series/series.controller', () => mockControlador(['getSeries', 'getResumen']));
vi.mock('../domains/equipos/ficha.controller', () => mockControlador(['getFicha']));

const app = createApp();
const ID = '33333333-3333-3333-3333-333333333333';
const token = (rol: string[]) => `Bearer ${jwt.sign({ userId: ID, username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`;

/** Los 8 perfiles del contrato (el último, CONSULTA, no tiene filas; el vacío, tampoco) */
const PERFILES: Record<string, string[]> = {
  ADMINISTRADOR: ['ADMINISTRADOR'], GERENTE: ['GERENTE'], ING_MANTENIMIENTO: ['ING_MANTENIMIENTO'], DIRECTOR_PRODUCCION: ['DIRECTOR_PRODUCCION'],
  TECNICO: ['TECNICO'], TECNICO_OPERATIVO: ['TECNICO_OPERATIVO'], CONSULTA: ['CONSULTA'], SIN_ROLES: [],
};
const A = 'ADMINISTRADOR', G = 'GERENTE', I = 'ING_MANTENIMIENTO', D = 'DIRECTOR_PRODUCCION', T = 'TECNICO', O = 'TECNICO_OPERATIVO';
const VEN_OPERATIVO = [A, G, I, D, T, O]; // DASHBOARD PLANTA EQUIPOS ENERGIA RED (y PRODUCCION salvo el director, que la edita)

const RUTAS: [string, string, string[]][] = [
  ['get', '/api/bandeja', [A, G, I, D, T]],
  ['get', '/api/bandeja/caso/1/serie', [A, G, I, D, T]],
  ['post', '/api/bandeja/caso/1/gestionar', [A, T]],
  ['get', '/api/mantenimiento', [A, G, I, T]],
  ['get', '/api/mantenimiento/kpi', [A, G, I, T]],
  ['get', '/api/mantenimiento/kpi/tendencia', [A, G, I, T]],
  ['get', '/api/mantenimiento/ordenes/sap/plantilla', [A, I]],
  ['post', '/api/mantenimiento/ordenes/sap', [A, I]],
  ['get', '/api/produccion/vista', VEN_OPERATIVO],
  ['get', '/api/produccion/vista/lote/1', VEN_OPERATIVO],
  ['get', '/api/produccion/lotes', VEN_OPERATIVO],
  ['get', '/api/produccion/lotes/1', VEN_OPERATIVO],
  ['get', '/api/produccion/lotes/1/historial', VEN_OPERATIVO],
  ['post', '/api/produccion/programa/validar', [A, D]],
  ['post', '/api/produccion/programa', [A, D]],
  ['put', '/api/produccion/programa/1', [A, D]],
  ['post', '/api/produccion/lotes/1/accion', [A, D]],
  ['post', '/api/produccion/clave', [A, D]],
  ['post', '/api/produccion/lotes/1/inicio-real', [A, D]],
  ['put', '/api/produccion/tramos/1/m2', [A, D]],
  ['get', '/api/produccion/config', [A]],
  ['get', '/api/energia/vista', VEN_OPERATIVO],
  ['get', '/api/red/vista', VEN_OPERATIVO],
  ['get', '/api/graficas/objetos', [A, G, I, D]],
  ['get', '/api/graficas/series', [A, G, I, D]],
  ['get', '/api/graficas/vistas', [A, G, I, D]],
  ['post', '/api/graficas/vistas', [A]],
  ['delete', '/api/graficas/vistas/1', [A]],
  ['get', '/api/dashboard/resumen', VEN_OPERATIVO],
  ['get', '/api/equipos/CERO-001/ficha', VEN_OPERATIVO],
];

const llamar = (m: string, u: string, auth?: string) => {
  const r = (request(app) as unknown as Record<string, (u: string) => request.Test>)[m](u);
  return auth ? r.set('Authorization', auth) : r;
};

describe('rol × ruta: 200 / 403', () => {
  for (const [metodo, url, permitidos] of RUTAS) {
    it(`${metodo} ${url}`, async () => {
      expect((await llamar(metodo, url)).status).toBe(401);
      for (const [nombre, roles] of Object.entries(PERFILES)) {
        const r = await llamar(metodo, url, token(roles));
        expect([nombre, r.status]).toEqual([nombre, permitidos.includes(nombre) ? 200 : 403]);
        if (r.status === 403 && !url.endsWith('/config') && nombre !== 'SIN_ROLES') {
          expect(r.body).toEqual({ error: url.includes('/ordenes/sap') ? 'No tienes permiso para cargar órdenes de mantenimiento.' : 'No tienes permiso para esta pestaña.' });
        }
      }
    });
  }
});

describe('excepción del usuario sobre el rol y fallo de la base', () => {
  it('fila propia que gana al rol: el GERENTE sin ENERGIA recibe 403 y el operativo con BANDEJA EDITAR pasa', async () => {
    const g = token(['GERENTE']);
    estado.propios.set(ID, { ENERGIA: 'NO' });
    expect((await llamar('get', '/api/energia/vista', g)).status).toBe(403);
    expect((await llamar('get', '/api/red/vista', g)).status).toBe(200);
    const o = token(['TECNICO_OPERATIVO']);
    estado.propios.set(ID, { BANDEJA: 'EDITAR' });
    expect((await llamar('post', '/api/bandeja/caso/1/gestionar', o)).status).toBe(200);
  });

  it('pasa con cualquiera de las pestañas de la lista (ficha: EQUIPOS, PLANTA o DASHBOARD)', async () => {
    const o = token(['TECNICO_OPERATIVO']);
    estado.propios.set(ID, { EQUIPOS: 'NO', PLANTA: 'NO', DASHBOARD: 'VER' });
    expect((await llamar('get', '/api/equipos/CERO-001/ficha', o)).status).toBe(200);
    estado.propios.set(ID, { EQUIPOS: 'NO', PLANTA: 'NO', DASHBOARD: 'NO' });
    expect((await llamar('get', '/api/equipos/CERO-001/ficha', o)).status).toBe(403);
  });

  it('tope del área: la pestaña guardada en EDITAR queda en el nivel del área (NO o VER)', async () => {
    const o = token(['TECNICO']);
    estado.areas.set(ID, { LINEAS: 'VER' });
    expect((await llamar('get', '/api/bandeja', o)).status).toBe(200);
    expect((await llamar('post', '/api/bandeja/caso/1/gestionar', o)).status).toBe(403);
    estado.areas.set(ID, { LINEAS: 'NO' });
    expect((await llamar('get', '/api/bandeja', o)).status).toBe(403);
    expect((await llamar('get', '/api/mantenimiento', o)).status).toBe(200);
    estado.areas.set(ID, { MANTENIMIENTO: 'NO' });
    expect((await llamar('get', '/api/mantenimiento', o)).status).toBe(403);
    expect((await llamar('get', '/api/bandeja', o)).status).toBe(200);
  });

  it('suspendido o retirado con el token vivo: 401', async () => {
    const t = token(['ADMINISTRADOR']);
    expect((await llamar('get', '/api/bandeja', t)).status).toBe(200);
    estado.inactivos.add(ID);
    const r = await llamar('get', '/api/bandeja', t);
    expect(r.status).toBe(401);
    expect(r.body).toEqual({ error: 'Tu sesión terminó; vuelve a iniciar sesión.' });
    expect((await llamar('get', '/api/identity/permisos', t)).status).toBe(401);
  });

  it('el rol cambiado vale sin volver a entrar (manda la base, no el token)', async () => {
    const t = token(['ADMINISTRADOR']);
    estado.rolesBase.set(ID, ['TECNICO']);
    expect((await llamar('get', '/api/produccion/config', t)).status).toBe(403);
    expect((await llamar('get', '/api/identity/permisos', t)).body.esAdmin).toBe(false);
    estado.rolesBase.set(ID, ['ADMINISTRADOR']);
    expect((await llamar('get', '/api/produccion/config', token(['TECNICO']))).status).toBe(200);
  });

  it('si la base falla: 503 y nunca pasa, ni siquiera el administrador', async () => {
    estado.falla = true;
    for (const rol of ['ADMINISTRADOR', 'GERENTE']) {
      for (const [m, u] of [['get', '/api/energia/vista'], ['post', '/api/bandeja/caso/1/gestionar'], ['get', '/api/graficas/objetos']]) {
        const r = await llamar(m, u, token([rol]));
        expect([rol, u, r.status]).toEqual([rol, u, 503]);
        expect(r.body.ok).toBeUndefined();
      }
    }
  });
});

describe('GET /api/identity/permisos', () => {
  it('401 sin sesión; con sesión devuelve esAdmin, verCostos y las 10 pestañas', async () => {
    expect((await request(app).get('/api/identity/permisos')).status).toBe(401);
    const r = await request(app).get('/api/identity/permisos').set('Authorization', token(['DIRECTOR_PRODUCCION']));
    expect(r.status).toBe(200);
    expect(r.body.esAdmin).toBe(false);
    expect(r.body.verCostos).toBe(true);
    expect(Object.keys(r.body.niveles)).toHaveLength(10);
    expect(r.body.niveles).toMatchObject({ PRODUCCION: 'EDITAR', BANDEJA: 'VER', MANTENIMIENTO: 'NO', ADMINISTRACION: 'NO' });
    const a = await request(app).get('/api/identity/permisos').set('Authorization', token(['ADMINISTRADOR']));
    expect(a.body).toMatchObject({ esAdmin: true, verCostos: true });
    expect(a.body.niveles.ADMINISTRACION).toBe('EDITAR');
  });
  it('base caída: 503', async () => {
    estado.falla = true;
    expect((await request(app).get('/api/identity/permisos').set('Authorization', token(['ADMINISTRADOR']))).status).toBe(503);
  });
});
