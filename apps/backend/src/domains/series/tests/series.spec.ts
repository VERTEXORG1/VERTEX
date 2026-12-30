import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createApp } from '../../../app';
import { construirBloques, construirLineaTiempo, construirCiclos, horasPorEstado, pasoParaRango } from '../series.service';

const r = vi.hoisted(() => ({
  buscarCero: vi.fn(), puntosCajaDelCero: vi.fn(), puntosInversor: vi.fn(), puntosNodo: vi.fn(), eventosDelCero: vi.fn(),
  umbralesDe: vi.fn(), rssiDebil: vi.fn(), sesionesDelCero: vi.fn(), mantenimientosDelCero: vi.fn(), primerDato: vi.fn(),
  sondasDelCero: vi.fn(), loteDe: vi.fn(), bateriaNodo: vi.fn(),
}));
vi.mock('../series.repository', () => r);

const app = createApp();
const token = `Bearer ${jwt.sign({ userId: '1', username: 'u', email: null, rol: ['GERENTE'] }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`;
const tokenAdmin = `Bearer ${jwt.sign({ userId: '2', username: 'a', email: null, rol: ['ADMINISTRADOR'] }, process.env.JWT_SECRET as string, { expiresIn: '1h' })}`;
const d = (s: string) => new Date(s);
const puntoCaja = {
  inversor_num: 13, posicion_en_caja: 1, caja_num: 45, caja_codigo: 'L1-C07', caja_posicion: 7, sistema_codigo: 'L1', sistema_numero: 1,
  inversor_serie: 'GA500-L1C07T1', funcion_motor_id: 1, funcion_codigo: 'BOMBA',
  corriente_programada_ca: 270, potencia_kw: null, modelo_inversor_id: 1,
};

beforeEach(() => {
  Object.values(r).forEach((f) => f.mockReset());
  r.buscarCero.mockResolvedValue({ equipo_num: 163, codigo: 'CERO-011', nombre: 'x', ubicacion_codigo: 'LINEA_1', ubicacion_nombre: 'Línea 1' });
  r.puntosCajaDelCero.mockResolvedValue([puntoCaja]);
  r.puntosInversor.mockResolvedValue([{ t: d('2026-07-10T00:00:00Z'), v: 186 }, { t: d('2026-07-10T00:05:00Z'), v: 189 }]);
  r.puntosNodo.mockResolvedValue([{ t: d('2026-07-10T00:00:00Z'), v: -81 }]);
  r.eventosDelCero.mockResolvedValue([{ instante: d('2026-07-10T01:00:00Z'), fin: null, tipo: 'FALLA', codigo_falla_id: 3 }]);
  r.umbralesDe.mockResolvedValue({ umbral: null, nominalCfg: null, minCfg: null, maxCfg: 2.5 });
  r.rssiDebil.mockResolvedValue(-75);
  r.sesionesDelCero.mockResolvedValue([{ inicio: d('2026-07-10T00:00:00Z'), fin: d('2026-07-10T10:00:00Z') }]);
  r.mantenimientosDelCero.mockResolvedValue([]);
  r.primerDato.mockResolvedValue(d('2026-07-01T05:05:00Z'));
  r.sondasDelCero.mockResolvedValue([{ alias: 'Sonda CERO-011 BOMBA', estado: 'activa', funcion_codigo: 'BOMBA', desde: d('2026-07-01T00:00:00Z'), hasta: null }]);
  r.loteDe.mockResolvedValue({ codigo: 'L1-2607-05', producto: 'Mármol', inicio_real: d('2026-07-01T00:00:00Z'), fin_real: null });
});

describe('GET /api/series', () => {
  const url = '/api/series?cero=CERO-011&desde=2026-07-10&hasta=2026-07-10&var=corr';
  it('exige autenticación', async () => {
    expect((await request(app).get(url)).status).toBe(401);
  });
  it('devuelve puntos escalados, nominal y eventos', async () => {
    const res = await request(app).get(url).set('Authorization', token);
    expect(res.status).toBe(200);
    expect(res.body).toMatchObject({ cero: 'CERO-011', variable: 'corr', unidad: 'A', paso_min: 5, fuente: 'inversor', inversor_num: 13, nominal: 2.7, umbral_max: 2.5, agregacion: 'max' });
    expect(res.body.desde).toBe('2026-07-10T00:00:00.000Z');
    expect(res.body.hasta).toBe('2026-07-11T00:00:00.000Z'); // «hasta» como fecha incluye el día
    expect(res.body.puntos).toEqual([{ t: '2026-07-10T00:00:00.000Z', v: 1.86 }, { t: '2026-07-10T00:05:00.000Z', v: 1.89 }]);
    expect(res.body.eventos).toEqual([{ instante: '2026-07-10T01:00:00.000Z', fin: null, tipo: 'FALLA', codigo_falla_id: 3 }]);
  });
  it('RSSI sale del nodo, con el umbral de señal débil', async () => {
    const res = await request(app).get(url.replace('var=corr', 'var=rssi')).set('Authorization', token);
    expect(res.body).toMatchObject({ fuente: 'nodo', unidad: 'dBm', umbral_min: -75, agregacion: 'min' });
    expect(res.body.puntos[0].v).toBe(-81);
    expect(r.puntosNodo).toHaveBeenCalledWith(45, expect.any(Date), expect.any(Date), 5);
  });
  it('agrega por 1 h si el rango pasa de 14 días y por 15 min si pasa de 3', async () => {
    await request(app).get(url.replace('hasta=2026-07-10', 'hasta=2026-07-30')).set('Authorization', token);
    expect(r.puntosInversor.mock.calls[0][5]).toBe(60);
    expect(pasoParaRango(d('2026-07-01T00:00:00Z'), d('2026-07-05T00:00:00Z'))).toBe(15);
  });
  it('avisa si el CERO no tiene punto', async () => {
    r.puntosCajaDelCero.mockResolvedValue([]);
    const res = await request(app).get(url).set('Authorization', token);
    expect(res.body.puntos).toEqual([]);
    expect(res.body.aviso).toMatch(/no está conectado/);
  });
  it.each([
    ['cero=X', 'CERO válido'],
    ['var=nada', 'Variable no válida'],
    ['desde=ayer', '«desde»'],
    ['hasta=2026-06-01', '«hasta» debe ser'],
    ['desde=2025-01-01', 'máximo'],
    ['inversor_num=9', 'no tiene el inversor'],
  ])('400 en español con %s', async (cambio, texto) => {
    const [k, v] = cambio.split('=');
    const u = new URLSearchParams({ cero: 'CERO-011', desde: '2026-07-10', hasta: '2026-07-10', var: 'corr', [k]: v });
    const res = await request(app).get(`/api/series?${u}`).set('Authorization', token);
    expect(res.status).toBe(400);
    expect(res.body.error).toContain(texto);
  });
  it('404 si el CERO no existe', async () => {
    r.buscarCero.mockResolvedValue(null);
    expect((await request(app).get(url).set('Authorization', token)).status).toBe(404);
  });
});

describe('GET /api/dashboard/resumen', () => {
  const url = '/api/dashboard/resumen?cero=CERO-011&desde=2026-07-10&hasta=2026-07-10';
  it('exige autenticación', async () => {
    expect((await request(app).get(url)).status).toBe(401);
  });
  it('arma dona, bloques, info y ubicación', async () => {
    const res = await request(app).get(url).set('Authorization', token);
    expect(res.status).toBe(200);
    // 24 h: marcha 10 h con una falla de 5 min dentro
    expect(res.body.horas.ENCENDIDO).toBeCloseTo(9.92, 2);
    expect(res.body.horas.EVENTO).toBeCloseTo(0.08, 2);
    expect(res.body.horas.APAGADO).toBe(14);
    // Sin cortes dentro del rango no hay ciclo con número: todo es el tramo previo
    expect(res.body.ciclos).toHaveLength(0);
    expect(res.body.previo).toMatchObject({ horas: res.body.horas });
    expect(res.body.bloques[0]).toMatchObject({ estado: 'APAGADO', inicio: '2026-07-10T10:00:00.000Z' }); // el más reciente primero
    expect(res.body.bloques_total).toBe(4);
    expect(res.body.linea_tiempo).toHaveLength(4);
    expect(res.body.linea_tiempo[0][1]).toBe(0);
    expect(res.body.linea_tiempo[3][2]).toBe(1440);
    expect(res.body.info).toMatchObject({ estado: 'APAGADO', producto: 'Mármol', lote: 'L1-2607-05', linea: 1, caja_codigo: 'L1-C07', doble: false });
    expect(res.body.ubicacion).toMatchObject({ ubicacion_codigo: 'LINEA_1', caja_posicion: 7 });
  });
  it('bateria: el administrador la ve si el nodo la envía', async () => {
    r.bateriaNodo.mockResolvedValue({ pct: 82, instante: d('2026-07-10T23:55:00Z') });
    const res = await request(app).get(url).set('Authorization', tokenAdmin);
    expect(res.body.info.bateria).toEqual({ pct: 82, instante: '2026-07-10T23:55:00.000Z' });
    expect(r.bateriaNodo).toHaveBeenCalledWith(45, d('2026-07-11T00:00:00Z'));
  });
  it('bateria: null si el nodo no envía NIVEL_BATERIA', async () => {
    r.bateriaNodo.mockResolvedValue(null);
    const res = await request(app).get(url).set('Authorization', tokenAdmin);
    expect(res.body.info.bateria).toBeNull();
  });
  it('bateria: null si no es administrador (ni se consulta)', async () => {
    r.bateriaNodo.mockResolvedValue({ pct: 82, instante: d('2026-07-10T23:55:00Z') });
    const res = await request(app).get(url).set('Authorization', token);
    expect(res.body.info.bateria).toBeNull();
    expect(r.bateriaNodo).not.toHaveBeenCalled();
  });
  it('400 sin cero', async () => {
    const res = await request(app).get('/api/dashboard/resumen?desde=2026-07-10&hasta=2026-07-10').set('Authorization', token);
    expect(res.status).toBe(400);
  });
});

describe('estados y ciclos', () => {
  it('mantenimiento pesa más que evento y marcha; los bloques iguales se funden', () => {
    const bl = construirBloques(d('2026-07-10T00:00:00Z'), d('2026-07-10T12:00:00Z'),
      [{ inicio: d('2026-07-10T00:00:00Z'), fin: d('2026-07-10T06:00:00Z') }, { inicio: d('2026-07-10T06:00:00Z'), fin: d('2026-07-10T08:00:00Z') }],
      [{ inicio: d('2026-07-10T04:00:00Z'), fin: d('2026-07-10T05:00:00Z') }],
      [{ instante: d('2026-07-10T04:30:00Z'), fin: null, tipo: 'FALLA', codigo_falla_id: null }]);
    expect(bl.map((b) => b.estado)).toEqual(['ENCENDIDO', 'MANTENIMIENTO', 'ENCENDIDO', 'APAGADO']);
    expect(horasPorEstado(bl)).toEqual({ ENCENDIDO: 7, APAGADO: 4, EVENTO: 0, MANTENIMIENTO: 1 });
  });
  it('ALARMA cuenta como EVENTO y REARME no', () => {
    const bl = construirBloques(d('2026-07-10T00:00:00Z'), d('2026-07-10T01:00:00Z'), [], [],
      [{ instante: d('2026-07-10T00:10:00Z'), fin: null, tipo: 'ALARMA', codigo_falla_id: null },
       { instante: d('2026-07-10T00:30:00Z'), fin: null, tipo: 'REARME', codigo_falla_id: null }]);
    expect(bl.map((b) => b.estado)).toEqual(['APAGADO', 'EVENTO', 'APAGADO']);
    expect(horasPorEstado(bl).EVENTO).toBeCloseTo(5 / 60, 2);
  });
  it('linea_tiempo cubre 0..duración total sin tope de 500', () => {
    const ses = Array.from({ length: 700 }, (_, i) => ({ inicio: new Date(Date.UTC(2026, 6, 10) + i * 2 * 60000), fin: new Date(Date.UTC(2026, 6, 10) + (i * 2 + 1) * 60000) }));
    const desde = d('2026-07-10T00:00:00Z'), hasta = d('2026-07-11T00:00:00Z');
    const lt = construirLineaTiempo(desde, construirBloques(desde, hasta, ses, [], []));
    expect(lt.length).toBeGreaterThan(500);
    expect(lt[0][1]).toBe(0);
    expect(lt[lt.length - 1][2]).toBe(1440);
    for (let i = 1; i < lt.length; i++) expect(lt[i][1]).toBe(lt[i - 1][2]);
  });
  const f = (x: { inicio: Date; fin: Date }) => [x.inicio.toISOString(), x.fin.toISOString()];
  it('sin cortes: ciclos vacío y todo el rango es previo, desde el primer día elegido', () => {
    const r = construirCiclos(d('2026-07-01T05:00:00Z'), d('2026-12-08T05:00:00Z'), []);
    expect(r.ciclos).toEqual([]);
    expect(f(r.previo!)).toEqual(['2026-07-01T05:00:00.000Z', '2026-12-08T05:00:00.000Z']);
  });
  it('un corte dentro del rango: previo + ciclo I', () => {
    const r = construirCiclos(d('2026-07-01T00:00:00Z'), d('2026-08-01T00:00:00Z'), [d('2026-07-21T15:05:00Z')]);
    expect(f(r.previo!)).toEqual(['2026-07-01T00:00:00.000Z', '2026-07-21T15:05:00.000Z']);
    expect(r.ciclos.map((x) => [x.romano, ...f(x), x.completo])).toEqual([['I', '2026-07-21T15:05:00.000Z', '2026-08-01T00:00:00.000Z', false]]);
  });
  it('dos cortes: previo + I + II; I completo y II en curso', () => {
    const r = construirCiclos(d('2026-07-01T00:00:00Z'), d('2026-08-01T00:00:00Z'), [d('2026-07-10T00:00:00Z'), d('2026-07-20T00:00:00Z')]);
    expect(f(r.previo!)).toEqual(['2026-07-01T00:00:00.000Z', '2026-07-10T00:00:00.000Z']);
    expect(r.ciclos.map((x) => [x.romano, ...f(x), x.completo])).toEqual([
      ['I', '2026-07-10T00:00:00.000Z', '2026-07-20T00:00:00.000Z', true], ['II', '2026-07-20T00:00:00.000Z', '2026-08-01T00:00:00.000Z', false]]);
  });
  it('un corte anterior a «desde»: solo previo', () => {
    const r = construirCiclos(d('2026-07-01T00:00:00Z'), d('2026-08-01T00:00:00Z'), [d('2026-06-10T00:00:00Z')]);
    expect(r.ciclos).toEqual([]);
    expect(f(r.previo!)).toEqual(['2026-07-01T00:00:00.000Z', '2026-08-01T00:00:00.000Z']);
  });
  it('un mantenimiento anterior al primer dato pero dentro del rango abre ciclo (caso CERO-058)', () => {
    const r = construirCiclos(d('2026-07-01T05:00:00Z'), d('2026-12-08T05:00:00Z'), [d('2026-07-05T22:10:00Z')]);
    expect(f(r.previo!)).toEqual(['2026-07-01T05:00:00.000Z', '2026-07-05T22:10:00.000Z']);
    expect(r.ciclos.map((x) => [x.romano, x.inicio.toISOString(), x.completo])).toEqual([['I', '2026-07-05T22:10:00.000Z', false]]);
  });
});
