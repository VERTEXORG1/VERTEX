import jwt from 'jsonwebtoken';
import request from 'supertest';
import { beforeEach, describe, expect, it, vi } from 'vitest';

const repo = vi.hoisted(() => ({ leerLoteHistorial: vi.fn(), leerFuentesHistorial: vi.fn() }));
vi.mock('../historial.repository', () => repo);

import { createApp } from '../../../app';
import { armarHistorial } from '../historial.service';

const D = (s: string) => new Date(s);
const aud = (accion: string, fecha: string, va: object | null, vn: object | null, extra: object = {}) => ({
  accion, fecha: D(fecha), username: 'admin', valor_anterior: va && JSON.stringify(va), valor_nuevo: vn && JSON.stringify(vn),
  motivo: 'L4-2612-01: nota de la persona', ...extra,
});
const plan = (campo: string | null, despues: string | null, cuando: string, extra: object = {}) => ({
  tipo: 'LOTE', campo, antes: null, despues: despues ? D(despues) : null, origen: 'PERSONA', quien: 'admin', motivo: 'm', cambiado_en: D(cuando),
  antes_json: null, despues_json: null, ...extra,
});
const fuentes = (planes: object[] = [], auditoria: object[] = [], cierres: object[] = []) =>
  armarHistorial({ planes, auditoria, cierres } as never);

describe('historial de lote', () => {
  it('cierre: un solo evento con m² y fin real, sin repetir las filas de HistorialPlanes, más reciente primero', () => {
    const r = fuentes(
      [plan('FIN_REAL', '2026-12-09T11:00:00Z', '2026-12-09T11:05:00Z'),
        plan('INICIO_REAL', '2026-12-01T13:05:00Z', '2026-12-09T11:05:00Z', { origen: 'SISTEMA', quien: null })],
      [aud('PROD_INICIAR', '2026-12-01T13:05:00Z', { estado: 'PROGRAMADO' }, { estado: 'EN_PROCESO', tramo: 1 }),
        aud('PROD_LOTE_CERRAR', '2026-12-12T09:00:00Z', null, { version: 1, fin_real: '2026-12-09T11:00:00', kwh_ceros: 9 })],
      [{ version: 1, m2_censado: null, m2_digitado_primera: 66240, m2_digitado_segunda: 4320, m2_digitado_tercera: null, m2_digitado_rotura: 1440 }],
    );
    expect(r.map((e) => e.cambio)).toEqual(['Cierre del lote', 'Inicio']);
    expect(r[0].detalle).toEqual([
      { campo: 'Fin real', antes: null, despues: '2026-12-09T11:00:00.000Z' },
      { campo: 'm² 1.ª', antes: null, despues: '66240' },
      { campo: 'm² 2.ª', antes: null, despues: '4320' },
      { campo: 'm² rotura', antes: null, despues: '1440' },
    ]);
    expect(r[1].detalle).toContainEqual({ campo: 'Estado', antes: 'Programado', despues: 'En curso' });
    expect(r[1].detalle).toContainEqual({ campo: 'Inicio real', antes: null, despues: '2026-12-01T13:05:00.000Z' });
    expect(r[1].motivo).toBe('nota de la persona');
  });

  it('cambio de umbral y corrección de inicio', () => {
    const r = fuentes(
      [plan(null, null, '2026-12-02T00:00:00Z', { tipo: 'PROGRAMA', antes_json: '{"umbral_pct":10.00,"codigo":"x"}', despues_json: '{"umbral_pct":12.50,"codigo":"x"}' })],
      [aud('PROD_CORREGIR_INICIO', '2026-12-03T00:00:00Z', { inicio_real: '2026-12-01T06:23:00' }, { inicio_real: '2026-12-01T08:00:00' })],
    );
    expect(r[0]).toMatchObject({ cambio: 'Inicio real corregido', detalle: [{ campo: 'Inicio real', antes: '2026-12-01T06:23:00.000Z', despues: '2026-12-01T08:00:00.000Z' }] });
    expect(r[1]).toMatchObject({ cambio: 'Umbral', detalle: [{ campo: 'Umbral', antes: '10', despues: '12.5' }] });
  });

  it('programa cargado muestra los valores con que se cargó, no los corregidos después', () => {
    const r = armarHistorial({
      planes: [[10, 12, '03'], [8, 10, '02']].map(([a, d, dia]) => plan(null, null, `2026-12-${dia}T00:00:00Z`, { tipo: 'PROGRAMA', antes_json: `{"umbral_pct":${a}}`, despues_json: `{"umbral_pct":${d}}` })),
      auditoria: [aud('PROD_PROGRAMA_CARGAR', '2026-12-01T00:00:00Z', null, { filas: 9 })], cierres: [],
    } as never, { inicio_prog: D('2026-12-05T05:00:00Z'), fin_prog: D('2026-12-09T05:00:00Z'), m2_necesidad: 68000, umbral_pct: 12 });
    expect(r.map((e) => e.cambio)).toEqual(['Umbral', 'Umbral', 'Programa cargado']);
    expect(r[2].detalle).toEqual([
      { campo: 'Inicio programado', antes: null, despues: '2026-12-05T05:00:00.000Z' }, { campo: 'Fin programado', antes: null, despues: '2026-12-09T05:00:00.000Z' },
      { campo: 'm² requeridos', antes: null, despues: '68000' }, { campo: 'Umbral', antes: null, despues: '8' },
    ]);
  });

  it('sin auditoría de carga usa la creación del lote, y la carga siempre es el primer cambio', () => {
    const r = armarHistorial({ planes: [], auditoria: [aud('PROD_INICIAR', '2026-07-01T13:00:00Z', null, { inicio_real: '2026-07-01T13:00:00' })], cierres: [] } as never,
      { creado_en: D('2026-12-11T18:00:00Z'), creado_por: 'director', m2_necesidad: 171000 });
    expect(r.map((e) => [e.cambio, e.quien])).toEqual([['Inicio', 'admin'], ['Programa cargado', 'director']]);
    expect(r[1].detalle).toEqual([{ campo: 'm² requeridos', antes: null, despues: '171000' }]);
  });

  it('siguiente lote absorbe sus fechas y el vencimiento sale una vez, como Sistema', () => {
    const r = fuentes(
      [plan('INICIO_REAL', '2026-12-04T05:08:00Z', '2026-12-04T05:08:00Z', { motivo: 'sigue' }),
        plan('FIN_VIGENTE', '2026-12-08T00:00:00Z', '2026-12-04T05:08:00Z', { motivo: 'sigue' }),
        plan('FIN_ABIERTO', '2026-12-08T00:10:00Z', '2026-12-08T00:10:00Z', { origen: 'SISTEMA', quien: null })],
      [aud('PROD_LOTE_SIGUIENTE', '2026-12-09T00:00:00Z', { lote_cerrado: 'L1-2607-01' }, { inicio_real: '2026-12-04T05:08:00' }, { motivo: 'sigue' }),
        aud('PROD_LOTE_VENCER', '2026-12-09T00:00:01Z', null, { fin_abierto_en: '2026-12-08T00:10:00' }, { username: null })],
    );
    expect(r.map((e) => [e.cambio, e.quien])).toEqual([['Venció sin cierre', 'Sistema'], ['Siguiente lote', 'admin']]);
    expect(r[1].detalle.map((d) => d.campo)).toEqual(['Lote anterior', 'Inicio real', 'Fin tentativo']);
  });

  it('JSON dañado, acción y campo desconocidos no rompen la respuesta', () => {
    const r = fuentes(
      [plan('OTRO_CAMPO', null, '2026-12-01T00:00:00Z'), plan(null, null, '2026-12-01T00:00:00Z', { tipo: 'PROGRAMA', antes_json: '{mal', despues_json: '[1]' })],
      [aud('PROD_NUEVA', '2026-12-02T00:00:00Z', null, null, { valor_nuevo: '{roto' })],
    );
    expect(r.map((e) => [e.cambio, e.detalle])).toEqual([['Otro cambio', []], ['Programa modificado', []]]);
  });

  it('máximo 200 eventos', () => {
    expect(fuentes([], Array.from({ length: 250 }, () => aud('PROD_DETENER', '2026-12-02T00:00:00Z', null, null)))).toHaveLength(200);
  });
});

describe('GET /api/produccion/lotes/:id/historial', () => {
  const token = jwt.sign({ userId: '11111111-1111-1111-1111-111111111111', username: 'u', email: null, rol: ['GERENTE'] }, process.env.JWT_SECRET as string, { expiresIn: '1h' });
  const pedir = (id: string) => request(createApp()).get(`/api/produccion/lotes/${id}/historial`).set('Authorization', `Bearer ${token}`);

  beforeEach(() => { vi.clearAllMocks(); });

  it('sin sesión 401', async () => {
    expect((await request(createApp()).get('/api/produccion/lotes/1/historial')).status).toBe(401);
  });
  it('id inválido 400 y lote inexistente 404', async () => {
    repo.leerLoteHistorial.mockResolvedValue(null);
    expect((await pedir('abc')).status).toBe(400);
    expect((await pedir('0')).status).toBe(400);
    expect((await pedir('999')).status).toBe(404);
    expect(repo.leerFuentesHistorial).not.toHaveBeenCalled();
  });
  it('responde { eventos }', async () => {
    repo.leerLoteHistorial.mockResolvedValue({ lote_id: 1, codigo: 'L1', programa_id: 1, creado_en: null });
    repo.leerFuentesHistorial.mockResolvedValue({ planes: [], cierres: [], auditoria: [aud('PROD_PROGRAMA_CARGAR', '2026-12-01T00:00:00Z', null, { lotes: 24 })] });
    const r = await pedir('1');
    expect(r.status).toBe(200);
    expect(r.body).toEqual({ eventos: [{ cuando: '2026-12-01T00:00:00.000Z', quien: 'admin', cambio: 'Programa cargado', detalle: [], motivo: 'nota de la persona' }] });
  });
});
