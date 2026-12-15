import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import { ReglaError } from '../../identity/identity.repository';
import { TAB_SEC } from '../tablas.catalogo';

const { leerConteos, leerColumnas, leerFilas, leerParametros, guardarParametro, abrirTransaccion, leerOpciones, leerPreciosMatriz, leerIva, leerFilasEditables } = vi.hoisted(() => ({
  leerFilasEditables: vi.fn(),
  abrirTransaccion: vi.fn(),
  leerOpciones: vi.fn(),
  leerPreciosMatriz: vi.fn(),
  leerIva: vi.fn(),
  leerConteos: vi.fn(),
  leerColumnas: vi.fn(),
  leerFilas: vi.fn(),
  leerParametros: vi.fn(),
  guardarParametro: vi.fn(),
}));
vi.mock('../admin-tablas.repository', async (orig) => ({
  ...(await orig<typeof import('../admin-tablas.repository')>()),
  leerConteos, leerColumnas, leerFilas, leerParametros, guardarParametro, abrirTransaccion, leerOpciones, leerPreciosMatriz, leerIva, leerFilasEditables,
}));

const ADMIN_ID = '11111111-1111-1111-1111-111111111111';
const app = createApp();
const auth = (rol: string[]) => ({
  Authorization: `Bearer ${jwt.sign({ userId: ADMIN_ID, username: 'adm', email: null, rol }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`,
});
const admin = auth(['ADMINISTRADOR']);
const cuerpo = { clave: 'PORCENTAJE_EVENTO', ambito: 'GLOBAL', ambitoId: null, valor: '5', vigenteDesde: null, motivo: 'Ajuste acordado con planta' };

beforeEach(() => {
  leerConteos.mockReset().mockResolvedValue([{ tabla: 'Usuarios', filas: 4 }, { tabla: 'Motores', filas: '12' }]);
  leerColumnas.mockReset().mockResolvedValue([
    { nombre: 'usuario_id', tipo: 'uniqueidentifier', nula: 0, es_clave: 1 },
    { nombre: 'username', tipo: 'varchar', nula: 0, es_clave: 0 },
    { nombre: 'password_hash', tipo: 'nvarchar', nula: 0, es_clave: 0 },
    { nombre: 'Token_Reset', tipo: 'nvarchar', nula: 1, es_clave: 0 },
    { nombre: 'creado_en', tipo: 'datetime2', nula: 0, es_clave: 0 },
    { nombre: 'sello', tipo: 'varbinary', nula: 1, es_clave: 0 },
  ]);
  leerFilas.mockReset().mockResolvedValue([['u-1', 'adm', new Date('2026-12-01T05:00:00Z'), Buffer.from([1])]]);
  leerParametros.mockReset().mockResolvedValue([
    { parametro_num: 3, clave: 'X', valor: '1', ambito: 'GLOBAL', ambito_id: null, vigente_desde: new Date('2026-12-01T05:00:00Z'), vigente_hasta: null, motivo: 'm', cambiado_por: 'adm' },
  ]);
  guardarParametro.mockReset().mockResolvedValue(undefined);
  leerOpciones.mockReset().mockResolvedValue([{ valor: '1', etiqueta: 'Uno' }]);
  leerPreciosMatriz.mockReset().mockResolvedValue([
    { producto_id: 1, formato_id: 2, producto: 'Kalahari Beige', formato: '60×60', calidad: 'PRIMERA', calidad_activa: true, cop_m2: 45000, desde: new Date('2026-12-01T00:00:00Z'), hasta: null },
    { producto_id: 1, formato_id: 2, producto: 'Kalahari Beige', formato: '60×60', calidad: 'TERCERA', calidad_activa: false, cop_m2: null, desde: null, hasta: null },
  ]);
  leerIva.mockReset().mockResolvedValue('19');
  leerFilasEditables.mockReset().mockResolvedValue([]);
  abrirTransaccion.mockReset();
});

describe('seguridad', () => {
  it('401 sin sesión y 403 para otros roles en los 4 endpoints', async () => {
    for (const [m, u] of [['get', '/api/admin/tablas'], ['get', '/api/admin/tablas/Usuarios'], ['get', '/api/admin/parametros'], ['post', '/api/admin/parametros']] as const) {
      expect((await request(app)[m](u)).status).toBe(401);
      expect((await request(app)[m](u).set(auth(['TECNICO']))).status).toBe(403);
    }
    expect(leerFilas).not.toHaveBeenCalled();
    expect(guardarParametro).not.toHaveBeenCalled();
  });
});

describe('GET /api/admin/tablas', () => {
  it('catálogo: 8 sectores, las 65 tablas v2 de la lista blanca y conteos', async () => {
    const r = await request(app).get('/api/admin/tablas').set(admin);
    expect(r.status).toBe(200);
    expect(r.body.sectores).toHaveLength(8);
    const tablas = r.body.sectores.flatMap((s: { tablas: unknown[] }) => s.tablas);
    expect(tablas).toHaveLength(TAB_SEC.flatMap((s) => s[2]).length);
    expect(tablas).toHaveLength(65);
    expect(tablas.find((t: { tabla: string }) => t.tabla === 'Motores')).toMatchObject({ edicion: 'VAE', vaciaPermitida: false, filas: 12 });
    expect(tablas.find((t: { tabla: string }) => t.tabla === 'Roles').filas).toBeNull();
    const con = tablas.filter((t: { conEditor: boolean }) => t.conEditor).map((t: { tabla: string }) => t.tabla).sort();
    expect(con).toEqual(['AsignacionesEquipo', 'CalendarioSistemas', 'CapacidadFormato', 'Catalogos', 'Cajas', 'CausasParo', 'CodigosFalla', 'Componentes', 'CostosUnitarios',
      'Equipos', 'FuncionesMotor', 'Inversores', 'LecturasMedidorEnergia', 'MapaRegistrosInversor', 'ModelosInversor', 'Motores', 'MovimientosEquipo', 'Parametros', 'Plantas',
      'PlanesMantenimiento', 'PreciosProducto', 'PreciosRepuesto', 'ProduccionFormatos', 'ProduccionProductos', 'PuntosAcceso', 'Repuestos', 'Roles', 'Secciones', 'Sistemas',
      'Sondas', 'TiposEquipo', 'Tramos', 'Ubicaciones', 'Umbrales', 'Usuarios', 'Balizas'].sort());
  });
});

describe('GET /api/admin/tablas/:tabla', () => {
  it('tabla fuera de la lista blanca → 404 sin tocar la base', async () => {
    for (const t of ['sys.objects', 'Mediciones', 'Nodos', 'MedidoresEnergia', 'Usuarios%3BDROP', 'usuarios']) {
      expect((await request(app).get(`/api/admin/tablas/${t}`).set(admin)).status).toBe(404);
    }
    expect(leerColumnas).not.toHaveBeenCalled();
    expect(leerFilas).not.toHaveBeenCalled();
  });

  it('excluye columnas sensibles y normaliza valores', async () => {
    const r = await request(app).get('/api/admin/tablas/Usuarios').set(admin);
    expect(r.status).toBe(200);
    expect(r.body.columnas.map((c: { nombre: string }) => c.nombre)).toEqual(['usuario_id', 'username', 'creado_en', 'sello']);
    expect(r.body.columnas[0]).toEqual({ nombre: 'usuario_id', tipo: 'uniqueidentifier', nula: false, esClave: true });
    expect(r.body.filas).toEqual([['u-1', 'adm', '2026-12-01T05:00:00.000Z', '(binario)']]);
    expect(r.body.total).toBe(4);
    expect(r.body.limite).toBe(200);
  });

  it('el SELECT dinámico excluye las sensibles y usa QUOTENAME', async () => {
    const { SQL_FILAS, PATRONES_SENSIBLES } = await import('../admin-tablas.repository');
    for (const p of PATRONES_SENSIBLES) expect(SQL_FILAS).toContain(`NOT LIKE '%${p}%'`);
    expect(SQL_FILAS).toContain('QUOTENAME(@tabla)');
    expect(SQL_FILAS).toContain('QUOTENAME(c.COLUMN_NAME)');
    expect(SQL_FILAS).toContain("TABLE_SCHEMA = 'v2'");
    expect(SQL_FILAS).toContain('FROM v2.');
    expect(SQL_FILAS).not.toContain('dbo');
  });

  it('límite acotado a 1–500, por defecto 200', async () => {
    for (const [q, esperado] of [['', 200], ['?limite=9999', 500], ['?limite=0', 1], ['?limite=-5', 1], ['?limite=abc', 200], ['?limite=50', 50]] as const) {
      leerFilas.mockClear();
      const r = await request(app).get(`/api/admin/tablas/Usuarios${q}`).set(admin);
      expect(r.status).toBe(200);
      expect(r.body.limite).toBe(esperado);
      expect(leerFilas).toHaveBeenCalledWith('Usuarios', esperado);
    }
  });
});

describe('parámetros', () => {
  it('GET: vigentes por defecto, todos=1 trae el historial, filtro de ámbito validado', async () => {
    const r = await request(app).get('/api/admin/parametros').set(admin);
    expect(r.status).toBe(200);
    expect(leerParametros).toHaveBeenLastCalledWith(null, null, false);
    expect(r.body.filas[0]).toEqual({
      id: 3, clave: 'X', valor: '1', ambito: 'GLOBAL', ambitoId: null,
      vigenteDesde: '2026-12-01T05:00:00.000Z', vigenteHasta: null, motivo: 'm', cambiadoPor: 'adm',
    });
    await request(app).get('/api/admin/parametros?ambito=linea&ambitoId=L1&todos=1').set(admin);
    expect(leerParametros).toHaveBeenLastCalledWith('LINEA', 'L1', true);
    expect((await request(app).get('/api/admin/parametros?ambito=NOPE').set(admin)).status).toBe(400);
  });

  it('POST valida clave, ámbito, GLOBAL/ambitoId, valor y motivo ≥ 10', async () => {
    const malos = [
      { ...cuerpo, clave: '' }, { ...cuerpo, clave: 'a b;--' }, { ...cuerpo, ambito: 'XX' },
      { ...cuerpo, ambitoId: 'L1' }, { ...cuerpo, ambito: 'LINEA', ambitoId: null },
      { ...cuerpo, valor: '' }, { ...cuerpo, motivo: 'corto' }, { ...cuerpo, vigenteDesde: 'no-fecha' },
    ];
    for (const b of malos) expect((await request(app).post('/api/admin/parametros').set(admin).send(b)).status).toBe(400);
    expect(guardarParametro).not.toHaveBeenCalled();
  });

  it('POST SOBRECARGA_CORTE_MIN: solo entero de 5 a 1440 y ámbito GLOBAL', async () => {
    const corte = { ...cuerpo, clave: 'SOBRECARGA_CORTE_MIN' };
    for (const valor of ['4', '1441', '30.5', 'abc', '-10', '0']) {
      const r = await request(app).post('/api/admin/parametros').set(admin).send({ ...corte, valor });
      expect(r.status).toBe(400);
      expect(r.body.error).toContain('entre 5 y 1440');
    }
    const lin = await request(app).post('/api/admin/parametros').set(admin).send({ ...corte, valor: '60', ambito: 'LINEA', ambitoId: 'L1' });
    expect(lin.status).toBe(400);
    expect(lin.body.error).toContain('GLOBAL');
    expect(guardarParametro).not.toHaveBeenCalled();
    for (const valor of ['5', '60', '1440']) expect((await request(app).post('/api/admin/parametros').set(admin).send({ ...corte, valor })).status).toBe(200);
    expect(guardarParametro).toHaveBeenCalledTimes(3);
  });

  it('POST guarda con el usuario de la sesión y devuelve vigentes', async () => {
    const r = await request(app).post('/api/admin/parametros').set(admin).send({ ...cuerpo, ambito: 'linea', ambitoId: 'L1', vigenteDesde: '2026-12-10T05:00:00Z' });
    expect(r.status).toBe(200);
    expect(guardarParametro).toHaveBeenCalledWith(
      ADMIN_ID,
      expect.objectContaining({ clave: 'PORCENTAJE_EVENTO', ambito: 'LINEA', ambitoId: 'L1', valor: '5', vigenteDesde: new Date('2026-12-10T05:00:00Z') }),
      expect.anything(),
    );
    expect(leerParametros).toHaveBeenLastCalledWith(null, null, false);
    expect(r.body.filas).toHaveLength(1);
  });

  it('POST mapea errores del procedimiento (400/403/404) con su mensaje', async () => {
    for (const s of [400, 403, 404]) {
      guardarParametro.mockRejectedValueOnce(new ReglaError(s, `Mensaje ${s}`));
      const r = await request(app).post('/api/admin/parametros').set(admin).send(cuerpo);
      expect(r.status).toBe(s);
      expect(r.body).toEqual({ error: `Mensaje ${s}` });
    }
  });
});

describe('esquema v2: editores de Tablas', () => {
  const tx = () => {
    const t = { ejecutar: vi.fn().mockResolvedValue(undefined), commit: vi.fn().mockResolvedValue(undefined), rollback: vi.fn().mockResolvedValue(undefined) };
    abrirTransaccion.mockResolvedValue(t);
    return t;
  };
  type Tx = ReturnType<typeof tx>;
  const motivo = 'Cambio acordado con planta';
  const sp = (t: Tx, i = 0) => t.ejecutar.mock.calls[i][0] as string;
  const par = (t: Tx, n: string, i = 0) => (t.ejecutar.mock.calls[i][1] as [string, unknown, unknown][]).find((x) => x[0] === n)?.[2];
  const nombres = (t: Tx, i = 0) => (t.ejecutar.mock.calls[i][1] as [string, unknown, unknown][]).map((x) => x[0]);
  const post = (tabla: string, fila: Record<string, unknown>) => request(app).post(`/api/admin/tablas/${tabla}/filas`).set(admin).send({ filas: [fila], motivo });
  const put = (tabla: string, id: string | number, valores: Record<string, unknown>) => request(app).put(`/api/admin/tablas/${tabla}/filas/${id}`).set(admin).send({ valores, motivo });
  const lectura = { medidor_codigo: 'M-01', alcance: 'LINEA', sistema_id: '3', periodo_desde: '2026-11-01', periodo_hasta: '2026-11-30', kwh: 1200.5, fuente: 'FACTURA' };

  it('401 sin sesión y 403 sin rol en las 3 rutas', async () => {
    for (const [m, u] of [['get', '/api/admin/tablas/CostosUnitarios/formulario'], ['post', '/api/admin/tablas/CostosUnitarios/filas'], ['put', '/api/admin/tablas/Plantas/filas/1']] as const) {
      expect((await request(app)[m](u)).status).toBe(401);
      expect((await request(app)[m](u).set(auth(['TECNICO']))).status).toBe(403);
    }
    expect(abrirTransaccion).not.toHaveBeenCalled();
  });

  it('formulario: 404 sin editor y para los formularios retirados; campos, opciones y precios', async () => {
    for (const t of ['Permisos', 'NoExiste', 'MedidoresEnergia', 'Nodos', 'AsignacionNodoCaja', 'TiposComponente', 'Personal', 'PerfilesEquipo', 'TarifasEnergia', 'Lineas']) {
      expect((await request(app).get(`/api/admin/tablas/${t}/formulario`).set(admin)).status).toBe(404);
    }
    const m = await request(app).get('/api/admin/tablas/LecturasMedidorEnergia/formulario').set(admin);
    expect(m.status).toBe(200);
    expect(m.body.edicion).toBe('H');
    expect(m.body.campos.find((c: { nombre: string }) => c.nombre === 'alcance').opciones.map((o: { valor: string }) => o.valor)).toEqual(['LINEA', 'AREA', 'PLANTA']);
    expect(m.body.campos.find((c: { nombre: string }) => c.nombre === 'sistema_id').opciones).toEqual([{ valor: '1', etiqueta: 'Uno' }]);
    expect(m.body.campos[0]).not.toHaveProperty('sql');
    const p = await request(app).get('/api/admin/tablas/PreciosProducto/formulario').set(admin);
    expect(p.body.ivaPct).toBe(19);
    expect(p.body.precios[0]).toEqual({ productoId: 1, formatoId: 2, productoFormato: 'Kalahari Beige 60×60', calidad: 'PRIMERA', calidadActiva: true, copM2: 45000, desde: '2026-12-01', hasta: null });
    expect(p.body.precios[1]).toMatchObject({ calidad: 'TERCERA', calidadActiva: false, copM2: null });
    expect(p.body.filasEditables).toBeUndefined();
  });

  it('400: motivo corto, campo desconocido, obligatorio faltante, tipos y fecha; sin tocar la base', async () => {
    const url = '/api/admin/tablas/LecturasMedidorEnergia/filas';
    const malos = [
      { filas: [lectura], motivo: 'corto' },
      { filas: [{ ...lectura, inventado: 1 }], motivo },
      { filas: [{ ...lectura, kwh: undefined }], motivo },
      { filas: [{ ...lectura, kwh: 'abc' }], motivo },
      { filas: [{ ...lectura, medidor_codigo: undefined }], motivo },
      { filas: [{ ...lectura, periodo_desde: '01/11/2026' }], motivo },
      { filas: [{ ...lectura, periodo_hasta: '2026-02-31' }], motivo },
      { filas: [{ ...lectura, fuente: 'OTRA' }], motivo },
      { filas: [], motivo },
    ];
    for (const b of malos) {
      const r = await request(app).post(url).set(admin).send(b);
      expect(r.status).toBe(400);
      expect(typeof r.body.error).toBe('string');
    }
    expect((await post('CostosUnitarios', { cop_kwh: 700, desde: '2026-12-01', fuente: 'Factura', es_estimado: 'quizá' })).status).toBe(400);
    expect(abrirTransaccion).not.toHaveBeenCalled();
  });

  it('POST LecturasMedidorEnergia: varias filas en una transacción con medidor_codigo, alcance y sistema_id numérico', async () => {
    const t = tx();
    const r = await request(app).post('/api/admin/tablas/LecturasMedidorEnergia/filas').set(admin).send({ filas: [lectura, lectura], motivo: `  ${motivo}  ` });
    expect(r.status).toBe(200);
    expect(r.body).toEqual({ guardadas: 2 });
    expect(sp(t)).toBe('dbo.sp_vx_medidor_lectura_registrar_v2');
    expect(par(t, 'actor_id')).toBe(ADMIN_ID);
    expect(par(t, 'motivo')).toBe(motivo);
    expect(par(t, 'medidor_codigo')).toBe('M-01');
    expect(par(t, 'alcance')).toBe('LINEA');
    expect(par(t, 'sistema_id')).toBe(3);
    expect(nombres(t)).not.toContain('medidor_id');
    expect(par(t, 'periodo_desde')).toEqual(new Date('2026-11-01T00:00:00Z'));
    expect(t.commit).toHaveBeenCalledTimes(1);
    expect(t.rollback).not.toHaveBeenCalled();
  });

  it('POST: la 2.ª fila falla → rollback, nada se confirma y el error dice «Fila 2»', async () => {
    const t = tx();
    t.ejecutar.mockResolvedValueOnce(undefined).mockRejectedValueOnce(new ReglaError(409, 'Ya hay una lectura en ese periodo.'));
    const r = await request(app).post('/api/admin/tablas/LecturasMedidorEnergia/filas').set(admin).send({ filas: [lectura, lectura, lectura], motivo });
    expect(r.status).toBe(409);
    expect(r.body).toEqual({ error: 'Fila 2: Ya hay una lectura en ese periodo.' });
    expect(t.ejecutar).toHaveBeenCalledTimes(2);
    expect(t.rollback).toHaveBeenCalledTimes(1);
    expect(t.commit).not.toHaveBeenCalled();
  });

  it('mapea 400/403/404/409 del procedimiento con su mensaje (PreciosRepuesto, repuesto_id numérico)', async () => {
    for (const s of [400, 403, 404, 409]) {
      const t = tx();
      t.ejecutar.mockRejectedValueOnce(new ReglaError(s, `Mensaje ${s}`));
      const r = await post('PreciosRepuesto', { repuesto_id: 5, cop_unidad: 12000, desde: '2026-12-01', fuente: 'Cotización', planta_num: '1' });
      expect(r.status).toBe(s);
      expect(r.body).toEqual({ error: `Fila 1: Mensaje ${s}` });
      expect(sp(t)).toBe('dbo.sp_vx_precio_repuesto_guardar_v2');
      expect(par(t, 'repuesto_id')).toBe(5);
      expect(par(t, 'planta_num')).toBe(1);
    }
  });

  it('CostosUnitarios: con COP/kWh = tarifa (franja UNICA), con concepto = costo; ambos o ninguno = 400', async () => {
    let t = tx();
    expect((await post('CostosUnitarios', { cop_kwh: 700, desde: '2026-12-01', fuente: 'Factura' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_tarifa_energia_guardar_v2');
    expect(par(t, 'cop_kwh')).toBe(700);
    expect(par(t, 'franja')).toBe('UNICA');
    expect(nombres(t)).not.toContain('concepto');
    expect(nombres(t)).not.toContain('planta_id');
    t = tx();
    expect((await post('CostosUnitarios', { concepto: 'HORA_TECNICO', valor_cop: 50000, desde: '2026-12-01', fuente: 'RRHH', planta_num: '1' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_costo_unitario_guardar_v2');
    expect(par(t, 'valor_cop')).toBe(50000);
    expect(par(t, 'planta_num')).toBe(1);
    expect(nombres(t)).not.toContain('franja');
    t = tx();
    expect((await post('CostosUnitarios', { cop_kwh: 700, concepto: 'HORA_TECNICO', desde: '2026-12-01', fuente: 'x' })).status).toBe(400);
    expect((await post('CostosUnitarios', { desde: '2026-12-01', fuente: 'x' })).status).toBe(400);
    expect(t.ejecutar).not.toHaveBeenCalled();
  });

  it('PUT: tabla H rechazada (405); sin editor 404; id inválido 400', async () => {
    const t = tx();
    expect((await put('CostosUnitarios', 1, {})).status).toBe(405);
    expect((await put('Permisos', 1, {})).status).toBe(404);
    expect((await put('Plantas', 'abc', { nombre: 'x' })).status).toBe(400);
    expect(t.ejecutar).not.toHaveBeenCalled();
  });
});

describe('esquema v2: Planta y Red', () => {
  const tx = () => {
    const t = { ejecutar: vi.fn().mockResolvedValue(undefined), commit: vi.fn().mockResolvedValue(undefined), rollback: vi.fn().mockResolvedValue(undefined) };
    abrirTransaccion.mockResolvedValue(t);
    return t;
  };
  type Tx = ReturnType<typeof tx>;
  const motivo = 'Cambio acordado con planta';
  const sp = (t: Tx, i = 0) => t.ejecutar.mock.calls[i][0] as string;
  const par = (t: Tx, n: string, i = 0) => (t.ejecutar.mock.calls[i][1] as [string, unknown, unknown][]).find((x) => x[0] === n)?.[2];
  const nombres = (t: Tx, i = 0) => (t.ejecutar.mock.calls[i][1] as [string, unknown, unknown][]).map((x) => x[0]);
  const post = (tabla: string, fila: Record<string, unknown>) => request(app).post(`/api/admin/tablas/${tabla}/filas`).set(admin).send({ filas: [fila], motivo });
  const put = (tabla: string, id: string | number, valores: Record<string, unknown>) => request(app).put(`/api/admin/tablas/${tabla}/filas/${id}`).set(admin).send({ valores, motivo });

  it('conEditor: las 36 tablas con editor del esquema v2 y las retiradas no aparecen', async () => {
    const r = await request(app).get('/api/admin/tablas').set(admin);
    const todas = r.body.sectores.flatMap((s: { tablas: { tabla: string; conEditor: boolean }[] }) => s.tablas);
    const con = todas.filter((t: { conEditor: boolean }) => t.conEditor).map((t: { tabla: string }) => t.tabla);
    expect(con).toHaveLength(36);
    for (const retirada of ['MedidoresEnergia', 'Nodos', 'Dispositivos', 'AsignacionNodoCaja', 'TiposComponente', 'PerfilesEquipo', 'Personal', 'Tomas', 'Lineas', 'Areas']) {
      expect(todas.map((t: { tabla: string }) => t.tabla)).not.toContain(retirada);
    }
  });

  it('formulario: claves marcadas, planta por defecto y filas editables con id numérico', async () => {
    leerFilasEditables.mockResolvedValue([{ id: 2, codigo: 'L2', planta_codigo: 'CUC', numero: 2, nombre: 'Línea 2', area_codigo: 'LINEAS', lado_codigo: null, centro_costo: null, tipo: 'transporte', activo: true }]);
    const r = await request(app).get('/api/admin/tablas/Sistemas/formulario').set(admin);
    expect(r.status).toBe(200);
    expect(r.body.campos.find((c: { nombre: string }) => c.nombre === 'codigo').clave).toBe(true);
    expect(r.body.campos.find((c: { nombre: string }) => c.nombre === 'planta_codigo').porDefecto).toBe('1');
    expect(r.body.campos.map((c: { nombre: string }) => c.nombre)).not.toContain('descripcion');
    expect(r.body.filasEditables[0]).toMatchObject({ id: 2, valores: { codigo: 'L2', numero: 2, area_codigo: 'LINEAS', tipo: 'transporte', activo: true } });
  });

  it('PUT Sistemas: la clave sale de la fila y no del cuerpo; 404 si el id no existe', async () => {
    const t = tx();
    expect((await put('Sistemas', 9, { nombre: 'X' })).status).toBe(404);
    leerFilasEditables.mockResolvedValue([{ id: 2, codigo: 'L2', planta_codigo: 'CUC' }]);
    const r = await put('Sistemas', 2, { codigo: 'HACK', nombre: 'Línea 2', numero: 2, tipo: 'transporte', activo: true });
    expect(r.status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_linea_guardar_v2');
    expect(par(t, 'codigo')).toBe('L2');
    expect(par(t, 'numero')).toBe(2);
    expect(par(t, 'tipo')).toBe('transporte');
  });

  it('Secciones, Tramos, Ubicaciones y Plantas: SP v2, ids numéricos y campos nuevos', async () => {
    let t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 1, codigo: 'LINEAS', planta_codigo: 'CUC' }]);
    expect((await put('Secciones', 1, { nombre: 'Líneas', orden: 2, activo: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_area_guardar_v2');
    expect(par(t, 'orden')).toBe(2);
    expect(nombres(t)).not.toContain('tiene_totalizador');
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 5, codigo: 'T1', linea_codigo: 'L1', planta_codigo: 'CUC' }]);
    expect((await put('Tramos', 5, { nombre: 'Tramo 1', tipo: 'tramo_linea', longitud_m: 12.5, velocidad_nominal_m_min: 40, activo: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_tramo_guardar_v2');
    expect(par(t, 'linea_codigo')).toBe('L1');
    expect(par(t, 'planta_codigo')).toBe('CUC');
    expect(par(t, 'tipo')).toBe('tramo_linea');
    expect(nombres(t)).not.toContain('proceso');
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 8, codigo: 'U1' }]);
    expect((await put('Ubicaciones', 8, { nombre: 'Bodega', tipo_codigo: 'AREA', linea_codigo: '', padre_codigo: '', activa: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_lugar_guardar_v2');
    expect(par(t, 'lugar_id')).toBe(8);
    expect(par(t, 'linea_codigo')).toBe('');
    expect(nombres(t)).not.toContain('caja_codigo');
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 1, codigo: 'CUC' }]);
    expect((await put('Plantas', 1, { nombre: 'Cúcuta', opera_24_7: true, activo: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_planta_guardar_v2');
    expect(nombres(t)).not.toContain('descripcion');
  });

  it('Cajas: PUT con la planta y la clave de la fila, tramo vacío desliga; MAC nueva → nodo_asignar_caja_v2 sin planta', async () => {
    leerFilasEditables.mockResolvedValue([{ id: 4, codigo: 'L1-C01', sistema_codigo: 'L1', planta_codigo: 'CUC', posicion: 1, mac: 'AABBCCDDEEFF' }]);
    let t = tx();
    expect((await put('Cajas', 4, { tramo_codigo: '', observaciones: 'Riel nuevo', activa: true, intervalo_envio_min: 5 })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_caja_guardar_v2');
    expect(par(t, 'sistema_codigo')).toBe('L1');
    expect(par(t, 'posicion')).toBe(1);
    expect(par(t, 'mac')).toBe('AABBCCDDEEFF');
    expect(par(t, 'planta_codigo')).toBe('CUC');
    expect(par(t, 'tramo_codigo')).toBe('');
    expect(par(t, 'intervalo_envio_min')).toBe(5);
    expect(nombres(t)).not.toContain('codigo');
    expect(nombres(t)).not.toContain('mac_nuevo');
    expect((await put('Cajas', 4, { intervalo_envio_min: 2000 })).status).toBe(400);
    t = tx();
    expect((await put('Cajas', 4, { mac_nuevo: '112233445566', confirmar_traslado: true, firmware: '1.2.0' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_nodo_asignar_caja_v2');
    expect(par(t, 'mac')).toBe('112233445566');
    expect(par(t, 'caja_codigo')).toBe('L1-C01');
    expect(par(t, 'confirmar_traslado')).toBe(true);
    expect(nombres(t)).not.toContain('planta_codigo');
    expect(nombres(t)).toContain('motivo');
  });

  it('Cajas POST: sistema, posición y MAC obligatorios; no viajan codigo ni mac_nuevo', async () => {
    const t = tx();
    expect((await post('Cajas', { sistema_codigo: 'L1', posicion: 3 })).status).toBe(400);
    expect((await post('Cajas', { sistema_codigo: 'L1', posicion: 3, mac: 'AABBCCDDEEFF', guardamotor_riel: 'R1' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_caja_guardar_v2');
    expect(par(t, 'guardamotor_riel')).toBe('R1');
    expect(nombres(t)).not.toContain('codigo');
    expect(nombres(t)).not.toContain('confirmar_traslado');
  });

  it('MovimientosEquipo: MOVER manda @nota y inversor_num; ASIGNAR_TOMA manda @motivo; faltantes = 400', async () => {
    let t = tx();
    expect((await post('MovimientosEquipo', { accion: 'MOVER', activo_id: 'CERO-001', inversor_num: '12', motor_id: '3' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_equipo_mover_v2');
    expect(par(t, 'nota')).toBe(motivo);
    expect(nombres(t)).not.toContain('motivo');
    expect(par(t, 'inversor_num')).toBe(12);
    expect(par(t, 'motor_id')).toBe(3);
    expect(par(t, 'tipo_activo')).toBe('EQUIPO');
    expect(par(t, 'fuente')).toBe('MANUAL');
    expect(nombres(t)).not.toContain('inversor_serie');
    t = tx();
    expect((await post('MovimientosEquipo', { accion: 'ASIGNAR_TOMA', serie: 'INV-9', caja_codigo: 'L1-C01', toma_numero: 2, cero_codigo: 'CERO-005', confirmar_traslado: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_inversor_asignar_toma_v2');
    expect(par(t, 'motivo')).toBe(motivo);
    expect(par(t, 'toma_numero')).toBe(2);
    expect(par(t, 'confirmar_traslado')).toBe(true);
    expect(nombres(t)).not.toContain('numero_en_caja');
    t = tx();
    expect((await post('MovimientosEquipo', { accion: 'MOVER', activo_id: 'CERO-001' })).status).toBe(400);
    expect((await post('MovimientosEquipo', { accion: 'ASIGNAR_TOMA', serie: 'INV-9' })).status).toBe(400);
    expect(t.ejecutar).not.toHaveBeenCalled();
  });

  it('PuntosAcceso y Catalogos: las claves salen de la fila', async () => {
    let t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 2, planta_codigo: 'CUC', nombre: 'AP-2' }]);
    expect((await put('PuntosAcceso', 2, { bssid: 'AA:BB:CC:DD:EE:FF', lado_codigo: 'NORTE', activo: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_punto_acceso_guardar_v2');
    expect(par(t, 'nombre')).toBe('AP-2');
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 30, catalogo: 'LADO_PLANTA', codigo: 'NORTE' }]);
    expect((await put('Catalogos', 30, { nombre: 'Norte', orden: '', activo: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_catalogo_valor_guardar_v2');
    expect(par(t, 'catalogo')).toBe('LADO_PLANTA');
    expect(par(t, 'orden')).toBeNull();
  });

  it('TiposEquipo: con grupo = perfil_equipo_guardar_v2; sin grupo al agregar = tipo_equipo_guardar_v2; PUT siempre perfil', async () => {
    let t = tx();
    expect((await post('TiposEquipo', { codigo: 'CERO_TRIPLE', tipo_equipo_codigo: 'CERO', nombre: 'Cero triple', inversores_esperados: 3, funciones: 'BOMBA,AGITADOR' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_perfil_equipo_guardar_v2');
    expect(par(t, 'inversores_esperados')).toBe(3);
    expect(nombres(t)).not.toContain('tomas_esperadas');
    expect(nombres(t)).not.toContain('es_movil');
    t = tx();
    expect((await post('TiposEquipo', { codigo: 'BANDA_NUEVA', nombre: 'Banda', es_movil: false })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_tipo_equipo_guardar_v2');
    expect(par(t, 'es_movil')).toBe(false);
    expect(nombres(t)).not.toContain('funciones');
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 7, codigo: 'CERO_DOBLE', tipo_equipo_codigo: 'CERO' }]);
    expect((await put('TiposEquipo', 7, { nombre: 'Cero doble', motores_esperados: 2, sondas_esperadas: 2, activo: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_perfil_equipo_guardar_v2');
    expect(par(t, 'codigo')).toBe('CERO_DOBLE');
    expect(par(t, 'tipo_equipo_codigo')).toBe('CERO');
    expect(par(t, 'motores_esperados')).toBe(2);
  });
});

describe('esquema v2: Eléctrico', () => {
  const tx = () => {
    const t = { ejecutar: vi.fn().mockResolvedValue(undefined), commit: vi.fn().mockResolvedValue(undefined), rollback: vi.fn().mockResolvedValue(undefined) };
    abrirTransaccion.mockResolvedValue(t);
    return t;
  };
  type Tx = ReturnType<typeof tx>;
  const motivo = 'Cambio acordado con planta';
  const sp = (t: Tx, i = 0) => t.ejecutar.mock.calls[i][0] as string;
  const par = (t: Tx, n: string, i = 0) => (t.ejecutar.mock.calls[i][1] as [string, unknown, unknown][]).find((x) => x[0] === n)?.[2];
  const nombres = (t: Tx, i = 0) => (t.ejecutar.mock.calls[i][1] as [string, unknown, unknown][]).map((x) => x[0]);
  const post = (tabla: string, fila: Record<string, unknown>) => request(app).post(`/api/admin/tablas/${tabla}/filas`).set(admin).send({ filas: [fila], motivo });
  const put = (tabla: string, id: string | number, valores: Record<string, unknown>) => request(app).put(`/api/admin/tablas/${tabla}/filas/${id}`).set(admin).send({ valores, motivo });

  it("MapaRegistrosInversor: 'marca|modelo' se parte en @marca y @modelo; mal formado = 400", async () => {
    const t = tx();
    expect((await post('MapaRegistrosInversor', { modelo_inversor: 'Yaskawa|GA500', variable_codigo: 'CORRIENTE_MOTOR', registro: 'U1-03', escala: 0.01 })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_mapa_registros_guardar_v2');
    expect(par(t, 'marca')).toBe('Yaskawa');
    expect(par(t, 'modelo')).toBe('GA500');
    expect(nombres(t)).not.toContain('modelo_inversor');
    for (const malo of ['GA500', 'a|b|c', '']) {
      expect((await post('MapaRegistrosInversor', { modelo_inversor: malo, variable_codigo: 'X' })).status).toBe(400);
    }
    expect(t.ejecutar).toHaveBeenCalledTimes(1);
  });

  it('CodigosFalla: PUT toma modelo y sigla de la fila', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 4, modelo_inversor: 'Yaskawa|GA500', sigla: 'oC' }]);
    expect((await put('CodigosFalla', 4, { descripcion: 'Sobrecorriente', grupo: 'SOBRECORRIENTE', es_alarma: false })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_codigo_falla_guardar_v2');
    expect(par(t, 'marca')).toBe('Yaskawa');
    expect(par(t, 'sigla')).toBe('oC');
  });

  it('Umbrales: el inversor viaja como inversor_num y solo el id del ámbito', async () => {
    let t = tx();
    expect((await post('Umbrales', { ambito: 'INVERSOR', variable_codigo: 'CORRIENTE_MOTOR', modelo_inversor_id: '2', inversor_num: '14', umbral_max: 30 })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_umbral_inversor_guardar_v2');
    expect(par(t, 'inversor_num')).toBe(14);
    expect(par(t, 'modelo_inversor_id')).toBeNull();
    expect(par(t, 'actor_id')).toBe(ADMIN_ID);
    expect(nombres(t)).not.toContain('inversor_id');
    t = tx();
    await post('Umbrales', { ambito: 'MODELO', variable_codigo: 'CORRIENTE_MOTOR', modelo_inversor_id: '2', inversor_num: '14' });
    expect(par(t, 'modelo_inversor_id')).toBe(2);
    expect(par(t, 'inversor_num')).toBeNull();
  });

  it('Sondas: POST registrar; PUT dar_de_baja → sonda_baja_v2 con el rom de la fila; sin baja → sonda_editar_v2', async () => {
    let t = tx();
    expect((await post('Sondas', { rom: '28FF123456789ABC', alias: 'S1' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_sonda_registrar_v2');
    expect(nombres(t)).not.toContain('dar_de_baja');
    expect((await post('Sondas', { rom: '28FF123456789ABC', dar_de_baja: true })).status).toBe(400);
    leerFilasEditables.mockResolvedValue([{ id: 5, rom: '28FF123456789ABC' }]);
    t = tx();
    expect((await put('Sondas', 5, { rom: 'OTRA', dar_de_baja: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_sonda_baja_v2');
    expect(par(t, 'rom')).toBe('28FF123456789ABC');
    t = tx();
    expect((await put('Sondas', 5, { alias: 'Nueva' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_sonda_editar_v2');
    expect(par(t, 'alias')).toBe('Nueva');
  });

  it('Inversores: POST con caja y posición (sin motor); PUT con la serie de la fila y modbus 1–247', async () => {
    let t = tx();
    expect((await post('Inversores', { serie: 'INV-1', modelo: 'GA500', direccion_modbus: 3, potencia_kw: 2.2, caja_codigo: 'L1-C01', posicion_en_caja: 2 })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_inversor_registrar_v2');
    expect(par(t, 'caja_codigo')).toBe('L1-C01');
    expect(par(t, 'posicion_en_caja')).toBe(2);
    expect(nombres(t)).not.toContain('motor_codigo');
    leerFilasEditables.mockResolvedValue([{ id: 9, serie: 'INV-1' }]);
    t = tx();
    expect((await put('Inversores', 9, { modelo: 'GA500', direccion_modbus: 300 })).status).toBe(400);
    expect((await put('Inversores', 9, { serie: 'OTRA', modelo: 'GA500', direccion_modbus: 5, caja_codigo: 'L2-C01' })).status).toBe(200);
    expect(par(t, 'serie')).toBe('INV-1');
    expect(nombres(t)).not.toContain('caja_codigo');
    expect(nombres(t)).not.toContain('posicion_en_caja');
  });

  it('Motores, FuncionesMotor y ModelosInversor: tipos del SP v2 y claves de la fila', async () => {
    let t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 3, codigo: 'MOT-1' }]);
    expect((await put('Motores', 3, { nombre: 'Bomba', funcion_codigo: 'BOMBA', potencia_kw: 7.5, voltaje_nominal_v: 440, polos: 4, regimen_alterno_json: '{"a":1}', activo: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_motor_guardar_v2');
    expect(par(t, 'codigo')).toBe('MOT-1');
    expect(par(t, 'regimen_alterno_json')).toBe('{"a":1}');
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 2003, tipo_equipo_codigo: 'CERO_DOBLE', codigo: 'BOMBA' }]);
    expect((await put('FuncionesMotor', 2003, { nombre: 'Bomba', activo: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_funcion_motor_guardar_v2');
    expect(par(t, 'tipo_equipo_codigo')).toBe('CERO_DOBLE');
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 1, marca: 'Yaskawa', modelo: 'GA500' }]);
    expect((await put('ModelosInversor', 1, { protocolo: 'MODBUS_RTU', baudios: 9600, paridad: 'N', notas: 'x', activo: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_modelo_inversor_guardar_v2');
    expect(par(t, 'baudios')).toBe(9600);
  });

  it('AsignacionesEquipo: SONDA asigna o desasigna; MOTOR, COMPONENTE y BALIZA retiran con vacío', async () => {
    let t = tx();
    expect((await post('AsignacionesEquipo', { objeto: 'SONDA', rom: '28FF123456789ABC', equipo_codigo: 'CERO-001', funcion_codigo: 'BOMBA' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_sonda_asignar_v2');
    expect(par(t, 'confirmar_traslado')).toBe(false);
    expect(nombres(t)).not.toContain('confirmar_reemplazo');
    t = tx();
    expect((await post('AsignacionesEquipo', { objeto: 'SONDA', rom: '28FF123456789ABC' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_sonda_desasignar_v2');
    expect(nombres(t)).not.toContain('equipo_codigo');
    t = tx();
    expect((await post('AsignacionesEquipo', { objeto: 'MOTOR', motor_codigo: 'MOT-1', equipo_codigo: '' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_motor_guardar_v2');
    expect(par(t, 'codigo')).toBe('MOT-1');
    expect(par(t, 'equipo_codigo')).toBe('');
    t = tx();
    expect((await post('AsignacionesEquipo', { objeto: 'COMPONENTE', componente_id: '12', equipo_codigo: 'CERO-001' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_componente_guardar_v2');
    expect(par(t, 'componente_id')).toBe(12);
    t = tx();
    expect((await post('AsignacionesEquipo', { objeto: 'BALIZA', mac: 'AABBCCDDEEFF' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_baliza_asignar_v2');
    expect(par(t, 'equipo_codigo')).toBe('');
    expect(par(t, 'confirmar_reemplazo')).toBe(false);
    t = tx();
    expect((await post('AsignacionesEquipo', { objeto: 'SONDA' })).status).toBe(400);
    expect((await post('AsignacionesEquipo', { objeto: 'OTRO' })).status).toBe(400);
    expect(t.ejecutar).not.toHaveBeenCalled();
  });

  it('AsignacionesEquipo ROL: equipo y rol obligatorios; la planta la pone el backend solo con sistema; sin AUXILIAR', async () => {
    let t = tx();
    leerOpciones.mockResolvedValue([{ valor: 'CUC', etiqueta: 'Cúcuta' }]);
    expect((await post('AsignacionesEquipo', { objeto: 'ROL', equipo_codigo: 'CERO-001', rol: 'PRINCIPAL', linea_codigo: 'L1' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_equipo_rol_cambiar_v2');
    expect(par(t, 'planta_codigo')).toBe('CUC');
    t = tx();
    expect((await post('AsignacionesEquipo', { objeto: 'ROL', equipo_codigo: 'CERO-001', rol: 'RESERVA' })).status).toBe(200);
    expect(nombres(t)).not.toContain('planta_codigo');
    expect((await post('AsignacionesEquipo', { objeto: 'ROL', equipo_codigo: 'CERO-001', rol: 'AUXILIAR' })).status).toBe(400);
    expect((await post('AsignacionesEquipo', { objeto: 'ROL', rol: 'RESERVA' })).status).toBe(400);
  });
});

describe('esquema v2: Mecánico, Producción y Usuarios', () => {
  const tx = () => {
    const t = { ejecutar: vi.fn().mockResolvedValue(undefined), commit: vi.fn().mockResolvedValue(undefined), rollback: vi.fn().mockResolvedValue(undefined) };
    abrirTransaccion.mockResolvedValue(t);
    return t;
  };
  type Tx = ReturnType<typeof tx>;
  const motivo = 'Cambio acordado con planta';
  const sp = (t: Tx, i = 0) => t.ejecutar.mock.calls[i][0] as string;
  const par = (t: Tx, n: string, i = 0) => (t.ejecutar.mock.calls[i][1] as [string, unknown, unknown][]).find((x) => x[0] === n)?.[2];
  const nombres = (t: Tx, i = 0) => (t.ejecutar.mock.calls[i][1] as [string, unknown, unknown][]).map((x) => x[0]);
  const post = (tabla: string, fila: Record<string, unknown>) => request(app).post(`/api/admin/tablas/${tabla}/filas`).set(admin).send({ filas: [fila], motivo });
  const put = (tabla: string, id: string | number, valores: Record<string, unknown>) => request(app).put(`/api/admin/tablas/${tabla}/filas/${id}`).set(admin).send({ valores, motivo });
  const GUID = '33333333-3333-3333-3333-333333333333';

  it('Equipos: POST con código vacío = NULL, rol y sistema; PUT con la clave de la fila; sin descripcion ni principal', async () => {
    let t = tx();
    expect((await post('Equipos', { tipo_equipo_codigo: 'CERO', nombre: 'Cero nuevo', rol: 'RESERVA', sistema_codigo: 'L1', serie: 'S-1' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_equipo_guardar_v2');
    expect(par(t, 'codigo')).toBeNull();
    expect(par(t, 'rol')).toBe('RESERVA');
    expect(par(t, 'sistema_codigo')).toBe('L1');
    expect(par(t, 'serie')).toBe('S-1');
    for (const viejo of ['linea_codigo', 'num_serie', 'descripcion', 'principal_codigo', 'area_codigo']) expect(nombres(t)).not.toContain(viejo);
    expect((await post('Equipos', { tipo_equipo_codigo: 'CERO', nombre: 'x', rol: 'AUXILIAR' })).status).toBe(400);
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 6, codigo: 'CERO-006', tipo_equipo_codigo: 'CERO' }]);
    expect((await put('Equipos', 6, { nombre: 'Cero 6', rol: 'RESERVA', anio_fabricacion: 2020, activo: true })).status).toBe(200);
    expect(par(t, 'codigo')).toBe('CERO-006');
    expect(nombres(t)).not.toContain('rol');
    expect(par(t, 'anio_fabricacion')).toBe(2020);
  });

  it('Componentes y Repuestos: tipo = repuesto; ids numéricos y @motivo', async () => {
    let t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 12, tipo_componente_codigo: 'IMPELLER', serie: 'IMP-1' }]);
    expect((await put('Componentes', 12, { descripcion: 'Impeller', estado: 'BAJA' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_componente_guardar_v2');
    expect(par(t, 'componente_id')).toBe(12);
    expect(par(t, 'tipo_componente_codigo')).toBe('IMPELLER');
    expect(par(t, 'motivo')).toBe(motivo);
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 40, codigo: 'RP-040' }]);
    expect((await put('Repuestos', 40, { nombre: 'Rodamiento', generico: 'RODAMIENTO', grupo_equipo: 'CERO', tipo_equipo_num: '2', es_serializado: true, activo: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_repuesto_guardar_v2');
    expect(par(t, 'repuesto_id')).toBe(40);
    expect(par(t, 'tipo_equipo_num')).toBe(2);
    expect(par(t, 'es_serializado')).toBe(true);
    for (const viejo of ['tipo_componente', 'tipo_equipo_id', 'perfil_id']) expect(nombres(t)).not.toContain(viejo);
  });

  it('PlanesMantenimiento: POST con dos dueños o ninguno = 400; PUT solo cada_*, condición, vigente_hasta y plan_id', async () => {
    let t = tx();
    const ok = { tipo_equipo_num: '2', base: 'CALENDARIO', cada_dias: 90, vigente_desde: '2026-12-01' };
    expect((await post('PlanesMantenimiento', { ...ok, equipo_num: '5' })).status).toBe(400);
    expect((await post('PlanesMantenimiento', { base: 'HORAS', cada_horas: 2160 })).status).toBe(400);
    expect(t.ejecutar).not.toHaveBeenCalled();
    expect((await post('PlanesMantenimiento', ok)).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_plan_mantenimiento_guardar_v2');
    expect(par(t, 'tipo_equipo_num')).toBe(2);
    expect(nombres(t)).not.toContain('perfil_id');
    expect(nombres(t)).not.toContain('vigente_hasta');
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 11 }]);
    expect((await put('PlanesMantenimiento', 11, { cada_dias: 60, variable_num: '4', limite: 85.5, sentido: 'MAYOR', vigente_hasta: '2027-01-01', equipo_num: '5' })).status).toBe(200);
    expect(par(t, 'plan_id')).toBe(11);
    expect(par(t, 'variable_num')).toBe(4);
    expect(par(t, 'limite')).toBe(85.5);
    expect(nombres(t)).not.toContain('equipo_num');
  });

  it('CausasParo y Balizas: @causa_id / ubicacion_id y pila_fecha', async () => {
    let t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 3, codigo: 'FALLA_MEC' }]);
    expect((await put('CausasParo', 3, { nombre: 'Falla mecánica', grupo: 'FALLA', planificado: false, es_falla: true, activo: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_causa_paro_guardar_v2');
    expect(par(t, 'causa_id')).toBe(3);
    expect(par(t, 'motivo')).toBe(motivo);
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 2, mac: 'AABBCCDDEEFF' }]);
    expect((await put('Balizas', 2, { pila_fecha: '2026-11-01', pila_pct: 80, ubicacion_id: '4', es_referencia: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_baliza_guardar_v2');
    expect(par(t, 'pila_fecha')).toEqual(new Date('2026-11-01T00:00:00Z'));
    expect(par(t, 'ubicacion_id')).toBe(4);
    expect(nombres(t)).not.toContain('lugar_id');
    expect((await put('Balizas', 2, { pila_pct: 120 })).status).toBe(400);
  });

  it('CapacidadFormato y CalendarioSistemas: sistema_id numérico; fechas de Colombia a T05:00:00 UTC y origen MANUAL', async () => {
    let t = tx();
    expect((await post('CapacidadFormato', { sistema_id: '2', formato_id: '3', piezas_min: 18.5, vigente_desde: '2026-12-01' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_capacidad_linea_formato_guardar_v2');
    expect(par(t, 'sistema_id')).toBe(2);
    expect(nombres(t)).not.toContain('linea_id');
    expect((await post('CapacidadFormato', { sistema_id: '2', formato_id: '3', piezas_min: 0 })).status).toBe(400);
    t = tx();
    expect((await post('CalendarioSistemas', { sistema_id: '2', desde: '2026-12-01', hasta: '', estado: 'APAGADA_PROGRAMA' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_calendario_lineas_guardar_v2');
    expect(par(t, 'sistema_id')).toBe(2);
    expect(par(t, 'desde')).toEqual(new Date('2026-12-01T05:00:00Z'));
    expect(par(t, 'hasta')).toBeNull();
    expect(par(t, 'origen')).toBe('MANUAL');
    expect(par(t, 'motivo')).toBe(motivo);
  });

  it('Programas, Lotes y Cierre: solo lectura, formulario 404 y sin editor en el catálogo', async () => {
    const r = await request(app).get('/api/admin/tablas').set(admin);
    const todas = r.body.sectores.flatMap((s: { tablas: { tabla: string; conEditor: boolean; edicion: string }[] }) => s.tablas);
    for (const n of ['ProgramasMensuales', 'ProduccionLotes', 'ProduccionLoteCierre', 'Intervenciones']) {
      expect(todas.find((t: { tabla: string }) => t.tabla === n)).toMatchObject({ edicion: 'V', conEditor: false });
      expect((await request(app).get(`/api/admin/tablas/${n}/formulario`).set(admin)).status).toBe(404);
    }
  });

  it('Roles: formulario VAE con filas (id GUID); POST y PUT con sp_vx_rol_guardar_v2 y @actor_id; PUT manda el @codigo de la fila', async () => {
    leerFilasEditables.mockResolvedValue([{ id: GUID, codigo: 'ING_X', nombre: 'Ing', descripcion: null, activo: true }]);
    const f = await request(app).get('/api/admin/tablas/Roles/formulario').set(admin);
    expect(f.body.edicion).toBe('VAE');
    expect(f.body.filasEditables[0].id).toBe(GUID);
    let t = tx();
    expect((await post('Roles', { codigo: 'NUEVO_ROL', nombre: 'Nuevo' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_rol_guardar_v2');
    expect(par(t, 'actor_id')).toBe(ADMIN_ID);
    t = tx();
    expect((await put('Roles', GUID, { codigo: 'OTRO', nombre: 'Ing 2', activo: false })).status).toBe(200);
    expect(par(t, 'codigo')).toBe('ING_X');
    expect((await put('Roles', 5, { nombre: 'x' })).status).toBe(400);
  });

  it('Usuarios: ficha USUARIO solo edita (POST = 405); TECNICO agrega y edita con personal_guardar_v2', async () => {
    let t = tx();
    expect((await post('Usuarios', { ficha: 'USUARIO', username: 'nuevo', nombre: 'N' })).status).toBe(405);
    expect((await post('Usuarios', {})).status).toBe(405);
    expect(t.ejecutar).not.toHaveBeenCalled();
    expect((await post('Usuarios', { ficha: 'TECNICO', personal_codigo: 'TEC-09', rol_personal: 'MECANICO', especialidad: 'ELECTRICO' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_personal_guardar_v2');
    expect(par(t, 'codigo')).toBe('TEC-09');
    expect(par(t, 'rol')).toBe('MECANICO');
    expect(par(t, 'especialidad')).toBe('ELECTRICO');
    expect((await post('Usuarios', { ficha: 'TECNICO' })).status).toBe(400);
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: GUID, username: 'jperez', personal_codigo: null }]);
    expect((await put('Usuarios', GUID, { nombre: 'Juan', email: '', rol_codigo: 'TECNICO', username: 'otro' })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_usuario_guardar_v2');
    expect(par(t, 'username')).toBe('jperez');
    expect(par(t, 'email')).toBe('');
    expect(par(t, 'activo')).toBeNull();
    expect(par(t, 'actor_id')).toBe(ADMIN_ID);
    expect(nombres(t)).not.toContain('personal_codigo');
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: GUID, username: 'tec09', personal_codigo: 'TEC-09' }]);
    expect((await put('Usuarios', GUID, { ficha: 'TECNICO', especialidad: 'MECANICO', activo: false })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_personal_guardar_v2');
    expect(par(t, 'codigo')).toBe('TEC-09');
    expect(par(t, 'activo')).toBe(false);
  });

  it('Usuarios: errores 50400/50403/50404/50409 del SP salen como 400/403/404/409', async () => {
    leerFilasEditables.mockResolvedValue([{ id: GUID, username: 'jperez', personal_codigo: null }]);
    for (const s of [400, 403, 404, 409]) {
      const t = tx();
      t.ejecutar.mockRejectedValueOnce(new ReglaError(s, `Mensaje ${s}`));
      const r = await put('Usuarios', GUID, { nombre: 'Juan' });
      expect(r.status).toBe(s);
      expect(r.body).toEqual({ error: `Mensaje ${s}` });
    }
  });

  it('ProduccionProductos y ProduccionFormatos: solo nombre/activo y ancho/largo; @producto_id y @formato_id solo al editar', async () => {
    let t = tx();
    expect((await post('ProduccionProductos', { nombre: 'Kalahari Beige', activo: true })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_producto_guardar_v2');
    expect(nombres(t)).not.toContain('producto_id');
    expect(nombres(t)).not.toContain('espesor_mm');
    expect((await post('ProduccionProductos', { nombre: 'X', espesor_mm: 8 })).status).toBe(400);
    t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 4 }]);
    expect((await put('ProduccionProductos', 4, { nombre: 'Beige 2' })).status).toBe(200);
    expect(par(t, 'producto_id')).toBe(4);
    t = tx();
    expect((await post('ProduccionFormatos', { ancho_cm: 60, largo_cm: 60 })).status).toBe(200);
    expect(sp(t)).toBe('dbo.sp_vx_formato_guardar_v2');
    expect(nombres(t)).not.toContain('formato_id');
    expect((await post('ProduccionFormatos', { ancho_cm: 0, largo_cm: 60 })).status).toBe(400);
    expect((await post('ProduccionFormatos', { ancho_cm: 1000, largo_cm: 60 })).status).toBe(400);
    t = tx();
    t.ejecutar.mockRejectedValueOnce(new ReglaError(409, 'Ese formato ya existe.'));
    expect((await put('ProduccionFormatos', 2, { ancho_cm: 60, largo_cm: 60 })).status).toBe(409);
    expect(par(t, 'formato_id')).toBe(2);
  });
});
