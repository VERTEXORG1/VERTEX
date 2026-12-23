import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import { PlantaError } from '../../admin-planta/admin-planta.db';
import { generarCsv } from '../csv';
import { escalaY, generarSvg, titulo } from '../grafica-svg';
import { mesAnterior, tareaDiaria } from '../admin-espacio.service';

type Fila = Record<string, unknown>;
const res = (...sets: Fila[][]) => ({ recordset: sets[0] ?? [], recordsets: sets });

const { ejecutarSp, ejecutarConsulta } = vi.hoisted(() => ({ ejecutarSp: vi.fn(), ejecutarConsulta: vi.fn() }));
vi.mock('../../admin-planta/admin-planta.db', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../../admin-planta/admin-planta.db')>()),
  ejecutarSp,
  ejecutarConsulta,
}));

vi.mock('../../retencion/retencion.db', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../../retencion/retencion.db')>()),
  consultar: vi.fn(async () => ({ recordset: [], columnas: [] })),
}));

const app = createApp();
const ACTOR = '11111111-1111-1111-1111-111111111111';
const auth = (rol: string[]) => ({
  Authorization: `Bearer ${jwt.sign({ userId: ACTOR, username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`,
});
const admin = auth(['ADMINISTRADOR']);

const llamadas = () => ejecutarSp.mock.calls.map((c) => c[0] as string);
const parametro = (i: number, n: string) => (ejecutarSp.mock.calls[i][1] as [string, unknown, unknown][]).find((p) => p[0] === n)?.[2];

const HORAS = [
  { variable_codigo: 'TEMPERATURA_MOT', variable_nombre: 'Temperatura', unidad: '°C', hora: new Date('2026-11-03T10:00:00Z'), minimo: 40, promedio: 50, maximo: 60 },
  { variable_codigo: 'TEMPERATURA_MOT', variable_nombre: 'Temperatura', unidad: '°C', hora: new Date('2026-11-03T11:00:00Z'), minimo: 41, promedio: 52, maximo: 63 },
  { variable_codigo: 'CORRIENTE_MOTOR', variable_nombre: 'Corriente', unidad: 'A', hora: new Date('2026-11-03T10:00:00Z'), minimo: 1, promedio: 2, maximo: 3 },
];
const TRAMOS = [{ producto: 'Porcelanato <A>', formato: '60x60', lote: 'LT-00001', desde: new Date('2026-11-02T00:00:00Z'), hasta: new Date('2026-11-10T00:00:00Z') }];
const DETALLE = [{ cero: 'CERO-001', variable_codigo: 'TEMPERATURA_MOT', hora: new Date('2026-11-03T10:00:00Z'), minimo: 40.5, promedio: 50.25, maximo: 60, muestras: 12 }];

beforeEach(() => {
  ejecutarSp.mockReset();
  ejecutarConsulta.mockReset().mockResolvedValue([
    { tabla: 'red.LecturasInversor5Min', filas: 100, mb: 177.1 },
    { tabla: 'bandeja.Paros', filas: 5, mb: 0.6 },
    { tabla: 'bandeja.AvisosBandeja', filas: 2, mb: 0.1 },
  ]);
  ejecutarSp.mockImplementation(async (nombre: string) => {
    if (nombre.endsWith('obtener_espacio_disco')) return res([{ datos_usados_mb: 1000, disco_libre_mb: null, porcentaje: 12.5, limite: 'LIMITE_10GB', umbral_pct: 80, ultima_compilacion: new Date('2026-10-01T00:00:00Z') }]);
    if (nombre.endsWith('listar_compilaciones')) return res([{ mes: new Date('2026-10-01T00:00:00Z'), estado: 'COMPILADO', filas_detalle: 10, graficas: 6 }]);
    if (nombre.endsWith('obtener_datos_compilacion')) return res(HORAS, TRAMOS, DETALLE);
    if (nombre.endsWith('compilar_mes')) return res([{ resultado: 'OK' }]);
    return res([{ resultado: 'OK' }]);
  });
});

describe('seguridad', () => {
  it.each([
    ['get', '/api/admin/espacio'],
    ['put', '/api/admin/espacio/umbral'],
    ['get', '/api/admin/cierres'],
    ['get', '/api/admin/compilaciones'],
    ['post', '/api/admin/compilaciones/2026-10'],
    ['get', '/api/admin/compilaciones/2026-10/lineas/1/grafica.svg'],
    ['get', '/api/admin/compilaciones/2026-10/lineas/1/datos.csv'],
  ] as const)('%s %s: 401 sin sesión y 403 para otros roles', async (m, ruta) => {
    expect((await request(app)[m](ruta)).status).toBe(401);
    expect((await request(app)[m](ruta).set(auth(['DIRECTOR_PRODUCCION']))).status).toBe(403);
    expect(ejecutarSp).not.toHaveBeenCalled();
  });
});

describe('GET /espacio', () => {
  it('devuelve el procedimiento en camelCase', async () => {
    const r = await request(app).get('/api/admin/espacio').set(admin);
    expect(r.status).toBe(200);
    expect(r.body).toMatchObject({ datosUsadosMb: 1000, discoLibreMb: null, porcentaje: 12.5, limite: 'LIMITE_10GB', umbralPct: 80, ultimaCompilacion: '2026-10' });
  });

  it('agrega el tamaño por grupo de tablas (las ausentes en 0) y el total frente al límite', async () => {
    const r = await request(app).get('/api/admin/espacio').set(admin);
    const g = Object.fromEntries(r.body.grupos.map((x: { codigo: string; mb: number }) => [x.codigo, x.mb]));
    expect(r.body.grupos.map((x: { codigo: string }) => x.codigo)).toEqual(['LECTURAS_INVERSOR', 'LECTURAS_NODO', 'CAMBIOS_PAROS', 'RESUMENES', 'OTRAS']);
    expect(g).toMatchObject({ LECTURAS_INVERSOR: 177.1, LECTURAS_NODO: 0, CAMBIOS_PAROS: 0.7, RESUMENES: 0, OTRAS: 822.2 });
    expect(r.body.limiteMb).toBe(10240);
  });
});

describe('GET /cierres', () => {
  // Sin resúmenes diarios: solo salen los meses compilados
  it('une compilaciones con archivos y copias; sin archivos devuelve lista vacía por mes', async () => {
    ejecutarSp.mockImplementation(async (nombre: string) => {
      if (nombre.endsWith('listar_compilaciones')) return res([{ mes: new Date('2026-10-01T00:00:00Z'), estado: 'ARCHIVADO', filas_detalle: 10, archivado_en: new Date('2026-11-05T00:00:00Z') }, { mes: new Date('2026-11-01T00:00:00Z'), estado: 'COMPILADO', filas_detalle: 4 }]);
      return res(
        [{ archivo_id: 1, mes: new Date('2026-10-01T00:00:00Z'), linea: 2, linea_codigo: 'L2', tipo: 'DATOS_5MIN', nombre_archivo: 'a.vx', huella_hex: 'ABCD', tamano_bytes: 99, filas: 10, copias_requeridas: 4, copias_verificadas: 1, destinos_faltantes: 'USB,CORREO_2' }],
        [{ archivo_id: 1, destino: 'DRIVE', copiado_en: new Date('2026-11-01T00:00:00Z'), verificado_en: new Date('2026-11-01T00:00:00Z'), huella_ok: true, referencia: 'r', nota: null }],
      );
    });
    const r = await request(app).get('/api/admin/cierres').set(admin);
    expect(r.status).toBe(200);
    expect(r.body.cierres).toHaveLength(2);
    expect(r.body.cierres[1]).toMatchObject({ mes: '2026-10', estado: 'ARCHIVADO', restauracionOk: true, archivadoEn: '2026-11-05T00:00:00.000Z' });
    expect(r.body.cierres[1].archivos[0]).toMatchObject({ archivoId: 1, linea: 2, huellaHex: 'abcd', copiasRequeridas: 4, copiasVerificadas: 1, destinosFaltantes: ['USB', 'CORREO_2'] });
    expect(r.body.cierres[1].archivos[0].copias[0]).toMatchObject({ destino: 'DRIVE', huellaOk: true });
    expect(r.body.cierres[0]).toMatchObject({ mes: '2026-11', restauracionOk: false, archivos: [] });
  });
});

describe('PUT /espacio/umbral', () => {
  it('guarda el umbral con el actor y el motivo', async () => {
    const r = await request(app).put('/api/admin/espacio/umbral').set(admin).send({ umbralPct: 80, motivo: ' Más espacio libre ' });
    expect(r.status).toBe(200);
    expect(llamadas()).toEqual(['retencion.guardar_umbral_purga', 'retencion.obtener_espacio_disco']);
    expect(parametro(0, 'umbral_pct')).toBe(80);
    expect(parametro(0, 'usuario_id')).toBe(ACTOR);
    expect(parametro(0, 'motivo')).toBe('Más espacio libre');
  });

  it('acepta null (nunca)', async () => {
    expect((await request(app).put('/api/admin/espacio/umbral').set(admin).send({ umbralPct: null, motivo: 'motivo de prueba' })).status).toBe(200);
    expect(parametro(0, 'umbral_pct')).toBeNull();
  });

  it.each([[49], [96], [80.5], ['80'], [undefined]])('400 con umbral %s', async (u) => {
    expect((await request(app).put('/api/admin/espacio/umbral').set(admin).send({ umbralPct: u, motivo: 'motivo de prueba' })).status).toBe(400);
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('400 sin motivo o con motivo largo', async () => {
    expect((await request(app).put('/api/admin/espacio/umbral').set(admin).send({ umbralPct: 80, motivo: '  ' })).status).toBe(400);
    expect((await request(app).put('/api/admin/espacio/umbral').set(admin).send({ umbralPct: 80 })).status).toBe(400);
    expect((await request(app).put('/api/admin/espacio/umbral').set(admin).send({ umbralPct: 80, motivo: 'x'.repeat(401) })).status).toBe(400);
  });

  it('traduce el error del procedimiento', async () => {
    ejecutarSp.mockImplementation(async () => {
      throw new PlantaError(400, 'Umbral fuera de rango.', 'UMBRAL_INVALIDO');
    });
    const r = await request(app).put('/api/admin/espacio/umbral').set(admin).send({ umbralPct: 80, motivo: 'motivo de prueba' });
    expect(r.status).toBe(400);
    expect(r.body.codigo).toBe('UMBRAL_INVALIDO');
  });
});

describe('compilaciones', () => {
  it('lista en camelCase con el mes como AAAA-MM', async () => {
    const r = await request(app).get('/api/admin/compilaciones').set(admin);
    expect(r.body).toEqual({ compilaciones: [{ mes: '2026-10', estado: 'COMPILADO', filasDetalle: 10, graficas: 6, lineasConGrafica: [] }] });
  });

  it('compila a mano y genera y guarda las 6 gráficas', async () => {
    const r = await request(app).post('/api/admin/compilaciones/2026-10').set(admin);
    expect(r.status).toBe(200);
    expect(r.body.graficas).toEqual([1, 2, 3, 4, 5, 6]);
    const l = llamadas();
    expect(l[0]).toBe('retencion.compilar_mes');
    expect(l.filter((n) => n.endsWith('guardar_grafica_mensual'))).toHaveLength(6);
    const i = l.indexOf('graficas.guardar_grafica_mensual');
    expect(String(parametro(i, 'svg'))).toContain('Línea 1 · octubre 2026');
  });

  it('400 con mes inválido', async () => {
    for (const mes of ['2026-13', '2026-1', 'abc']) {
      expect((await request(app).post(`/api/admin/compilaciones/${mes}`).set(admin)).status).toBe(400);
    }
    expect(ejecutarSp).not.toHaveBeenCalled();
  });
});

describe('descargas', () => {
  it('grafica.svg: adjunto SVG', async () => {
    const r = await request(app)
      .get('/api/admin/compilaciones/2026-11/lineas/2/grafica.svg')
      .set(admin)
      .buffer(true)
      .parse((rs, cb) => {
        let t = '';
        rs.setEncoding('utf8');
        rs.on('data', (c) => (t += c));
        rs.on('end', () => cb(null, t));
      });
    expect(r.status).toBe(200);
    expect(r.headers['content-type']).toContain('image/svg+xml');
    expect(r.headers['content-disposition']).toContain('linea-2-2026-11.svg');
    expect(String(r.body).startsWith('<svg')).toBe(true);
    expect(parametro(0, 'linea')).toBe(2);
  });

  it('datos.csv: adjunto con encabezado y filas de lotes', async () => {
    const r = await request(app).get('/api/admin/compilaciones/2026-11/lineas/1/datos.csv').set(admin);
    expect(r.status).toBe(200);
    expect(r.headers['content-type']).toContain('text/csv');
    expect(r.headers['content-disposition']).toContain('linea-1-2026-11.csv');
    expect(r.text.split('\r\n')[0]).toBe('cero,variable,hora,minimo,promedio,maximo,muestras');
    expect(r.text).toContain('CERO-001,TEMPERATURA_MOT,2026-11-03T10:00:00.000Z,40.5,50.25,60,12');
  });

  it('400 con línea o mes inválidos', async () => {
    expect((await request(app).get('/api/admin/compilaciones/2026-11/lineas/7/grafica.svg').set(admin)).status).toBe(400);
    expect((await request(app).get('/api/admin/compilaciones/2026-11/lineas/0/datos.csv').set(admin)).status).toBe(400);
    expect((await request(app).get('/api/admin/compilaciones/2026-1/lineas/1/datos.csv').set(admin)).status).toBe(400);
  });
});

describe('generador SVG', () => {
  const svg = generarSvg({
    mes: '2026-11',
    linea: 3,
    tramos: TRAMOS,
    puntos: HORAS.map((h) => ({ variable: h.variable_codigo, nombre: h.variable_nombre, unidad: h.unidad, hora: h.hora, minimo: h.minimo, promedio: h.promedio, maximo: h.maximo })),
  });

  it('título, paneles por variable, franjas, eje de días y leyenda', () => {
    expect(svg).toContain('Línea 3 · noviembre 2026');
    expect(svg.match(/class="panel"/g)).toHaveLength(2);
    expect(svg).toContain('class="banda"');
    expect(svg).toContain('class="promedio"');
    expect(svg).toContain('class="franjas"');
    expect(svg).toContain('class="eje-dias"');
    expect(svg).toContain('class="leyenda"');
    expect(svg).toContain('>30</text>');
    expect(svg.endsWith('</svg>')).toBe(true);
  });

  it('escapa el XML del producto', () => {
    expect(svg).toContain('Porcelanato &lt;A&gt;');
    expect(svg).not.toContain('<A>');
  });

  it('mes sin datos sigue siendo un SVG válido', () => {
    const vacio = generarSvg({ mes: '2026-02', linea: 1, puntos: [], tramos: [] });
    expect(vacio).toContain('Sin datos en este mes');
    expect(vacio).toContain('>28</text>');
  });

  it('título y escala', () => {
    expect(titulo('2026-12', 6)).toBe('Línea 6 · diciembre 2026');
    const e = escalaY(41, 63);
    expect(e.min).toBeLessThanOrEqual(41);
    expect(e.max).toBeGreaterThanOrEqual(63);
    expect(escalaY(5, 5).max).toBeGreaterThan(escalaY(5, 5).min);
  });
});

describe('CSV', () => {
  it('encabezado, coma, punto decimal y comillas', () => {
    const csv = generarCsv(
      [{ cero: 'C,1', variable: 'V"x', hora: new Date('2026-11-01T00:00:00Z'), minimo: 1.5, promedio: null, maximo: 2, muestras: 3 }],
      [{ lote: 'LT-1', producto: 'P', formato: null, desde: new Date('2026-11-01T00:00:00Z'), hasta: new Date('2026-11-02T00:00:00Z') }],
    );
    const l = csv.split('\r\n');
    expect(l[1]).toBe('"C,1","V""x",2026-11-01T00:00:00.000Z,1.5,,2,3');
    expect(l[3]).toBe('lote,producto,formato,desde,hasta');
    expect(l[4]).toBe('LT-1,P,,2026-11-01T00:00:00.000Z,2026-11-02T00:00:00.000Z');
  });
});

describe('tarea diaria', () => {
  it('mes anterior en hora de Colombia', () => {
    expect(mesAnterior(new Date('2026-12-02T12:00:00Z'))).toBe('2026-11');
    expect(mesAnterior(new Date('2027-01-01T02:00:00Z'))).toBe('2026-11'); // aún 31/12 en Colombia
    expect(mesAnterior(new Date('2027-01-01T06:00:00Z'))).toBe('2026-12');
  });

  it('compila el mes que falta, genera las gráficas y llama a la purga', async () => {
    const r = await tareaDiaria(new Date('2026-12-02T12:00:00Z'));
    expect(r).toMatchObject({ mes: '2026-11', compilado: true });
    const l = llamadas();
    expect(l).toContain('retencion.compilar_mes');
    expect(l.filter((n) => n.endsWith('guardar_grafica_mensual'))).toHaveLength(6);
    expect(l[l.length - 1]).toBe('retencion.ejecutar_purga');
  });

  it('si el mes ya está compilado con sus gráficas, solo purga', async () => {
    const r = await tareaDiaria(new Date('2026-11-05T12:00:00Z'));
    expect(r).toMatchObject({ mes: '2026-10', compilado: false });
    expect(llamadas()).toEqual(['retencion.listar_compilaciones', 'retencion.ejecutar_purga']);
    expect(parametro(1, 'forzar')).toBe(false);
  });
});
