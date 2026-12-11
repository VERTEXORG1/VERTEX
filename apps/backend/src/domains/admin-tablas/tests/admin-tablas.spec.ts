import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import { ReglaError } from '../../identity/identity.repository';
import { TAB_SEC } from '../tablas.catalogo';

const { leerConteos, leerColumnas, leerFilas, leerParametros, guardarParametro, abrirTransaccion, leerOpciones, leerMedidores, leerPreciosMatriz, leerIva, leerFilasEditables } = vi.hoisted(() => ({
  leerFilasEditables: vi.fn(),
  abrirTransaccion: vi.fn(),
  leerOpciones: vi.fn(),
  leerMedidores: vi.fn(),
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
  leerConteos, leerColumnas, leerFilas, leerParametros, guardarParametro, abrirTransaccion, leerOpciones, leerMedidores, leerPreciosMatriz, leerIva, leerFilasEditables,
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
    { param_hist_id: 3, clave: 'X', valor: '1', ambito: 'GLOBAL', ambito_id: null, vigente_desde: new Date('2026-12-01T05:00:00Z'), vigente_hasta: null, motivo: 'm', cambiado_por: 'adm' },
  ]);
  guardarParametro.mockReset().mockResolvedValue(undefined);
  leerOpciones.mockReset().mockResolvedValue([{ valor: '1', etiqueta: 'Uno' }]);
  leerMedidores.mockReset().mockResolvedValue([{ medidor_id: 7, planta_id: 'P', codigo: 'M1', alcance: 'PLANTA', linea_id: null, area_id: null, activo: true }]);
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
  it('catálogo: 8 sectores, todas las tablas de la lista blanca y conteos', async () => {
    const r = await request(app).get('/api/admin/tablas').set(admin);
    expect(r.status).toBe(200);
    expect(r.body.sectores).toHaveLength(8);
    const tablas = r.body.sectores.flatMap((s: { tablas: unknown[] }) => s.tablas);
    expect(tablas).toHaveLength(TAB_SEC.flatMap((s) => s[2]).length);
    expect(tablas).toHaveLength(60);
    expect(tablas.find((t: { tabla: string }) => t.tabla === 'Motores')).toMatchObject({ edicion: 'VAE', vaciaPermitida: false, filas: 12 });
    expect(tablas.find((t: { tabla: string }) => t.tabla === 'Roles').filas).toBeNull();
    const con = tablas.filter((t: { conEditor: boolean }) => t.conEditor).map((t: { tabla: string }) => t.tabla).sort();
    expect(con).toEqual([...['Areas', 'AsignacionNodoCaja', 'CajasInversores', 'CatalogosValores', 'CostosUnitarios', 'LecturasMedidorEnergia', 'Lineas', 'Lugares', 'MedidoresEnergia', 'Nodos', 'ParametrosHistorial', 'PerfilesEquipo', 'Plantas', 'PreciosProducto', 'PreciosRepuesto', 'PuntosAcceso', 'TarifasEnergia', 'TiposEquipo', 'TramosLinea', 'UbicacionesActivo',
      'AsignacionSondaCero', 'CodigosFallaInversor', 'EquipoMotorHistorial', 'FuncionesMotor', 'Inversores', 'MapaRegistrosInversor', 'ModelosInversor', 'Motores', 'Sondas', 'TomaInversorHistorial', 'UmbralesInversor',
      'AsignacionBalizaEquipo', 'Balizas', 'CausasParo', 'Componentes', 'EquipoComponenteHistorial', 'EquipoRolHistorial', 'Equipos', 'Personal', 'PlanesMantenimiento', 'Repuestos', 'TiposComponente',
      'CalendarioLineas', 'CapacidadLineaFormato',
      'Roles', 'Usuarios', 'ProduccionProductos', 'ProduccionFormatos'].sort()].sort());
  });
});

describe('GET /api/admin/tablas/:tabla', () => {
  it('tabla fuera de la lista blanca → 404 sin tocar la base', async () => {
    for (const t of ['sys.objects', 'Auditoria', 'Usuarios%3BDROP', 'usuarios']) {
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

describe('tanda 2c-1: editor de Energía', () => {
  const tx = () => {
    const t = { ejecutar: vi.fn().mockResolvedValue(undefined), commit: vi.fn().mockResolvedValue(undefined), rollback: vi.fn().mockResolvedValue(undefined) };
    abrirTransaccion.mockResolvedValue(t);
    return t;
  };
  const motivo = 'Alta acordada con planta';
  const lectura = { medidor_id: '3', periodo_desde: '2026-11-01', periodo_hasta: '2026-11-30', kwh: 1200.5, fuente: 'FACTURA' };

  it('401 sin sesión y 403 sin rol en las 3 rutas nuevas', async () => {
    for (const [m, u] of [['get', '/api/admin/tablas/TarifasEnergia/formulario'], ['post', '/api/admin/tablas/TarifasEnergia/filas'], ['put', '/api/admin/tablas/MedidoresEnergia/filas/1']] as const) {
      expect((await request(app)[m](u)).status).toBe(401);
      expect((await request(app)[m](u).set(auth(['TECNICO']))).status).toBe(403);
    }
    expect(abrirTransaccion).not.toHaveBeenCalled();
  });

  it('formulario: 404 si la tabla no tiene editor; trae campos, opciones, filas editables y precios', async () => {
    expect((await request(app).get('/api/admin/tablas/Permisos/formulario').set(admin)).status).toBe(404);
    expect((await request(app).get('/api/admin/tablas/NoExiste/formulario').set(admin)).status).toBe(404);
    const m = await request(app).get('/api/admin/tablas/MedidoresEnergia/formulario').set(admin);
    expect(m.status).toBe(200);
    expect(m.body.edicion).toBe('VAE');
    expect(m.body.campos.find((c: { nombre: string }) => c.nombre === 'alcance').opciones.map((o: { valor: string }) => o.valor)).toEqual(['LINEA', 'AREA', 'PLANTA']);
    expect(m.body.campos.find((c: { nombre: string }) => c.nombre === 'linea_id').opciones).toEqual([{ valor: '1', etiqueta: 'Uno' }]);
    expect(m.body.campos[0]).not.toHaveProperty('sql');
    expect(m.body.filasEditables).toEqual([{ id: 7, valores: { codigo: 'M1', alcance: 'PLANTA', planta_id: 'P', linea_id: null, area_id: null, activo: true } }]);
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
    const bool = await request(app).post('/api/admin/tablas/TarifasEnergia/filas').set(admin)
      .send({ filas: [{ planta_id: '11111111-1111-1111-1111-111111111111', cop_kwh: 700, desde: '2026-12-01', fuente: 'Factura', es_estimado: 'quizá' }], motivo });
    expect(bool.status).toBe(400);
    expect(abrirTransaccion).not.toHaveBeenCalled();
  });

  it('POST guarda varias filas en una transacción con actor, motivo y valores tipados', async () => {
    const t = tx();
    const r = await request(app).post('/api/admin/tablas/LecturasMedidorEnergia/filas').set(admin).send({ filas: [lectura, lectura], motivo: `  ${motivo}  ` });
    expect(r.status).toBe(200);
    expect(r.body).toEqual({ guardadas: 2 });
    expect(t.ejecutar).toHaveBeenCalledTimes(2);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_medidor_lectura_registrar');
    const p = t.ejecutar.mock.calls[0][1] as [string, unknown, unknown][];
    expect(p.find((x) => x[0] === 'actor_id')?.[2]).toBe(ADMIN_ID);
    expect(p.find((x) => x[0] === 'motivo')?.[2]).toBe(motivo);
    expect(p.find((x) => x[0] === 'medidor_id')?.[2]).toBe(3);
    expect(p.find((x) => x[0] === 'periodo_desde')?.[2]).toEqual(new Date('2026-11-01T00:00:00Z'));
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

  it('mapea 400/403/404/409 del procedimiento con su mensaje', async () => {
    for (const s of [400, 403, 404, 409]) {
      const t = tx();
      t.ejecutar.mockRejectedValueOnce(new ReglaError(s, `Mensaje ${s}`));
      const r = await request(app).post('/api/admin/tablas/PreciosRepuesto/filas').set(admin)
        .send({ filas: [{ repuesto_id: 5, cop_unidad: 12000, desde: '2026-12-01', fuente: 'Cotización' }], motivo });
      expect(r.status).toBe(s);
      expect(r.body).toEqual({ error: `Fila 1: Mensaje ${s}` });
    }
  });

  it('PUT: tabla H rechazada (405); VAE edita con medidor_id = :id', async () => {
    const t = tx();
    const h = await request(app).put('/api/admin/tablas/TarifasEnergia/filas/1').set(admin).send({ valores: {}, motivo });
    expect(h.status).toBe(405);
    expect((await request(app).put('/api/admin/tablas/Permisos/filas/1').set(admin).send({ valores: {}, motivo })).status).toBe(404);
    expect((await request(app).put('/api/admin/tablas/MedidoresEnergia/filas/abc').set(admin).send({ valores: { codigo: 'M1', alcance: 'PLANTA' }, motivo })).status).toBe(400);
    expect(t.ejecutar).not.toHaveBeenCalled();
    const ok = await request(app).put('/api/admin/tablas/MedidoresEnergia/filas/7').set(admin).send({ valores: { codigo: 'M1', alcance: 'PLANTA', activo: false }, motivo });
    expect(ok.status).toBe(200);
    expect(ok.body).toEqual({ guardadas: 1 });
    const p = t.ejecutar.mock.calls[0][1] as [string, unknown, unknown][];
    expect(p.find((x) => x[0] === 'medidor_id')?.[2]).toBe(7);
    expect(p.find((x) => x[0] === 'activo')?.[2]).toBe(false);
    expect(t.commit).toHaveBeenCalledTimes(1);
  });
});

describe('tanda 2c-2: editor de Planta', () => {
  const tx = () => {
    const t = { ejecutar: vi.fn().mockResolvedValue(undefined), commit: vi.fn().mockResolvedValue(undefined), rollback: vi.fn().mockResolvedValue(undefined) };
    abrirTransaccion.mockResolvedValue(t);
    return t;
  };
  const motivo = 'Cambio acordado con planta';
  const par = (t: ReturnType<typeof tx>, n: string) => (t.ejecutar.mock.calls[0][1] as [string, unknown, unknown][]).find((x) => x[0] === n)?.[2];

  it('conEditor: las 7 tablas con editor y Tomas sin él', async () => {
    const r = await request(app).get('/api/admin/tablas').set(admin);
    const todas = r.body.sectores.flatMap((s: { tablas: { tabla: string; conEditor: boolean }[] }) => s.tablas);
    for (const n of ['Plantas', 'Areas', 'Lineas', 'TramosLinea', 'CajasInversores', 'Lugares', 'UbicacionesActivo']) {
      expect(todas.find((t: { tabla: string }) => t.tabla === n)?.conEditor, n).toBe(true);
    }
    expect(todas.find((t: { tabla: string }) => t.tabla === 'Tomas')?.conEditor).toBe(false);
  });

  it('formulario: claves marcadas, planta por defecto y filas editables en códigos', async () => {
    leerFilasEditables.mockResolvedValue([{ id: 3, codigo: 'L1', planta_codigo: 'CI-CUC', numero: 1, nombre: 'Línea 1', area_codigo: 'LINEAS', lado_codigo: null, centro_costo: null, descripcion: null, activo: true }]);
    const l = await request(app).get('/api/admin/tablas/Lineas/formulario').set(admin);
    expect(l.status).toBe(200);
    expect(l.body.campos[0]).toMatchObject({ nombre: 'codigo', clave: true });
    const pl = l.body.campos.find((c: { nombre: string }) => c.nombre === 'planta_codigo');
    expect(pl).toMatchObject({ clave: true, porDefecto: '1' });
    expect(l.body.filasEditables[0]).toMatchObject({ id: 3, valores: { codigo: 'L1', planta_codigo: 'CI-CUC', lado_codigo: null } });
    const c = await request(app).get('/api/admin/tablas/CajasInversores/formulario').set(admin);
    expect(c.body.campos.filter((x: { clave?: boolean }) => x.clave).map((x: { nombre: string }) => x.nombre)).toEqual(['linea_codigo', 'posicion']);
    const u = await request(app).get('/api/admin/tablas/UbicacionesActivo/formulario').set(admin);
    expect(u.body.edicion).toBe('H');
    expect(u.body.filasEditables).toBeUndefined();
  });

  it('PUT Lineas: la clave sale de la fila y no del cuerpo; 404 si el id no existe', async () => {
    const t = tx();
    expect((await request(app).put('/api/admin/tablas/Lineas/filas/99').set(admin).send({ valores: { nombre: 'X' }, motivo })).status).toBe(404);
    expect(t.ejecutar).not.toHaveBeenCalled();
    leerFilasEditables.mockResolvedValue([{ id: 3, codigo: 'L1', planta_codigo: 'CI-CUC' }]);
    const ok = await request(app).put('/api/admin/tablas/Lineas/filas/3').set(admin).send({ valores: { codigo: 'HACK', planta_codigo: 'OTRA', nombre: 'Línea uno', activo: false }, motivo });
    expect(ok.status).toBe(200);
    expect(leerFilasEditables).toHaveBeenLastCalledWith('Lineas', 3);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_linea_guardar');
    expect(par(t, 'codigo')).toBe('L1');
    expect(par(t, 'planta_codigo')).toBe('CI-CUC');
    expect(par(t, 'nombre')).toBe('Línea uno');
    expect(par(t, 'activo')).toBe(false);
    expect(par(t, 'motivo')).toBe(motivo);
    expect(t.commit).toHaveBeenCalledTimes(1);
  });

  it('PUT Lugares usa lugar_id = :id; Cajas manda la planta de la fila y "" desliga el tramo', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 5, codigo: 'BANCO1' }]);
    await request(app).put('/api/admin/tablas/Lugares/filas/5').set(admin).send({ valores: { nombre: 'Banco 1', tipo_codigo: 'BANCO', tramo_codigo: '' }, motivo });
    expect(par(t, 'lugar_id')).toBe(5);
    expect(par(t, 'codigo')).toBe('BANCO1');
    expect(par(t, 'tramo_codigo')).toBe('');
    expect(par(t, 'padre_codigo')).toBeNull();
    const t2 = tx();
    leerFilasEditables.mockResolvedValue([{ id: 8, linea_codigo: 'L2', planta_codigo: 'CI-CUC', posicion: 4 }]);
    const r = await request(app).put('/api/admin/tablas/CajasInversores/filas/8').set(admin).send({ valores: { tomas: 6, tramo_codigo: '', activa: true }, motivo });
    expect(r.status).toBe(200);
    expect(par(t2, 'linea_codigo')).toBe('L2');
    expect(par(t2, 'posicion')).toBe(4);
    expect(par(t2, 'planta_codigo')).toBe('CI-CUC');
    expect(par(t2, 'tomas')).toBe(6);
  });

  it('POST UbicacionesActivo pasa el motivo como @nota (sin @motivo) y fuente MANUAL por defecto', async () => {
    const t = tx();
    const r = await request(app).post('/api/admin/tablas/UbicacionesActivo/filas').set(admin).send({ filas: [{ tipo_activo: 'EQUIPO', activo_id: 'CERO-01', lugar_id: '4' }], motivo });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_equipo_mover');
    expect(par(t, 'nota')).toBe(motivo);
    expect(par(t, 'motivo')).toBeUndefined();
    expect(par(t, 'lugar_id')).toBe(4);
    expect(par(t, 'fuente')).toBe('MANUAL');
    expect(par(t, 'confianza_pct')).toBeNull();
    const mal = await request(app).post('/api/admin/tablas/CajasInversores/filas').set(admin).send({ filas: [{ linea_codigo: 'L1', posicion: 300 }], motivo });
    expect(mal.status).toBe(400);
  });

  it('Areas: id GUID en PUT (otras tablas siguen numéricas) y filasEditables con id string', async () => {
    const t = tx();
    const g = '3f2b8c1e-5a4d-4e6f-9b7a-1c2d3e4f5a6b';
    expect((await request(app).put('/api/admin/tablas/Areas/filas/7').set(admin).send({ valores: { nombre: 'X' }, motivo })).status).toBe(400);
    expect((await request(app).put(`/api/admin/tablas/Lineas/filas/${g}`).set(admin).send({ valores: { nombre: 'X' }, motivo })).status).toBe(400);
    leerFilasEditables.mockResolvedValue([{ id: g, codigo: 'PASTA', planta_codigo: 'CI-CUC' }]);
    const ok = await request(app).put(`/api/admin/tablas/Areas/filas/${g}`).set(admin).send({ valores: { nombre: 'Pasta' }, motivo });
    expect(ok.status).toBe(200);
    expect(leerFilasEditables).toHaveBeenLastCalledWith('Areas', g);
    expect(par(t, 'codigo')).toBe('PASTA');
    const f = await request(app).get('/api/admin/tablas/Areas/formulario').set(admin);
    expect(f.body.filasEditables[0].id).toBe(g);
  });

  it('UbicacionesActivo: inversor_serie y toma_numero viajan al SP', async () => {
    const t = tx();
    const r = await request(app).post('/api/admin/tablas/UbicacionesActivo/filas').set(admin).send({ filas: [{ tipo_activo: 'EQUIPO', activo_id: 'CERO-01', lugar_id: '4', inversor_serie: 'SN123', toma_numero: 2 }], motivo });
    expect(r.status).toBe(200);
    expect(par(t, 'inversor_serie')).toBe('SN123');
    expect(par(t, 'toma_numero')).toBe(2);
  });
});

describe('tanda 2c-3: editor de Red', () => {
  const tx = () => {
    const t = { ejecutar: vi.fn().mockResolvedValue(undefined), commit: vi.fn().mockResolvedValue(undefined), rollback: vi.fn().mockResolvedValue(undefined) };
    abrirTransaccion.mockResolvedValue(t);
    return t;
  };
  const motivo = 'Cambio acordado con planta';
  const par = (t: ReturnType<typeof tx>, n: string) => (t.ejecutar.mock.calls[0][1] as [string, unknown, unknown][]).find((x) => x[0] === n)?.[2];
  const g = '3f2b8c1e-5a4d-4e6f-9b7a-1c2d3e4f5a6b';

  it('conEditor: Nodos, AsignacionNodoCaja y PuntosAcceso sí; Dispositivos no (formulario 404)', async () => {
    const r = await request(app).get('/api/admin/tablas').set(admin);
    const todas = r.body.sectores.flatMap((s: { tablas: { tabla: string; conEditor: boolean }[] }) => s.tablas);
    for (const n of ['Nodos', 'AsignacionNodoCaja', 'PuntosAcceso']) expect(todas.find((t: { tabla: string }) => t.tabla === n)?.conEditor, n).toBe(true);
    expect(todas.find((t: { tabla: string }) => t.tabla === 'Dispositivos')?.conEditor).toBe(false);
    expect((await request(app).get('/api/admin/tablas/Dispositivos/formulario').set(admin)).status).toBe(404);
  });

  it('formularios: Nodos (mac clave, id GUID), AsignacionNodoCaja (H) y PuntosAcceso', async () => {
    leerFilasEditables.mockResolvedValue([{ id: g, mac: 'AABBCCDDEEFF', nombre: 'N1', tipo: 'CAJA', fecha_instalacion: '2026-12-01', intervalo_envio_min: 5, dispositivo_codigo: 'NODO-1', lugar_id: '4' }]);
    const n = await request(app).get('/api/admin/tablas/Nodos/formulario').set(admin);
    expect(n.status).toBe(200);
    expect(n.body.campos[0]).toMatchObject({ nombre: 'mac', clave: true, obligatorio: true });
    expect(n.body.campos.find((c: { nombre: string }) => c.nombre === 'tipo').opciones.map((o: { valor: string }) => o.valor)).toEqual(['CAJA', 'PILOTO', 'RECEPTOR_BANCO']);
    expect(n.body.filasEditables[0]).toMatchObject({ id: g, valores: { mac: 'AABBCCDDEEFF', lugar_id: '4', dispositivo_codigo: 'NODO-1' } });
    const a = await request(app).get('/api/admin/tablas/AsignacionNodoCaja/formulario').set(admin);
    expect(a.body.edicion).toBe('H');
    expect(a.body.campos.map((c: { nombre: string }) => c.nombre)).toEqual(['mac', 'caja_codigo', 'confirmar_traslado']);
    const p = await request(app).get('/api/admin/tablas/PuntosAcceso/formulario').set(admin);
    expect(p.body.edicion).toBe('VAE');
    expect(p.body.campos.filter((c: { clave?: boolean }) => c.clave).map((c: { nombre: string }) => c.nombre)).toEqual(['planta_codigo', 'nombre']);
    expect(leerOpciones).toHaveBeenCalledWith('dispositivos_nodo');
    expect(leerOpciones).toHaveBeenCalledWith('nodos_caja');
    expect(leerOpciones).toHaveBeenCalledWith('cajas_activas');
  });

  it('PUT Nodos: la mac sale de la fila; lugar "" llega como -1, ausente como NULL; intervalo fuera de rango = 400', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: g, mac: 'AABBCCDDEEFF' }]);
    const ok = await request(app).put(`/api/admin/tablas/Nodos/filas/${g}`).set(admin).send({ valores: { mac: 'HACK', nombre: 'Nodo 1', lugar_id: '', intervalo_envio_min: '10' }, motivo });
    expect(ok.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_nodo_registrar_editar');
    expect(par(t, 'mac')).toBe('AABBCCDDEEFF');
    expect(par(t, 'lugar_id')).toBe(-1);
    expect(par(t, 'intervalo_envio_min')).toBe(10);
    expect(par(t, 'dispositivo_codigo')).toBeNull();
    const t2 = tx();
    await request(app).put(`/api/admin/tablas/Nodos/filas/${g}`).set(admin).send({ valores: { nombre: 'Nodo 1' }, motivo });
    expect(par(t2, 'lugar_id')).toBeNull();
    for (const mal of ['0', '1441', '2.5']) {
      const r = await request(app).put(`/api/admin/tablas/Nodos/filas/${g}`).set(admin).send({ valores: { nombre: 'Nodo 1', intervalo_envio_min: mal }, motivo });
      expect(r.status).toBe(400);
    }
    expect((await request(app).put('/api/admin/tablas/Nodos/filas/7').set(admin).send({ valores: { nombre: 'X' }, motivo })).status).toBe(400);
  });

  it('AsignacionNodoCaja: con caja → asignar_caja; sin caja → retirar_caja (sin caja ni confirmar_traslado)', async () => {
    const t = tx();
    const a = await request(app).post('/api/admin/tablas/AsignacionNodoCaja/filas').set(admin).send({ filas: [{ mac: 'AABBCCDDEEFF', caja_codigo: 'L2-C04', confirmar_traslado: true }], motivo });
    expect(a.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_nodo_asignar_caja');
    expect(par(t, 'caja_codigo')).toBe('L2-C04');
    expect(par(t, 'confirmar_traslado')).toBe(true);
    expect(par(t, 'motivo')).toBe(motivo);
    const t2 = tx();
    const r = await request(app).post('/api/admin/tablas/AsignacionNodoCaja/filas').set(admin).send({ filas: [{ mac: 'AABBCCDDEEFF', caja_codigo: '' }], motivo });
    expect(r.status).toBe(200);
    expect(t2.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_nodo_retirar_caja');
    const nombres = (t2.ejecutar.mock.calls[0][1] as [string][]).map((x) => x[0]);
    expect(nombres).toContain('mac');
    expect(nombres).toContain('motivo');
    expect(nombres).not.toContain('caja_codigo');
    expect(nombres).not.toContain('confirmar_traslado');
  });

  it('PUT PuntosAcceso: planta y nombre salen de la fila (ap_id); ninguna consulta de opciones usa clave_hash', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 2, planta_codigo: 'CI-CUC', nombre: 'AP-2' }]);
    const r = await request(app).put('/api/admin/tablas/PuntosAcceso/filas/2').set(admin).send({ valores: { nombre: 'HACK', bssid: 'AA:BB:CC:DD:EE:FF', lado_codigo: 'IZQ', activo: false }, motivo });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_punto_acceso_guardar');
    expect(par(t, 'nombre')).toBe('AP-2');
    expect(par(t, 'planta_codigo')).toBe('CI-CUC');
    expect(par(t, 'bssid')).toBe('AA:BB:CC:DD:EE:FF');
    expect(par(t, 'activo')).toBe(false);
  });

  it('el SQL de Nodos, PuntosAcceso y las listas nuevas nunca menciona clave_hash', async () => {
    const { SQL_FILAS_EDITABLES_TEST, SQL_OPCIONES_TEST } = await import('../admin-tablas.repository');
    const todo = [SQL_FILAS_EDITABLES_TEST.Nodos, SQL_FILAS_EDITABLES_TEST.PuntosAcceso, SQL_OPCIONES_TEST.nodos_caja, SQL_OPCIONES_TEST.cajas_activas, SQL_OPCIONES_TEST.dispositivos_nodo].join(' ');
    expect(todo).not.toMatch(/clave_hash/i);
  });
});

describe('tanda 2c-4: editor de Parámetros y catálogos', () => {
  const tx = () => {
    const t = { ejecutar: vi.fn().mockResolvedValue(undefined), commit: vi.fn().mockResolvedValue(undefined), rollback: vi.fn().mockResolvedValue(undefined) };
    abrirTransaccion.mockResolvedValue(t);
    return t;
  };
  const motivo = 'Cambio acordado con planta';
  const par = (t: ReturnType<typeof tx>, n: string) => (t.ejecutar.mock.calls[0][1] as [string, unknown, unknown][]).find((x) => x[0] === n)?.[2];
  const g = '3f2b8c1e-5a4d-4e6f-9b7a-1c2d3e4f5a6b';

  it('formularios: CatalogosValores, TiposEquipo y PerfilesEquipo (claves, listas, ids GUID)', async () => {
    leerFilasEditables.mockResolvedValueOnce([{ id: 5, catalogo: 'LADO_PLANTA', codigo: 'IZQ', nombre: 'Izquierda', orden: 1, activo: true }]);
    const c = await request(app).get('/api/admin/tablas/CatalogosValores/formulario').set(admin);
    expect(c.status).toBe(200);
    expect(c.body.edicion).toBe('VAE');
    expect(c.body.campos.map((x: { nombre: string }) => x.nombre)).toEqual(['catalogo', 'codigo', 'nombre', 'orden', 'activo']);
    expect(c.body.campos.filter((x: { clave?: boolean }) => x.clave).map((x: { nombre: string }) => x.nombre)).toEqual(['catalogo', 'codigo']);
    expect(c.body.filasEditables[0]).toMatchObject({ id: 5, valores: { catalogo: 'LADO_PLANTA', orden: 1 } });
    leerFilasEditables.mockResolvedValueOnce([{ id: g, codigo: 'CERO', nombre: 'Cero', descripcion: null, es_movil: true, usa_roles: true, prefijo_codigo: 'CERO-', activo: true }]);
    const t = await request(app).get('/api/admin/tablas/TiposEquipo/formulario').set(admin);
    expect(t.body.campos.map((x: { nombre: string }) => x.nombre)).toEqual(['codigo', 'nombre', 'descripcion', 'es_movil', 'usa_roles', 'prefijo_codigo', 'activo']);
    expect(t.body.campos.find((x: { nombre: string }) => x.nombre === 'es_movil').porDefecto).toBe('true');
    expect(t.body.campos.find((x: { nombre: string }) => x.nombre === 'usa_roles').porDefecto).toBe('false');
    expect(t.body.filasEditables[0]).toMatchObject({ id: g, valores: { codigo: 'CERO', es_movil: true } });
    leerFilasEditables.mockResolvedValueOnce([{ id: g, codigo: 'CERO_SIMPLE', tipo_equipo_codigo: 'CERO', nombre: 'Cero simple', descripcion: null, motores_esperados: 1, sondas_esperadas: 0, tomas_esperadas: 1, funciones: 'A,B', activo: true }]);
    const p = await request(app).get('/api/admin/tablas/PerfilesEquipo/formulario').set(admin);
    expect(p.body.campos.filter((x: { clave?: boolean }) => x.clave).map((x: { nombre: string }) => x.nombre)).toEqual(['codigo', 'tipo_equipo_codigo']);
    expect(p.body.campos.find((x: { nombre: string }) => x.nombre === 'tipo_equipo_codigo')).toMatchObject({ tipo: 'lista', obligatorio: true });
    expect(p.body.filasEditables[0]).toMatchObject({ id: g, valores: { tipo_equipo_codigo: 'CERO', funciones: 'A,B', motores_esperados: 1 } });
    expect(leerOpciones).toHaveBeenCalledWith('tipos_equipo');
  });

  it('PUT TiposEquipo (id GUID): el código sale de la fila; id entero = 400', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: g, codigo: 'CERO' }]);
    const r = await request(app).put(`/api/admin/tablas/TiposEquipo/filas/${g}`).set(admin).send({ valores: { codigo: 'HACK', nombre: 'Cero', es_movil: false, prefijo_codigo: 'C-' }, motivo });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_tipo_equipo_guardar');
    expect(par(t, 'codigo')).toBe('CERO');
    expect(par(t, 'es_movil')).toBe(false);
    expect(par(t, 'usa_roles')).toBe(false);
    expect(par(t, 'descripcion')).toBeNull();
    expect((await request(app).put('/api/admin/tablas/TiposEquipo/filas/7').set(admin).send({ valores: { nombre: 'X' }, motivo })).status).toBe(400);
  });

  it('PUT PerfilesEquipo (id GUID): código y tipo salen de la fila; funciones y tinyint como parámetros', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: g, codigo: 'CERO_SIMPLE', tipo_equipo_codigo: 'CERO' }]);
    const r = await request(app).put(`/api/admin/tablas/PerfilesEquipo/filas/${g}`).set(admin).send({ valores: { codigo: 'HACK', tipo_equipo_codigo: 'OTRO', nombre: 'Cero simple', motores_esperados: '2', funciones: 'A,B' }, motivo });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_perfil_equipo_guardar');
    expect(par(t, 'codigo')).toBe('CERO_SIMPLE');
    expect(par(t, 'tipo_equipo_codigo')).toBe('CERO');
    expect(par(t, 'motores_esperados')).toBe(2);
    expect(par(t, 'sondas_esperadas')).toBeNull();
    expect(par(t, 'funciones')).toBe('A,B');
    const mal = await request(app).put(`/api/admin/tablas/PerfilesEquipo/filas/${g}`).set(admin).send({ valores: { nombre: 'X', tomas_esperadas: '300' }, motivo });
    expect(mal.status).toBe(400);
  });

  it('PUT CatalogosValores (id entero): catálogo y código salen de la fila; orden vacío = NULL', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 5, catalogo: 'LADO_PLANTA', codigo: 'IZQ' }]);
    const r = await request(app).put('/api/admin/tablas/CatalogosValores/filas/5').set(admin).send({ valores: { catalogo: 'HACK', codigo: 'X', nombre: 'Izquierda', orden: '', activo: true }, motivo });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_catalogo_valor_guardar');
    expect(par(t, 'catalogo')).toBe('LADO_PLANTA');
    expect(par(t, 'codigo')).toBe('IZQ');
    expect(par(t, 'orden')).toBeNull();
    expect((await request(app).put(`/api/admin/tablas/CatalogosValores/filas/${g}`).set(admin).send({ valores: { nombre: 'X' }, motivo })).status).toBe(400);
  });

  it('Variables sigue sin editor (404) y el SQL de CatalogosValores ordena por catálogo y orden', async () => {
    expect((await request(app).get('/api/admin/tablas/Variables/formulario').set(admin)).status).toBe(404);
    const { SQL_FILAS_EDITABLES_TEST } = await import('../admin-tablas.repository');
    expect(SQL_FILAS_EDITABLES_TEST.PerfilesEquipo).toMatch(/STRING_AGG/);
  });
});

describe('tanda 2c-5: editor Eléctrico', () => {
  const tx = () => {
    const t = { ejecutar: vi.fn().mockResolvedValue(undefined), commit: vi.fn().mockResolvedValue(undefined), rollback: vi.fn().mockResolvedValue(undefined) };
    abrirTransaccion.mockResolvedValue(t);
    return t;
  };
  const motivo = 'Cambio acordado con planta';
  type P = [string, unknown, unknown][];
  const params = (t: ReturnType<typeof tx>) => t.ejecutar.mock.calls[0][1] as P;
  const par = (t: ReturnType<typeof tx>, n: string) => params(t).find((x) => x[0] === n)?.[2];
  const tiene = (t: ReturnType<typeof tx>, n: string) => params(t).some((x) => x[0] === n);
  const post = (tabla: string, fila: Record<string, unknown>) => request(app).post(`/api/admin/tablas/${tabla}/filas`).set(admin).send({ filas: [fila], motivo });
  const g = '3f2b8c1e-5a4d-4e6f-9b7a-1c2d3e4f5a6b';
  const nueve = ['AsignacionSondaCero', 'CodigosFallaInversor', 'EquipoMotorHistorial', 'FuncionesMotor', 'Inversores', 'MapaRegistrosInversor', 'ModelosInversor', 'Motores', 'Sondas', 'TomaInversorHistorial', 'UmbralesInversor'];

  it('conEditor: las 11 tablas del sector Eléctrico', async () => {
    const r = await request(app).get('/api/admin/tablas').set(admin);
    const todas = r.body.sectores.flatMap((s: { tablas: { tabla: string; conEditor: boolean }[] }) => s.tablas);
    for (const n of nueve) expect(todas.find((t: { tabla: string }) => t.tabla === n)?.conEditor, n).toBe(true);
  });

  it('formularios: Motores (placa), claves de CodigosFalla y listas nuevas', async () => {
    leerFilasEditables.mockResolvedValueOnce([{ id: g, codigo: 'M1', nombre: 'Bomba 1', funcion_codigo: 'BOMBA', potencia_kw: 5.5, activo: true }]);
    const m = await request(app).get('/api/admin/tablas/Motores/formulario').set(admin);
    expect(m.status).toBe(200);
    const nombres = m.body.campos.map((x: { nombre: string }) => x.nombre);
    expect(nombres).toContain('grado_ip');
    expect(nombres).not.toContain('regimen_alterno_json');
    expect(nombres).not.toContain('equipo_codigo');
    expect(m.body.filasEditables[0]).toMatchObject({ id: g, valores: { codigo: 'M1', funcion_codigo: 'BOMBA', potencia_kw: 5.5 } });
    expect(leerOpciones).toHaveBeenCalledWith('funciones_motor');
    expect(leerOpciones).toHaveBeenCalledWith('tipos_equipo');
    const c = await request(app).get('/api/admin/tablas/CodigosFallaInversor/formulario').set(admin);
    expect(c.body.campos.filter((x: { clave?: boolean }) => x.clave).map((x: { nombre: string }) => x.nombre)).toEqual(['modelo_inversor', 'sigla']);
    expect(leerOpciones).toHaveBeenCalledWith('modelos_inversor');
  });

  it("MapaRegistrosInversor: 'marca|modelo' se parte en @marca y @modelo", async () => {
    const t = tx();
    const r = await post('MapaRegistrosInversor', { modelo_inversor: 'Yaskawa|GA500', variable_codigo: 'CORRIENTE_MOTOR', registro: 'U1-03', escala: '0,01', confirmado: true });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_mapa_registros_guardar');
    expect(par(t, 'marca')).toBe('Yaskawa');
    expect(par(t, 'modelo')).toBe('GA500');
    expect(tiene(t, 'modelo_inversor')).toBe(false);
    expect(par(t, 'escala')).toBe(0.01);
    expect(par(t, 'motivo')).toBe(motivo);
  });

  it("'marca|modelo' sin '|', con dos o vacío = 400 y no llega al SP", async () => {
    const t = tx();
    for (const malo of ['YaskawaGA500', 'A|B|C', '|GA500', 'Yaskawa|']) {
      const r = await post('MapaRegistrosInversor', { modelo_inversor: malo, variable_codigo: 'X' });
      expect(r.status, malo).toBe(400);
    }
    expect((await post('CodigosFallaInversor', { sigla: 'oC' })).status).toBe(400);
    expect(t.ejecutar).not.toHaveBeenCalled();
  });

  it('CodigosFallaInversor: PUT toma modelo y sigla de la fila', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 4, modelo_inversor: 'Yaskawa|GA500', sigla: 'oC' }]);
    const r = await request(app).put('/api/admin/tablas/CodigosFallaInversor/filas/4').set(admin).send({ valores: { modelo_inversor: 'X|Y', sigla: 'zz', descripcion: 'Sobrecorriente', grupo: 'SOBRECORRIENTE', es_alarma: 'false', valor_registro: '7' }, motivo });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_codigo_falla_guardar');
    expect(par(t, 'marca')).toBe('Yaskawa');
    expect(par(t, 'modelo')).toBe('GA500');
    expect(par(t, 'sigla')).toBe('oC');
    expect(par(t, 'es_alarma')).toBe(false);
    expect(par(t, 'valor_registro')).toBe(7);
    expect((await request(app).put('/api/admin/tablas/CodigosFallaInversor/filas/4').set(admin).send({ valores: { grupo: 'NO_EXISTE' }, motivo })).status).toBe(400);
  });

  it('UmbralesInversor: solo viaja el id del ámbito (INVERSOR descarta el modelo)', async () => {
    const t = tx();
    const r = await post('UmbralesInversor', { ambito: 'INVERSOR', variable_codigo: 'CORRIENTE_MOTOR', modelo_inversor_id: '1', inversor_id: '44444444-4444-4444-4444-444444444401', umbral_min: 4, umbral_max: 8 });
    expect(r.status).toBe(200);
    expect(par(t, 'modelo_inversor_id')).toBeNull();
    expect(par(t, 'inversor_id')).toBe('44444444-4444-4444-4444-444444444401');
  });

  it('UmbralesInversor manda @actor_id', async () => {
    const t = tx();
    const r = await post('UmbralesInversor', { ambito: 'MODELO', variable_codigo: 'CORRIENTE_MOTOR', modelo_inversor_id: '3', umbral_min: '1,5', umbral_max: 20, histeresis: '0.5' });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_umbral_inversor_guardar');
    expect(par(t, 'actor_id')).toBe(ADMIN_ID);
    expect(tiene(t, 'usuario_id')).toBe(false);
    expect(par(t, 'modelo_inversor_id')).toBe(3);
    expect(par(t, 'inversor_id')).toBeNull();
    expect(par(t, 'habilitado')).toBe(true);
    expect(par(t, 'umbral_min')).toBe(1.5);
    expect((await post('UmbralesInversor', { variable_codigo: 'X' })).status).toBe(400);
    expect((await post('UmbralesInversor', { ambito: 'INVERSOR', variable_codigo: 'X', inversor_id: 'no-guid' })).status).toBe(400);
  });

  it('Sondas POST: registrar con @motivo', async () => {
    const t = tx();
    const r = await post('Sondas', { rom: '28FF1A2B3C4D5E6F', alias: 'Bomba 1' });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_sonda_registrar');
    expect(par(t, 'rom')).toBe('28FF1A2B3C4D5E6F');
    expect(par(t, 'alias')).toBe('Bomba 1');
    expect(par(t, 'actor_id')).toBe(ADMIN_ID);
    expect(par(t, 'motivo')).toBe(motivo);
    expect(tiene(t, 'dar_de_baja')).toBe(false);
    const sin = await request(app).post('/api/admin/tablas/Sondas/filas').set(admin).send({ filas: [{ rom: '28FF1A2B3C4D5E6F' }], motivo: 'corto' });
    expect(sin.status).toBe(400);
    expect((await post('Sondas', { rom: '28FF1A2B3C4D5E6F', dar_de_baja: true })).status).toBe(400);
  });

  it('Sondas PUT: dar_de_baja → sonda_baja con rom de la fila; sin baja → sonda_editar', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: g, rom: '28FF1A2B3C4D5E6F', alias: 'Bomba 1' }]);
    const r = await request(app).put(`/api/admin/tablas/Sondas/filas/${g}`).set(admin).send({ valores: { rom: 'HACK', alias: 'otro', dar_de_baja: true }, motivo });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_sonda_baja');
    expect(par(t, 'rom')).toBe('28FF1A2B3C4D5E6F');
    expect(par(t, 'motivo')).toBe(motivo);
    expect(tiene(t, 'alias')).toBe(false);
    expect(tiene(t, 'dar_de_baja')).toBe(false);
    abrirTransaccion.mockClear();
    const t2 = tx();
    const ed = await request(app).put(`/api/admin/tablas/Sondas/filas/${g}`).set(admin).send({ valores: { rom: 'HACK', alias: 'otro' }, motivo });
    expect(ed.status).toBe(200);
    expect(t2.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_sonda_editar');
    expect(par(t2, 'rom')).toBe('28FF1A2B3C4D5E6F');
    expect(par(t2, 'alias')).toBe('otro');
    expect(par(t2, 'motivo')).toBe(motivo);
    expect(par(t2, 'actor_id')).toBe(ADMIN_ID);
    expect(tiene(t2, 'dar_de_baja')).toBe(false);
    expect((await request(app).put('/api/admin/tablas/Sondas/filas/7').set(admin).send({ valores: { dar_de_baja: true }, motivo })).status).toBe(400);
  });

  it('AsignacionSondaCero: con equipo asigna; sin equipo desasigna', async () => {
    const t = tx();
    const a = await post('AsignacionSondaCero', { rom: '28FF1A2B3C4D5E6F', equipo_codigo: 'CERO-01', funcion_codigo: 'BOMBA', confirmar_traslado: true });
    expect(a.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_sonda_asignar');
    expect(par(t, 'equipo_codigo')).toBe('CERO-01');
    expect(par(t, 'funcion_codigo')).toBe('BOMBA');
    expect(par(t, 'confirmar_traslado')).toBe(true);
    const t2 = tx();
    const d = await post('AsignacionSondaCero', { rom: '28FF1A2B3C4D5E6F', equipo_codigo: '' });
    expect(d.status).toBe(200);
    expect(t2.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_sonda_desasignar');
    expect(par(t2, 'rom')).toBe('28FF1A2B3C4D5E6F');
    expect(par(t2, 'motivo')).toBe(motivo);
    expect(tiene(t2, 'equipo_codigo')).toBe(false);
    expect(tiene(t2, 'confirmar_traslado')).toBe(false);
  });

  it("EquipoMotorHistorial: equipo vacío o null llega al SP como ''", async () => {
    const t = tx();
    expect((await post('EquipoMotorHistorial', { codigo: 'M1', equipo_codigo: '' })).status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_motor_guardar');
    expect(par(t, 'codigo')).toBe('M1');
    expect(par(t, 'equipo_codigo')).toBe('');
    const t2 = tx();
    expect((await post('EquipoMotorHistorial', { codigo: 'M1', equipo_codigo: null })).status).toBe(200);
    expect(par(t2, 'equipo_codigo')).toBe('');
    const t3 = tx();
    await post('EquipoMotorHistorial', { codigo: 'M1', equipo_codigo: 'CERO-01' });
    expect(par(t3, 'equipo_codigo')).toBe('CERO-01');
    expect((await post('EquipoMotorHistorial', { equipo_codigo: 'X' })).status).toBe(400);
  });

  it('TomaInversorHistorial: tinyint, opcionales y traslado', async () => {
    const t = tx();
    const r = await post('TomaInversorHistorial', { serie: 'S1', caja_codigo: 'L1-C1', toma_numero: '3', cero_codigo: '', numero_en_caja: '2' });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_inversor_asignar_toma');
    expect(par(t, 'toma_numero')).toBe(3);
    expect(par(t, 'numero_en_caja')).toBe(2);
    expect(par(t, 'cero_codigo')).toBeNull();
    expect(par(t, 'motor_codigo')).toBeNull();
    expect(par(t, 'confirmar_traslado')).toBe(false);
    expect((await post('TomaInversorHistorial', { serie: 'S1', caja_codigo: 'L1-C1' })).status).toBe(400);
    expect((await post('TomaInversorHistorial', { serie: 'S1', caja_codigo: 'L1-C1', toma_numero: 300 })).status).toBe(400);
  });

  it('Inversores PUT: la serie sale de la fila; modbus 1–247; motor vacío = desligar', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: g, serie: 'SER-1' }]);
    const r = await request(app).put(`/api/admin/tablas/Inversores/filas/${g}`).set(admin).send({ valores: { serie: 'HACK', modelo: 'GA500', direccion_modbus: '5', corriente_nominal_ca: '18', potencia_kw: '5,5', motor_codigo: '' }, motivo });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_inversor_registrar');
    expect(par(t, 'serie')).toBe('SER-1');
    expect(par(t, 'modelo')).toBe('GA500');
    expect(par(t, 'direccion_modbus')).toBe(5);
    expect(par(t, 'corriente_nominal_ca')).toBe(18);
    expect(par(t, 'potencia_kw')).toBe(5.5);
    expect(par(t, 'motor_codigo')).toBe('');
    expect(par(t, 'marca')).toBeNull();
    for (const mal of ['0', '248']) {
      expect((await request(app).put(`/api/admin/tablas/Inversores/filas/${g}`).set(admin).send({ valores: { modelo: 'GA500', direccion_modbus: mal }, motivo })).status, mal).toBe(400);
    }
    expect((await request(app).put('/api/admin/tablas/Inversores/filas/7').set(admin).send({ valores: { modelo: 'GA500' }, motivo })).status).toBe(400);
  });

  it('Motores, FuncionesMotor y ModelosInversor: tipos del SP y claves de la fila', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: g, codigo: 'M1' }]);
    const r = await request(app).put(`/api/admin/tablas/Motores/filas/${g}`).set(admin).send({ valores: { codigo: 'HACK', nombre: 'Bomba 1', funcion_codigo: 'BOMBA', potencia_kw: '5,5', polos: '4', voltaje_nominal_v: '440', conexion: 'D_Y', tiene_reductor: false, grado_ip: 'IP55' }, motivo });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_motor_guardar');
    expect(par(t, 'codigo')).toBe('M1');
    expect(par(t, 'potencia_kw')).toBe(5.5);
    expect(par(t, 'polos')).toBe(4);
    expect(par(t, 'voltaje_nominal_v')).toBe(440);
    expect(par(t, 'tiene_reductor')).toBe(false);
    expect(par(t, 'placa_verificada')).toBeNull();
    expect(par(t, 'grado_ip')).toBe('IP55');
    expect((await request(app).put(`/api/admin/tablas/Motores/filas/${g}`).set(admin).send({ valores: { nombre: 'X', funcion_codigo: 'BOMBA', conexion: 'Z' }, motivo })).status).toBe(400);
    expect((await request(app).put(`/api/admin/tablas/Motores/filas/${g}`).set(admin).send({ valores: { nombre: 'X', funcion_codigo: 'BOMBA', potencia_kw: '100000' }, motivo })).status).toBe(400);
    const t2 = tx();
    leerFilasEditables.mockResolvedValue([{ id: 2, tipo_equipo_codigo: 'CERO', codigo: 'BOMBA' }]);
    expect((await request(app).put('/api/admin/tablas/FuncionesMotor/filas/2').set(admin).send({ valores: { tipo_equipo_codigo: 'X', codigo: 'Y', nombre: 'Bomba' }, motivo })).status).toBe(200);
    expect(par(t2, 'tipo_equipo_codigo')).toBe('CERO');
    expect(par(t2, 'codigo')).toBe('BOMBA');
    const t3 = tx();
    leerFilasEditables.mockResolvedValue([{ id: 1, marca: 'Yaskawa', modelo: 'GA500' }]);
    expect((await request(app).put('/api/admin/tablas/ModelosInversor/filas/1').set(admin).send({ valores: { marca: 'X', modelo: 'Y', protocolo: 'MODBUS_RTU', baudios: '9600', paridad: 'N' }, motivo })).status).toBe(200);
    expect(par(t3, 'marca')).toBe('Yaskawa');
    expect(par(t3, 'baudios')).toBe(9600);
    expect(par(t3, 'paridad')).toBe('N');
    expect((await request(app).put('/api/admin/tablas/ModelosInversor/filas/1').set(admin).send({ valores: { protocolo: 'USB' }, motivo })).status).toBe(400);
  });
});

describe('tanda 2c-6: editor Mecánico', () => {
  const tx = () => {
    const t = { ejecutar: vi.fn().mockResolvedValue(undefined), commit: vi.fn().mockResolvedValue(undefined), rollback: vi.fn().mockResolvedValue(undefined) };
    abrirTransaccion.mockResolvedValue(t);
    return t;
  };
  const motivo = 'Cambio acordado con planta';
  type P = [string, unknown, unknown][];
  const params = (t: ReturnType<typeof tx>) => t.ejecutar.mock.calls[0][1] as P;
  const par = (t: ReturnType<typeof tx>, n: string) => params(t).find((x) => x[0] === n)?.[2];
  const tiene = (t: ReturnType<typeof tx>, n: string) => params(t).some((x) => x[0] === n);
  const post = (tabla: string, fila: Record<string, unknown>) => request(app).post(`/api/admin/tablas/${tabla}/filas`).set(admin).send({ filas: [fila], motivo });
  const put = (tabla: string, id: string | number, valores: Record<string, unknown>) => request(app).put(`/api/admin/tablas/${tabla}/filas/${id}`).set(admin).send({ valores, motivo });
  const g = '3f2b8c1e-5a4d-4e6f-9b7a-1c2d3e4f5a6b';
  const once = ['AsignacionBalizaEquipo', 'Balizas', 'CausasParo', 'Componentes', 'EquipoComponenteHistorial', 'EquipoRolHistorial', 'Equipos', 'Personal', 'PlanesMantenimiento', 'Repuestos', 'TiposComponente'];

  it('conEditor: las 11 tablas; IntervencionesMantenimiento sin editor (formulario 404)', async () => {
    const r = await request(app).get('/api/admin/tablas').set(admin);
    const todas = r.body.sectores.flatMap((s: { tablas: { tabla: string; conEditor: boolean }[] }) => s.tablas);
    for (const n of once) expect(todas.find((t: { tabla: string }) => t.tabla === n)?.conEditor, n).toBe(true);
    expect(todas.find((t: { tabla: string }) => t.tabla === 'IntervencionesMantenimiento')).toMatchObject({ conEditor: false, edicion: 'V' });
    expect((await request(app).get('/api/admin/tablas/IntervencionesMantenimiento/formulario').set(admin)).status).toBe(404);
  });

  it('formularios: listas nuevas y filasEditables de Equipos (id GUID)', async () => {
    leerFilasEditables.mockResolvedValueOnce([{ id: g, codigo: 'CERO-001', tipo_equipo_codigo: 'CERO', nombre: 'C1', anio_fabricacion: 2020, activo: true }]);
    const r = await request(app).get('/api/admin/tablas/Equipos/formulario').set(admin);
    expect(r.status).toBe(200);
    expect(r.body.filasEditables[0]).toMatchObject({ id: g, valores: { codigo: 'CERO-001', anio_fabricacion: 2020 } });
    for (const f of ['perfiles_tipo', 'tipos_equipo', 'plantas_cod', 'areas_cod', 'lineas_cod', 'tramos_cod', 'equipos']) expect(leerOpciones).toHaveBeenCalledWith(f);
    const p = await request(app).get('/api/admin/tablas/Personal/formulario').set(admin);
    expect(p.status).toBe(200);
    for (const f of ['cat:ROL_PERSONAL', 'cat:ESPECIALIDAD', 'usuarios_activos']) expect(leerOpciones).toHaveBeenCalledWith(f);
    await request(app).get('/api/admin/tablas/AsignacionBalizaEquipo/formulario').set(admin);
    for (const f of ['balizas_asignables', 'ceros_activos']) expect(leerOpciones).toHaveBeenCalledWith(f);
  });

  it('Equipos POST: código vacío = NULL, rol y principal viajan; PUT sin rol ni principal y con la clave de la fila', async () => {
    const t = tx();
    const r = await post('Equipos', { tipo_equipo_codigo: 'CERO', nombre: 'Nuevo', anio_fabricacion: '2021', rol: 'AUXILIAR', principal_codigo: 'CERO-001' });
    expect(r.status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_equipo_guardar');
    expect(par(t, 'codigo')).toBeNull();
    expect(par(t, 'anio_fabricacion')).toBe(2021);
    expect(par(t, 'rol')).toBe('AUXILIAR');
    expect(par(t, 'principal_codigo')).toBe('CERO-001');
    expect(par(t, 'motivo')).toBe(motivo);
    expect((await post('Equipos', { tipo_equipo_codigo: 'CERO', nombre: 'X', anio_fabricacion: '1900' })).status).toBe(400);
    const t2 = tx();
    leerFilasEditables.mockResolvedValue([{ id: g, codigo: 'CERO-001', tipo_equipo_codigo: 'CERO' }]);
    const e = await put('Equipos', g, { codigo: 'HACK', tipo_equipo_codigo: 'MOTOR_TRAMO_CORREA', nombre: 'Editado', rol: 'RESERVA', principal_codigo: 'CERO-002', activo: true });
    expect(e.status).toBe(200);
    expect(par(t2, 'codigo')).toBe('CERO-001');
    expect(par(t2, 'tipo_equipo_codigo')).toBe('CERO');
    expect(tiene(t2, 'rol')).toBe(false);
    expect(tiene(t2, 'principal_codigo')).toBe(false);
    expect((await put('Equipos', '7', { nombre: 'X' })).status).toBe(400);
  });

  it("TiposComponente: perfil y tipo vacíos o null llegan como ''", async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 4, codigo: 'EJE' }]);
    expect((await put('TiposComponente', 4, { codigo: 'X', nombre: 'Eje', es_serializado: true, tipo_equipo_codigo: '', perfil_codigo: null })).status).toBe(200);
    expect(par(t, 'codigo')).toBe('EJE');
    expect(par(t, 'tipo_equipo_codigo')).toBe('');
    expect(par(t, 'perfil_codigo')).toBe('');
    expect(par(t, 'es_serializado')).toBe(true);
  });

  it('Componentes: PUT con componente_id = :id y claves de la fila; EquipoComponenteHistorial retira con \'\'', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 9, tipo_componente_codigo: 'SELLO', serie: 'S-1' }]);
    expect((await put('Componentes', 9, { tipo_componente_codigo: 'X', serie: 'Y', descripcion: 'd', estado: 'BAJA' })).status).toBe(200);
    expect(par(t, 'componente_id')).toBe(9);
    expect(par(t, 'tipo_componente_codigo')).toBe('SELLO');
    expect(par(t, 'serie')).toBe('S-1');
    expect(par(t, 'estado')).toBe('BAJA');
    expect((await put('Componentes', 9, { tipo_componente_codigo: 'X', estado: 'ROTA' })).status).toBe(400);
    const t2 = tx();
    expect((await post('EquipoComponenteHistorial', { componente_id: '12', equipo_codigo: '' })).status).toBe(200);
    expect(t2.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_componente_guardar');
    expect(par(t2, 'componente_id')).toBe(12);
    expect(par(t2, 'equipo_codigo')).toBe('');
    const t3 = tx();
    await post('EquipoComponenteHistorial', { componente_id: '12', equipo_codigo: 'CERO-001' });
    expect(par(t3, 'equipo_codigo')).toBe('CERO-001');
  });

  it('EquipoRolHistorial: la planta la pone el backend solo con línea; sin línea no viaja planta', async () => {
    leerOpciones.mockResolvedValue([{ valor: 'CUC', etiqueta: 'Cúcuta' }]);
    const t = tx();
    expect((await post('EquipoRolHistorial', { equipo_codigo: 'CERO-001', rol: 'AUXILIAR', principal_codigo: 'CERO-002', linea_codigo: 'L1' })).status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_equipo_rol_cambiar');
    expect(par(t, 'planta_codigo')).toBe('CUC');
    expect(par(t, 'linea_codigo')).toBe('L1');
    const t2 = tx();
    await post('EquipoRolHistorial', { equipo_codigo: 'CERO-001', rol: 'PRINCIPAL' });
    expect(tiene(t2, 'planta_codigo')).toBe(false);
    expect(par(t2, 'linea_codigo')).toBeNull();
    leerOpciones.mockResolvedValue([{ valor: 'A', etiqueta: 'A' }, { valor: 'B', etiqueta: 'B' }]);
    tx();
    expect((await post('EquipoRolHistorial', { equipo_codigo: 'CERO-001', rol: 'PRINCIPAL', linea_codigo: 'L1' })).status).toBe(400);
    expect((await post('EquipoRolHistorial', { equipo_codigo: 'CERO-001', rol: 'DUEÑO' })).status).toBe(400);
  });

  it('F07: Personal, Repuestos y CausasParo pasan @motivo al SP; el id va como parámetro propio', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 3, codigo: 'TEC-03' }]);
    expect((await put('Personal', 3, { codigo: 'X', rol: 'MECANICO', usuario_id: g, activo: true })).status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_personal_guardar');
    expect(par(t, 'motivo')).toBe(motivo);
    expect(par(t, 'personal_id')).toBe(3);
    expect(par(t, 'codigo')).toBe('TEC-03');
    expect(par(t, 'usuario_id')).toBe(g);
    expect((await request(app).put('/api/admin/tablas/Personal/filas/3').set(admin).send({ valores: { rol: 'X' }, motivo: 'corto' })).status).toBe(400);
    const t2 = tx();
    leerFilasEditables.mockResolvedValue([{ id: 5, codigo: 'REP-1' }]);
    expect((await put('Repuestos', 5, { codigo: 'X', nombre: 'Sello', tipo_equipo_id: '2', perfil_id: g, unidad: 'UND' })).status).toBe(200);
    expect(par(t2, 'motivo')).toBe(motivo);
    expect(par(t2, 'repuesto_id')).toBe(5);
    expect(par(t2, 'tipo_equipo_id')).toBe(2);
    expect(par(t2, 'codigo')).toBe('REP-1');
    const t3 = tx();
    leerFilasEditables.mockResolvedValue([{ id: 8, codigo: 'SIN_CLASIFICAR' }]);
    expect((await put('CausasParo', 8, { codigo: 'X', nombre: 'Sin clasificar', grupo: 'PENDIENTE', planificado: false, es_falla: false, activo: true })).status).toBe(200);
    expect(par(t3, 'causa_id')).toBe(8);
    expect(par(t3, 'motivo')).toBe(motivo);
    expect((await put('CausasParo', 8, { codigo: 'X', nombre: 'n', grupo: 'OTRO' })).status).toBe(400);
  });

  it('PlanesMantenimiento: POST con dos dueños o ninguno = 400; PUT solo cada_*, vigente_hasta y plan_id', async () => {
    const t = tx();
    const dos = await post('PlanesMantenimiento', { perfil_id: g, equipo_id: g, base: 'HORAS', cada_horas: '2160' });
    expect(dos.status).toBe(400);
    expect((await post('PlanesMantenimiento', { base: 'HORAS', cada_horas: '2160' })).status).toBe(400);
    expect(t.ejecutar).not.toHaveBeenCalled();
    const t2 = tx();
    expect((await post('PlanesMantenimiento', { perfil_id: g, base: 'HORAS', cada_horas: '2160', vigente_desde: '2026-12-01' })).status).toBe(200);
    expect(t2.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_plan_mantenimiento_guardar');
    expect(par(t2, 'cada_horas')).toBe(2160);
    expect(par(t2, 'equipo_id')).toBeNull();
    expect(par(t2, 'motivo')).toBe(motivo);
    expect(tiene(t2, 'plan_id')).toBe(false);
    const t3 = tx();
    leerFilasEditables.mockResolvedValue([{ id: 2 }]);
    expect((await put('PlanesMantenimiento', 2, { perfil_id: g, equipo_id: g, base: 'HORAS', cada_dias: '90', vigente_hasta: '2027-01-31' })).status).toBe(200);
    expect(par(t3, 'plan_id')).toBe(2);
    expect(par(t3, 'cada_dias')).toBe(90);
    expect(tiene(t3, 'perfil_id')).toBe(false);
    expect(tiene(t3, 'equipo_id')).toBe(false);
    expect(tiene(t3, 'base')).toBe(false);
    expect(tiene(t3, 'vigente_desde')).toBe(false);
    expect(par(t3, 'vigente_hasta')).toBeInstanceOf(Date);
  });

  it('Balizas: pila 0–100, fecha y claves de la fila; AsignacionBalizaEquipo: equipo vacío = \'\' y reemplazo por defecto no', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: 4, mac: 'E0A5B0000001' }]);
    expect((await put('Balizas', 4, { mac: 'X', modelo: 'BLE-1', pila_instalada_en: '2026-12-01', estado: 'ACTIVA', pila_pct: '80', es_referencia: false, lugar_id: '3' })).status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_baliza_guardar');
    expect(par(t, 'mac')).toBe('E0A5B0000001');
    expect(par(t, 'pila_pct')).toBe(80);
    expect(par(t, 'lugar_id')).toBe(3);
    expect(par(t, 'motivo')).toBe(motivo);
    expect((await put('Balizas', 4, { modelo: 'x', pila_pct: '101' })).status).toBe(400);
    const t2 = tx();
    expect((await post('AsignacionBalizaEquipo', { mac: 'E0A5B0000001' })).status).toBe(200);
    expect(t2.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_baliza_asignar');
    expect(par(t2, 'equipo_codigo')).toBe('');
    expect(par(t2, 'confirmar_reemplazo')).toBe(false);
    expect(par(t2, 'motivo')).toBe(motivo);
  });

  it('2c-7 Roles: formulario VAE con filas (id GUID); POST y PUT con @actor_id y @motivo, PUT manda el @codigo de la fila', async () => {
    leerFilasEditables.mockResolvedValueOnce([{ id: g, codigo: 'ANALISTA', nombre: 'Analista', descripcion: null, activo: true }]);
    const f = await request(app).get('/api/admin/tablas/Roles/formulario').set(admin);
    expect(f.status).toBe(200);
    expect(f.body.edicion).toBe('VAE');
    expect(f.body.campos.map((c: { nombre: string }) => c.nombre)).toEqual(['codigo', 'nombre', 'descripcion', 'activo']);
    expect(f.body.campos[0]).toMatchObject({ clave: true, obligatorio: true });
    expect(f.body.filasEditables[0]).toMatchObject({ id: g, valores: { codigo: 'ANALISTA', nombre: 'Analista', activo: true } });
    const t = tx();
    expect((await post('Roles', { codigo: 'NUEVO_ROL', nombre: 'Nuevo', descripcion: 'd' })).status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_rol_guardar');
    expect(par(t, 'codigo')).toBe('NUEVO_ROL');
    expect(par(t, 'motivo')).toBe(motivo);
    expect(tiene(t, 'actor_id')).toBe(true);
    expect(tiene(t, 'rol_id')).toBe(false);
    const t2 = tx();
    leerFilasEditables.mockResolvedValue([{ id: g, codigo: 'ANALISTA' }]);
    expect((await put('Roles', g, { codigo: 'HACK', nombre: 'Otro', activo: false })).status).toBe(200);
    expect(par(t2, 'codigo')).toBe('ANALISTA');
    expect(par(t2, 'activo')).toBe(false);
    expect(par(t2, 'motivo')).toBe(motivo);
    expect(tiene(t2, 'rol_id')).toBe(false);
    expect((await put('Roles', '7', { nombre: 'X' })).status).toBe(400);
    const r = await request(app).get('/api/admin/tablas').set(admin);
    const todas = r.body.sectores.flatMap((s: { tablas: { tabla: string }[] }) => s.tablas);
        expect(todas.find((x: { tabla: string }) => x.tabla === 'Roles')).toMatchObject({ conEditor: true, edicion: 'VAE' });
  });
});

describe('tanda 2c-8: editor Producción', () => {
  const tx = () => {
    const t = { ejecutar: vi.fn().mockResolvedValue(undefined), commit: vi.fn().mockResolvedValue(undefined), rollback: vi.fn().mockResolvedValue(undefined) };
    abrirTransaccion.mockResolvedValue(t);
    return t;
  };
  const motivo = 'Cambio acordado con planta';
  type P = [string, unknown, unknown][];
  const params = (t: ReturnType<typeof tx>) => t.ejecutar.mock.calls[0][1] as P;
  const par = (t: ReturnType<typeof tx>, n: string) => params(t).find((x) => x[0] === n)?.[2];
  const tiene = (t: ReturnType<typeof tx>, n: string) => params(t).some((x) => x[0] === n);
  const post = (tabla: string, fila: Record<string, unknown>) => request(app).post(`/api/admin/tablas/${tabla}/filas`).set(admin).send({ filas: [fila], motivo });
  const g = '3f2b8c1e-5a4d-4e6f-9b7a-1c2d3e4f5a6b';

  it('formularios de CapacidadLineaFormato y CalendarioLineas: campos y edición H', async () => {
    leerOpciones.mockResolvedValue([{ valor: g, etiqueta: 'L1' }]);
    const c = await request(app).get('/api/admin/tablas/CapacidadLineaFormato/formulario').set(admin);
    expect(c.status).toBe(200);
    expect(c.body.edicion).toBe('H');
    expect(c.body.campos.map((x: { nombre: string }) => x.nombre)).toEqual(['linea_id', 'formato_id', 'piezas_min', 'vigente_desde']);
    expect(c.body.campos[0].opciones).toEqual([{ valor: g, etiqueta: 'L1' }]);
    expect(leerOpciones).toHaveBeenCalledWith('lineas_activas');
    expect(leerOpciones).toHaveBeenCalledWith('formatos');
    const k = await request(app).get('/api/admin/tablas/CalendarioLineas/formulario').set(admin);
    expect(k.body.edicion).toBe('H');
    expect(k.body.campos.map((x: { nombre: string }) => x.nombre)).toEqual(['linea_id', 'desde', 'hasta', 'estado', ]);
    expect(k.body.campos.find((x: { nombre: string }) => x.nombre === 'estado').opciones.map((o: { valor: string }) => o.valor)).toEqual(['ACTIVA', 'APAGADA_PROGRAMA', 'PARO_PROGRAMADO']);
  });

  it('POST CapacidadLineaFormato: SP con @motivo y sin @formato; piezas_min > 0', async () => {
    const t = tx();
    expect((await post('CapacidadLineaFormato', { linea_id: g, formato_id: '4', piezas_min: '12,5', vigente_desde: '' })).status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_capacidad_linea_formato_guardar');
    expect(par(t, 'linea_id')).toBe(g);
    expect(par(t, 'formato_id')).toBe(4);
    expect(par(t, 'piezas_min')).toBe(12.5);
    expect(par(t, 'vigente_desde')).toBeNull();
    expect(par(t, 'motivo')).toBe(motivo);
    expect(tiene(t, 'formato')).toBe(false);
    tx();
    expect((await post('CapacidadLineaFormato', { linea_id: g, formato_id: '4', piezas_min: 0 })).status).toBe(400);
    expect((await post('CapacidadLineaFormato', { linea_id: g, piezas_min: 5 })).status).toBe(400);
  });

  it('POST CalendarioLineas: fechas de Colombia a T05:00:00 UTC, hasta vacío = null, origen MANUAL, con motivo', async () => {
    const t = tx();
    expect((await post('CalendarioLineas', { linea_id: g, desde: '2026-07-01', hasta: '', estado: 'PARO_PROGRAMADO' })).status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_calendario_lineas_guardar');
    expect((par(t, 'desde') as Date).toISOString()).toBe('2026-07-01T05:00:00.000Z');
    expect(par(t, 'hasta')).toBeNull();
    expect(par(t, 'origen')).toBe('MANUAL');
    expect(par(t, 'motivo')).toBe(motivo);
    expect(par(t, 'estado')).toBe('PARO_PROGRAMADO');
    const t2 = tx();
    await post('CalendarioLineas', { linea_id: g, desde: '2026-07-01', hasta: '2026-07-03', estado: 'ACTIVA' });
    expect((par(t2, 'hasta') as Date).toISOString()).toBe('2026-07-03T05:00:00.000Z');
    tx();
    expect((await post('CalendarioLineas', { linea_id: g, desde: '2026-07-01', estado: 'OTRA' })).status).toBe(400);
    expect((await post('CalendarioLineas', { linea_id: g, estado: 'ACTIVA' })).status).toBe(400);
    expect((await post('CalendarioLineas', { linea_id: g, desde: '2026-02-30', estado: 'ACTIVA' })).status).toBe(400);
  });

  it('Programas, Lotes y Cierre: solo lectura, formulario 404 y sin editor en el catálogo', async () => {
    const solo = ['ProgramasMensuales', 'ProduccionLotes', 'ProduccionLoteCierre'];
    const r = await request(app).get('/api/admin/tablas').set(admin);
    const todas = r.body.sectores.flatMap((s: { tablas: { tabla: string }[] }) => s.tablas);
    for (const n of solo) {
      expect(todas.find((x: { tabla: string }) => x.tabla === n), n).toMatchObject({ conEditor: false, edicion: 'V' });
      expect((await request(app).get(`/api/admin/tablas/${n}/formulario`).set(admin)).status, n).toBe(404);
    }
    for (const n of ['CapacidadLineaFormato', 'CalendarioLineas']) expect(todas.find((x: { tabla: string }) => x.tabla === n), n).toMatchObject({ conEditor: true, edicion: 'H' });
  });
});

describe('F07: Usuarios, Productos y Formatos con editor', () => {
  const tx = () => {
    const t = { ejecutar: vi.fn().mockResolvedValue(undefined), commit: vi.fn().mockResolvedValue(undefined), rollback: vi.fn().mockResolvedValue(undefined) };
    abrirTransaccion.mockResolvedValue(t);
    return t;
  };
  const motivo = 'Cambio acordado con planta';
  type P = [string, unknown, unknown][];
  const par = (t: ReturnType<typeof tx>, n: string) => (t.ejecutar.mock.calls[0][1] as P).find((x) => x[0] === n)?.[2];
  const tiene = (t: ReturnType<typeof tx>, n: string) => (t.ejecutar.mock.calls[0][1] as P).some((x) => x[0] === n);
  const put = (tabla: string, id: string | number, valores: Record<string, unknown>) => request(app).put(`/api/admin/tablas/${tabla}/filas/${id}`).set(admin).send({ valores, motivo });
  const post = (tabla: string, fila: Record<string, unknown>) => request(app).post(`/api/admin/tablas/${tabla}/filas`).set(admin).send({ filas: [fila], motivo });
  const g = '3f2b8c1e-5a4d-4e6f-9b7a-1c2d3e4f5a6b';

  it('Usuarios: formulario VAE sinAlta con rol de roles activos; POST = 405', async () => {
    leerFilasEditables.mockResolvedValueOnce([{ id: g, username: 'ana', nombre: 'Ana', email: null, rol_codigo: 'ANALISTA', activo: true }]);
    const f = await request(app).get('/api/admin/tablas/Usuarios/formulario').set(admin);
    expect(f.status).toBe(200);
    expect(f.body).toMatchObject({ edicion: 'VAE', sinAlta: true });
    expect(f.body.campos.map((c: { nombre: string }) => c.nombre)).toEqual(['username', 'nombre', 'email', 'rol_codigo', 'activo']);
    expect(f.body.campos[0]).toMatchObject({ clave: true });
    expect(f.body.campos[3].opciones).toEqual([{ valor: '1', etiqueta: 'Uno' }]);
    expect(leerOpciones).toHaveBeenCalledWith('roles_activos');
    expect(f.body.filasEditables[0]).toMatchObject({ id: g, valores: { username: 'ana', rol_codigo: 'ANALISTA', email: null } });
    tx();
    expect((await post('Usuarios', { username: 'nuevo' })).status).toBe(405);
  });

  it('Usuarios PUT: @username de la fila, @rol_codigo, email vacío = \'\', activo sin valor = NULL, con @motivo', async () => {
    const t = tx();
    leerFilasEditables.mockResolvedValue([{ id: g, username: 'ana' }]);
    expect((await put('Usuarios', g, { username: 'otro', nombre: 'Ana P', email: '', rol_codigo: 'ANALISTA' })).status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_usuario_guardar');
    expect(par(t, 'username')).toBe('ana');
    expect(par(t, 'email')).toBe('');
    expect(par(t, 'rol_codigo')).toBe('ANALISTA');
    expect(par(t, 'activo')).toBeNull();
    expect(par(t, 'motivo')).toBe(motivo);
    expect(tiene(t, 'actor_id')).toBe(true);
    expect(tiene(t, 'usuario_id')).toBe(false);
    expect((await put('Usuarios', '7', { nombre: 'X' })).status).toBe(400);
  });

  it('Usuarios: errores 50400/50403/50404/50409 del SP salen como 400/403/404/409', async () => {
    for (const [num, http] of [[50400, 400], [50403, 403], [50404, 404], [50409, 409]] as const) {
      const t = tx();
      t.ejecutar.mockRejectedValue(new ReglaError(http, 'x'));
      leerFilasEditables.mockResolvedValue([{ id: g, username: 'ana' }]);
      expect((await put('Usuarios', g, { nombre: 'Ana' })).status, String(num)).toBe(http);
    }
  });

  it('Productos: alta y edición con decimales (4,1 y 6,1), @producto_id solo al editar', async () => {
    const f = await request(app).get('/api/admin/tablas/ProduccionProductos/formulario').set(admin);
    expect(f.body.edicion).toBe('VAE');
    expect(f.body.campos.map((c: { nombre: string }) => c.nombre)).toEqual(['nombre', 'espesor_mm', 'esmalte_g_m2', 'absorcion', 'activo']);
    const t = tx();
    expect((await post('ProduccionProductos', { nombre: 'Kalahari', espesor_mm: '8,5', esmalte_g_m2: 120.5, absorcion: 'BIII' })).status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_producto_guardar');
    expect(par(t, 'espesor_mm')).toBe(8.5);
    expect(par(t, 'esmalte_g_m2')).toBe(120.5);
    expect(par(t, 'motivo')).toBe(motivo);
    expect(tiene(t, 'producto_id')).toBe(false);
    tx();
    expect((await post('ProduccionProductos', { nombre: 'X', espesor_mm: 0 })).status).toBe(400);
    expect((await post('ProduccionProductos', { nombre: 'X', espesor_mm: 1000 })).status).toBe(400);
    expect((await post('ProduccionProductos', { nombre: 'X', absorcion: 'A'.repeat(21) })).status).toBe(400);
    const t2 = tx();
    leerFilasEditables.mockResolvedValue([{ id: 4 }]);
    expect((await put('ProduccionProductos', 4, { espesor_mm: '9' })).status).toBe(200);
    expect(par(t2, 'producto_id')).toBe(4);
    expect(par(t2, 'nombre')).toBeNull();
    expect(par(t2, 'espesor_mm')).toBe(9);
    const t3 = tx();
    expect((await put('ProduccionProductos', 4, { activo: false })).status).toBe(200);
    expect(par(t3, 'activo')).toBe(false);
    expect(par(t3, 'nombre')).toBeNull();
  });

  it('Formatos: ancho y largo 1–999; @formato_id solo al editar; duplicado 409', async () => {
    const f = await request(app).get('/api/admin/tablas/ProduccionFormatos/formulario').set(admin);
    expect(f.body.edicion).toBe('VAE');
    expect(f.body.campos.map((c: { nombre: string }) => c.nombre)).toEqual(['ancho_cm', 'largo_cm']);
    const t = tx();
    expect((await post('ProduccionFormatos', { ancho_cm: 60, largo_cm: '120' })).status).toBe(200);
    expect(t.ejecutar.mock.calls[0][0]).toBe('dbo.sp_vx_formato_guardar');
    expect(par(t, 'ancho_cm')).toBe(60);
    expect(par(t, 'largo_cm')).toBe(120);
    expect(tiene(t, 'formato_id')).toBe(false);
    tx();
    expect((await post('ProduccionFormatos', { ancho_cm: 0, largo_cm: 60 })).status).toBe(400);
    expect((await post('ProduccionFormatos', { ancho_cm: 60, largo_cm: 1000 })).status).toBe(400);
    const t2 = tx();
    leerFilasEditables.mockResolvedValue([{ id: 2 }]);
    expect((await put('ProduccionFormatos', 2, { ancho_cm: 30, largo_cm: 60 })).status).toBe(200);
    expect(par(t2, 'formato_id')).toBe(2);
    const t3 = tx();
    t3.ejecutar.mockRejectedValue(new ReglaError(409, 'Ya existe'));
    expect((await put('ProduccionFormatos', 2, { ancho_cm: 30, largo_cm: 60 })).status).toBe(409);
  });
});
