import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import { PlantaError } from '../../admin-planta/admin-planta.db';
import { filasDelTexto, partirTsv } from '../programa';

type Fila = Record<string, unknown>;
const res = (...sets: Fila[][]) => ({ recordset: sets[0] ?? [], recordsets: sets });

const { ejecutarSp, verificarPasswordPropia } = vi.hoisted(() => ({ ejecutarSp: vi.fn(), verificarPasswordPropia: vi.fn() }));
vi.mock('../../admin-planta/admin-planta.db', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../../admin-planta/admin-planta.db')>()),
  ejecutarSp,
}));
vi.mock('../../identity/identity.service', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../../identity/identity.service')>()),
  verificarPasswordPropia,
}));

vi.mock('../vista.repository', async (importOriginal) => ({
  ...(await importOriginal<typeof import('../vista.repository')>()),
  leerLote: vi.fn(async (id: number) => ({ codigo: id === 9 ? 'L2-2612-03' : 'L1-2612-01' })),
}));

const app = createApp();
const ACTOR = '11111111-1111-1111-1111-111111111111';
const auth = (rol: string[]) => ({
  Authorization: `Bearer ${jwt.sign({ userId: rol.includes('DIRECTOR_PRODUCCION') ? ACTOR : `22222222-2222-2222-2222-${String(rol.join('').length).padStart(12, '0')}`, username: 'u', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`,
});
const admin = auth(['ADMINISTRADOR']);
const director = auth(['DIRECTOR_PRODUCCION']);

const llamadas = () => ejecutarSp.mock.calls.map((c) => c[0] as string);
const parametro = (i: number, n: string) => (ejecutarSp.mock.calls[i][1] as [string, unknown, unknown][]).find((p) => p[0] === n)?.[2];

beforeEach(() => {
  ejecutarSp.mockReset();
  verificarPasswordPropia.mockReset();
  verificarPasswordPropia.mockResolvedValue(undefined);
  ejecutarSp.mockImplementation(async (nombre: string) => {
    if (nombre.endsWith('confirmar_horas_corridas')) return res([{ confirmadas: 0, sellados: 0 }]);
    if (nombre.endsWith('listar_lotes')) return res([{ lote_id: 1, codigo: 'LT-00001' }], [{ m2_programados: 3200 }]);
    if (nombre.endsWith('obtener_detalle_lote'))
      return res(
        [{ lote_id: 1, codigo: 'LT-00001' }],
        [{ tramo_id: 7, numero: 1 }, { tramo_id: 8, numero: 2 }],
        [
          { tramo_id: 7, caja_codigo: 'L1-C01', cero_codigo: 'CERO-001' },
          { tramo_id: 8, caja_codigo: 'L1-C02', cero_codigo: 'CERO-002' },
        ],
        [],
        [{ m2_programados: 4300.5, piezas: 200, m2_primera: 3050 }],
      );
    if (nombre.endsWith('cargar_programa')) return res([{ filas: 1, validas: 1 }], [{ fila: 2, estado: 'VALIDA' }]);
    if (nombre.endsWith('leer_umbrales_programa')) return res([{ clave: 'PROD_HUECO_MAX_MIN', valor: '15' }]);
    return res([{ ok: 1 }]);
  });
});

describe('seguridad', () => {
  it.each([
    ['get', '/api/produccion/lotes'],
    ['get', '/api/produccion/lotes/1'],
    ['post', '/api/produccion/programa/validar'],
    ['post', '/api/produccion/programa'],
    ['post', '/api/produccion/lotes/1/accion'],
    ['put', '/api/produccion/tramos/1/m2'],
  ] as const)('%s %s: 401 sin sesión y 403 para otros roles', async (m, ruta) => {
    expect((await request(app)[m](ruta)).status).toBe(401);
    expect((await request(app)[m](ruta).set(auth(['CONSULTA']))).status).toBe(403);
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('los ajustes son solo del ADMINISTRADOR', async () => {
    expect((await request(app).get('/api/produccion/config').set(director)).status).toBe(403);
    expect((await request(app).put('/api/produccion/config').set(director)).status).toBe(403);
    expect((await request(app).get('/api/produccion/config').set(admin)).status).toBe(200);
  });
});

describe('GET /lotes', () => {
  it('confirma horas, pasa filtros y devuelve lotes y recuadros', async () => {
    const r = await request(app).get('/api/produccion/lotes?linea=3&estado=en proceso').set(director);
    expect(r.status).toBe(200);
    expect(llamadas()).toEqual(['produccion.confirmar_horas_corridas', 'produccion.listar_lotes']);
    expect(parametro(1, 'linea')).toBe(3);
    expect(parametro(1, 'estado')).toBe('EN_PROCESO');
    expect(r.body).toEqual({ lotes: [{ lote_id: 1, codigo: 'LT-00001' }], recuadros: { m2_programados: 3200 } });
  });

  it('lista aunque falle la confirmación de horas', async () => {
    ejecutarSp.mockImplementationOnce(async () => {
      throw new Error('sin base');
    });
    expect((await request(app).get('/api/produccion/lotes').set(director)).status).toBe(200);
  });

  it('400 con línea o estado inválidos', async () => {
    expect((await request(app).get('/api/produccion/lotes?linea=7').set(director)).status).toBe(400);
    expect((await request(app).get('/api/produccion/lotes?estado=ROTO').set(director)).status).toBe(400);
  });
});

describe('GET /lotes/:id', () => {
  it('reparte la tabla de CEROS en cada tramo', async () => {
    const r = await request(app).get('/api/produccion/lotes/1').set(director);
    expect(r.status).toBe(200);
    expect(r.body.tramos[0].cajas).toEqual([{ caja_codigo: 'L1-C01', cero_codigo: 'CERO-001' }]);
    expect(r.body.tramos[1].cajas).toEqual([{ caja_codigo: 'L1-C02', cero_codigo: 'CERO-002' }]);
  });

  it('devuelve los recuadros del lote (5.º conjunto del procedimiento)', async () => {
    const r = await request(app).get('/api/produccion/lotes/1').set(director);
    expect(r.body.recuadros).toEqual({ m2_programados: 4300.5, piezas: 200, m2_primera: 3050 });
  });

  it('404 del procedimiento y 400 con id inválido', async () => {
    ejecutarSp.mockImplementation(async (n: string) => {
      if (n.endsWith('confirmar_horas_corridas')) return res([{}]);
      throw new PlantaError(404, 'El lote no existe.', null);
    });
    expect((await request(app).get('/api/produccion/lotes/99').set(director)).status).toBe(404);
    expect((await request(app).get('/api/produccion/lotes/abc').set(director)).status).toBe(400);
  });
});

describe('programa pegado desde Excel', () => {
  const texto = 'Producto\tFormato\tLínea\tInicio\tFin\tm²\nDiamante\t60x60\t3\t10/12/2026 06:00\t11/12/2026 18:00\t3.200,5\n';

  it('vista previa: salta el encabezado, no pide clave y no confirma', async () => {
    const r = await request(app).post('/api/produccion/programa/validar').set(director).send({ texto });
    expect(r.status).toBe(200);
    expect(verificarPasswordPropia).not.toHaveBeenCalled();
    expect(parametro(0, 'confirmar')).toBe(false);
    expect(JSON.parse(parametro(0, 'filas') as string)).toEqual([
      { fila: 2, producto: 'Diamante', formato: '60x60', linea: '3', inicio: '10/12/2026 06:00', fin: '11/12/2026 18:00', m2: '3.200,5' },
    ]);
  });

  it('confirmar pide la clave y graba', async () => {
    expect((await request(app).post('/api/produccion/programa').set(director).send({ texto })).status).toBe(400);
    const r = await request(app).post('/api/produccion/programa').set(director).send({ texto, password_actual: 'x' });
    expect(r.status).toBe(200);
    expect(verificarPasswordPropia).toHaveBeenCalledTimes(1);
    expect(parametro(0, 'confirmar')).toBe(true);
  });

  it('400 sin texto o con más de 500 filas, sin pedir la clave', async () => {
    expect((await request(app).post('/api/produccion/programa').set(director).send({ texto: '  ', password_actual: 'x' })).status).toBe(400);
    const mucho = Array.from({ length: 501 }, () => 'A\t60x60\t1\t01/12/2026 06:00\t02/12/2026 06:00\t1').join('\n');
    expect((await request(app).post('/api/produccion/programa/validar').set(director).send({ texto: mucho })).status).toBe(400);
    expect(verificarPasswordPropia).not.toHaveBeenCalled();
  });
});

describe('POST /lotes/:id/accion', () => {
  const ruta = '/api/produccion/lotes/5/accion';
  const nota = 'Cierre del lote completo';

  it('valida la acción y los m² antes de pedir la clave; la nota ya no es obligatoria', async () => {
    expect((await request(app).post(ruta).set(director).send({ accion: 'BORRAR', clave: 'x' })).status).toBe(400);
    expect((await request(app).post(ruta).set(director).send({ accion: 'finalizar', m2_primera: 10, clave: 'x' })).status).toBe(400);
    expect((await request(app).post(ruta).set(director).send({ accion: 'finalizar', m2_primera: 10, m2_segunda: 1, siguiente_modo: 'OTRO', clave: 'x' })).status).toBe(400);
    expect((await request(app).post(ruta).set(director).send({ accion: 'finalizar', m2_primera: 10, m2_segunda: 1, siguiente_modo: 'NUEVO', nuevo_producto_id: 3, clave: 'x' })).status).toBe(400);
    expect((await request(app).post(ruta).set(director).send({ accion: 'iniciar', siguiente_modo: 'PROGRAMADO', clave: 'x' })).status).toBe(400);
    expect(verificarPasswordPropia).not.toHaveBeenCalled();
    expect((await request(app).post(ruta).set(director).send({ accion: 'iniciar' })).status).toBe(400); // sin clave
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('INICIAR: verifica la clave, compone la nota y confirma la hora', async () => {
    const r = await request(app).post(ruta).set(director).send({ accion: 'iniciar', clave: 'x' });
    expect(r.status).toBe(200);
    expect(verificarPasswordPropia).toHaveBeenCalledWith(ACTOR, 'x', expect.anything(), 'REAUTENTICAR');
    expect(llamadas()).toEqual(['produccion.cambiar_estado_lote', 'produccion.confirmar_horas_corridas']);
    expect(parametro(0, 'accion')).toBe('INICIAR');
    expect(String(parametro(0, 'nota'))).toBe('Inicio de lote L1-2612-01');
    expect(parametro(0, 'lote_id')).toBe(5);
    expect(parametro(0, 'actor_id')).toBe(ACTOR);
    expect(parametro(0, 'siguiente_modo')).toBeNull();
  });

  it('nota corta o ausente: el backend la compone (≥ 10); nota válida: se respeta; password_actual sigue sirviendo', async () => {
    await request(app).post(ruta).set(director).send({ accion: 'iniciar', nota: 'corta', password_actual: 'x' });
    expect(String(parametro(0, 'nota')).length).toBeGreaterThanOrEqual(10);
    ejecutarSp.mockClear();
    await request(app).post(ruta).set(director).send({ accion: 'iniciar', nota: '  Arranque del lote  ', clave: 'x' });
    expect(parametro(0, 'nota')).toBe('Arranque del lote');
  });

  it('clave errónea → 401 sin llamar al procedimiento', async () => {
    verificarPasswordPropia.mockRejectedValueOnce(Object.assign(new Error('La contraseña actual no es correcta.'), { status: 403 }));
    const r = await request(app).post(ruta).set(director).send({ accion: 'finalizar', m2_primera: 10, m2_segunda: 1, clave: 'mala' });
    expect(r.status).toBe(401);
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('sin m², el procedimiento los recibe en NULL', async () => {
    await request(app).post(ruta).set(director).send({ accion: 'reanudar', clave: 'x' });
    expect(parametro(0, 'm2_primera')).toBeNull();
    expect(parametro(0, 'm2_rotura')).toBeNull();
  });

  it('FINALIZAR: primera y segunda, rotura NULL, y los datos del siguiente lote', async () => {
    const r = await request(app).post(ruta).set(director).send({
      accion: 'finalizar', nota, m2_primera: '3050', m2_segunda: '60,5', m2_rotura: 99, clave: 'x',
      siguiente_modo: 'otro', siguiente_lote_id: 9, accion_b: 'cancelar',
    });
    expect(r.status).toBe(200);
    expect(parametro(0, 'accion')).toBe('FINALIZAR');
    expect(parametro(0, 'm2_primera')).toBe(3050);
    expect(parametro(0, 'm2_segunda')).toBe(60.5);
    expect(parametro(0, 'm2_rotura')).toBeNull();
    expect(parametro(0, 'siguiente_modo')).toBe('OTRO');
    expect(parametro(0, 'siguiente_lote_id')).toBe(9);
    expect(parametro(0, 'accion_b')).toBe('CANCELAR');
  });

  it('FINALIZAR con lote nuevo', async () => {
    await request(app).post(ruta).set(director).send({
      accion: 'finalizar', m2_primera: 1, m2_segunda: 0, clave: 'x', siguiente_modo: 'NUEVO',
      nuevo_producto_id: 3, nuevo_formato_id: 2, nuevo_m2: 5000, nuevo_umbral: 10,
    });
    expect(parametro(0, 'siguiente_modo')).toBe('NUEVO');
    expect(parametro(0, 'nuevo_producto_id')).toBe(3);
    expect(parametro(0, 'nuevo_formato_id')).toBe(2);
    expect(parametro(0, 'nuevo_m2')).toBe(5000);
    expect(parametro(0, 'nuevo_umbral')).toBe(10);
    expect(String(parametro(0, 'nota'))).toContain('lote nuevo');
  });

  it('cancelar con m²: los envía al procedimiento en la misma llamada', async () => {
    const r = await request(app).post(ruta).set(director).send({ accion: 'cancelar', nota: 'Se cancela el lote', m2_primera: 120, m2_segunda: '5', m2_rotura: 0, clave: 'x' });
    expect(r.status).toBe(200);
    expect(parametro(0, 'accion')).toBe('CANCELAR');
    expect(parametro(0, 'm2_primera')).toBe(120);
    expect(parametro(0, 'm2_segunda')).toBe(5);
    expect(parametro(0, 'm2_rotura')).toBe(0);
  });

  it('409 del procedimiento (otro lote EN PROCESO)', async () => {
    ejecutarSp.mockRejectedValueOnce(new PlantaError(409, 'Hay un lote EN PROCESO en la linea 3', null));
    const r = await request(app).post(ruta).set(director).send({ accion: 'iniciar', clave: 'x' });
    expect(r.status).toBe(409);
    expect(r.body.mensaje).toContain('EN PROCESO');
  });
});

describe('PUT /programa/:id', () => {
  const ruta = '/api/produccion/programa/5';
  const cambios = [{ lote_id: 3, m2_necesidad: 9000, umbral_pct: 8 }];
  const ok = { motivo: 'Se ajustan los m² a producir', cambios, password_actual: 'x' };

  it('valida antes de pedir la clave', async () => {
    for (const b of [
      { ...ok, motivo: 'corto' },
      { motivo: 'Motivo suficiente', password_actual: 'x' },
      { ...ok, cambios: 'texto' },
      { ...ok, cambios: [] },
    ])
      expect((await request(app).put(ruta).set(director).send(b)).status).toBe(400);
    expect((await request(app).put('/api/produccion/programa/abc').set(director).send(ok)).status).toBe(400);
    expect(verificarPasswordPropia).not.toHaveBeenCalled();
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('403 sin rol de producción', async () => {
    expect((await request(app).put(ruta).set(auth(['ING_MANTENIMIENTO'])).send(ok)).status).toBe(403);
  });

  it('pide la clave y solo envía motivo y cambios (m2_necesidad / umbral_pct)', async () => {
    const r = await request(app).put(ruta).set(director).send({ ...ok, fecha_lanzamiento: '2026-12-20', turnos_dia: 2, agregar: [{ producto: 'X' }] });
    expect(r.status).toBe(200);
    expect(verificarPasswordPropia).toHaveBeenCalled();
    expect(llamadas()[0]).toBe('produccion.modificar_programa');
    expect(parametro(0, 'actor_id')).toBe(ACTOR);
    expect(parametro(0, 'programa_id')).toBe(5);
    expect(parametro(0, 'motivo')).toBe('Se ajustan los m² a producir');
    expect(parametro(0, 'cambios')).toBe(JSON.stringify(cambios));
    const nombres = (ejecutarSp.mock.calls[0][1] as [string][]).map((p) => p[0]);
    expect(nombres).toEqual(['actor_id', 'programa_id', 'motivo', 'cambios', 'ip_origen']);
  });

  it('los THROW del procedimiento pasan como HTTP', async () => {
    ejecutarSp.mockRejectedValueOnce(new PlantaError(404, 'El programa no existe', null));
    expect((await request(app).put(ruta).set(director).send(ok)).status).toBe(404);
  });
});

describe('PUT /tramos/:id/m2', () => {
  const ruta = '/api/produccion/tramos/7/m2';

  it('valida, pide la clave y guarda', async () => {
    expect((await request(app).put(ruta).set(director).send({ m2_primera: -1, m2_segunda: 1, m2_rotura: 1, nota: 'Informe de calidad', password_actual: 'x' })).status).toBe(400);
    const r = await request(app).put(ruta).set(director).send({ m2_primera: 3050, m2_segunda: '60', m2_rotura: 42.5, nota: 'Informe de calidad', password_actual: 'x' });
    expect(r.status).toBe(200);
    expect(parametro(0, 'm2_segunda')).toBe(60);
    expect(parametro(0, 'tramo_id')).toBe(7);
  });
});

describe('PUT /config', () => {
  it('cambia un umbral con clave', async () => {
    expect((await request(app).put('/api/produccion/config').set(admin).send({ clave: 'OTRA', valor: 5, password_actual: 'x' })).status).toBe(400);
    const r = await request(app).put('/api/produccion/config').set(admin).send({ clave: 'prod_hueco_max_min', valor: 20, password_actual: 'x' });
    expect(r.status).toBe(200);
    expect(parametro(0, 'clave')).toBe('PROD_HUECO_MAX_MIN');
    expect(parametro(0, 'valor')).toBe('20');
  });
});

describe('texto pegado (TSV)', () => {
  it('parte celdas con comillas, saltos dentro de una celda y filas vacías', () => {
    expect(partirTsv('a\t"b\nc"\td\r\n\r\ne\tf')).toEqual([
      { linea: 1, celdas: ['a', 'b\nc', 'd'] },
      { linea: 4, celdas: ['e', 'f'] },
    ]);
  });

  it('sin encabezado conserva la primera fila y normaliza espacios', () => {
    expect(filasDelTexto(' Diamante  Gris \t60x60\t1\t01/12/2026 06:00\t02/12/2026 06:00\t100')[0]).toMatchObject({
      fila: 1,
      producto: 'Diamante Gris',
      m2: '100',
    });
  });
});

describe('POST /lotes/:id/cierre', () => {
  const ruta = '/api/produccion/lotes/9/cierre';
  const ok = { digitadoPrimera: 90, digitadoSegunda: null, digitadoRotura: 1, finReal: null, motivo: 'Se corrige el conteo de primera', password_actual: 'x' };

  it('401 sin token y 403 sin EDITAR', async () => {
    expect((await request(app).post(ruta).send(ok)).status).toBe(401);
    expect((await request(app).post(ruta).set(auth(['ING_MANTENIMIENTO'])).send(ok)).status).toBe(403);
  });

  it('400 con cuerpo malo, sin gastar la clave', async () => {
    for (const b of [
      { ...ok, motivo: 'corto' },
      { ...ok, digitadoPrimera: -1 },
      { ...ok, digitadoSegunda: 'x' },
      { ...ok, finReal: '18/12/2026' },
    ])
      expect((await request(app).post(ruta).set(director).send(b)).status).toBe(400);
    expect((await request(app).post('/api/produccion/lotes/abc/cierre').set(director).send(ok)).status).toBe(400);
    expect(verificarPasswordPropia).not.toHaveBeenCalled();
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('clave mala: 401/403 y no llama al procedimiento', async () => {
    verificarPasswordPropia.mockRejectedValueOnce(new PlantaError(401, 'Contraseña incorrecta', null));
    const r = await request(app).post(ruta).set(director).send(ok);
    expect(r.status).toBeGreaterThanOrEqual(400);
    expect(ejecutarSp).not.toHaveBeenCalled();
  });

  it('pasa los parámetros exactos al procedimiento y devuelve la versión', async () => {
    ejecutarSp.mockResolvedValueOnce(res([{ lote_id: 9, version: 2 }], [], [], []));
    const r = await request(app).post(ruta).set(director).send({ ...ok, finReal: '2026-12-17' });
    expect(r.status).toBe(200);
    expect(r.body.version).toBe(2);
    expect(llamadas()[0]).toBe('produccion.cerrar_lote');
    expect(parametro(0, 'actor_id')).toBe(ACTOR);
    expect(parametro(0, 'lote_id')).toBe(9);
    expect(parametro(0, 'm2_censado_primera')).toBeUndefined();
    expect(parametro(0, 'm2_digitado_primera')).toBe(90);
    expect(parametro(0, 'm2_digitado_segunda')).toBeNull();
    expect(parametro(0, 'm2_digitado_rotura')).toBe(1);
    expect(parametro(0, 'corrige_motivo')).toBe('Se corrige el conteo de primera');
    expect(parametro(0, 'nota')).toBe('Se corrige el conteo de primera');
    expect(parametro(0, 'fuente')).toBe('DIGITADO');
    expect((parametro(0, 'fin_real') as Date).toISOString()).toBe('2026-12-17T23:59:59.000Z');
  });

  it('sin finReal va NULL; el 409 del procedimiento pasa como HTTP', async () => {
    await request(app).post(ruta).set(director).send(ok);
    expect(parametro(0, 'fin_real')).toBeNull();
    ejecutarSp.mockRejectedValueOnce(new PlantaError(409, 'Solo se cierra un lote TERMINADO.', null));
    const r = await request(app).post(ruta).set(director).send(ok);
    expect(r.status).toBe(409);
    expect(r.body.mensaje).toContain('TERMINADO');
  });
});
