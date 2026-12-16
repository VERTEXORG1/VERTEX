import { describe, expect, it } from 'vitest';
import type { Estado } from '../../contracts/series';
import { donaMeses, franjasDe, type Linea } from './donaMeses';

const t = (iso: string) => Date.parse(iso);
const D0 = t('2026-07-01T05:00:00Z');
const min = (iso: string) => (t(iso) - D0) / 60000;
const suma = (xs: number[]) => xs.reduce((a, b) => a + b, 0);
const horasLt = (lt: Linea, a: number, b: number) => {
  const h: Record<Estado, number> = { ENCENDIDO: 0, APAGADO: 0, EVENTO: 0, MANTENIMIENTO: 0 };
  for (const [e, x, y] of lt) h[e] += Math.max(0, Math.min(y, (b - D0) / 60000) - Math.max(x, (a - D0) / 60000)) / 60;
  return h;
};
const FIN = t('2026-12-01T05:00:00Z');
const LT: Linea = [
  ['ENCENDIDO', 0, min('2026-07-10T00:00:00Z')], ['EVENTO', min('2026-07-10T00:00:00Z'), min('2026-07-10T00:05:00Z')],
  ['APAGADO', min('2026-07-10T00:05:00Z'), min('2026-08-03T00:00:00Z')], ['MANTENIMIENTO', min('2026-08-03T00:00:00Z'), min('2026-08-05T00:00:00Z')],
  ['ENCENDIDO', min('2026-08-05T00:00:00Z'), min('2026-10-31T05:00:00Z') + 600], ['EVENTO', min('2026-10-31T05:00:00Z') + 600, min('2026-10-31T05:00:00Z') + 601],
  ['ENCENDIDO', min('2026-10-31T05:00:00Z') + 601, (FIN - D0) / 60000],
];
const MT = [{ inicio: t('2026-08-03T00:00:00Z'), fin: t('2026-08-05T00:00:00Z') }];

describe('donaMeses', () => {
  const ps = donaMeses(LT, D0, D0, FIN, MT, [t('2026-08-05T00:00:00Z')]);
  it('los ángulos suman exactamente 360° y van seguidos', () => {
    expect(suma(ps.map((p) => p.a1 - p.a0))).toBeCloseTo(360, 9);
    expect(ps[0].a0).toBe(0);
    expect(ps[ps.length - 1].a1).toBe(360);
    ps.slice(1).forEach((p, i) => expect(p.a0).toBeCloseTo(ps[i].a1, 9));
  });
  it('las horas de todas las piezas son las de la línea de tiempo entre T0 y T1', () => {
    const esp = horasLt(LT, D0, FIN);
    for (const e of ['ENCENDIDO', 'APAGADO', 'EVENTO', 'MANTENIMIENTO'] as Estado[]) expect(suma(ps.map((p) => p.horas[e]))).toBeCloseTo(esp[e], 6);
  });
  it('el mantenimiento que cruza de mes es una sola pieza y parte el mes', () => {
    const m = ps.filter((p) => p.tipo === 'mantenimiento');
    expect(m).toHaveLength(1);
    const cruza = donaMeses(LT, D0, D0, FIN, [{ inicio: t('2026-08-31T05:00:00Z') - 86400000, fin: t('2026-09-01T05:00:00Z') + 86400000 }], []);
    expect(cruza.filter((p) => p.tipo === 'mantenimiento')).toHaveLength(1);
    expect(cruza.filter((p) => p.tipo === 'mes').map((p) => `${p.anio}-${p.mes}`)).toEqual(['2026-6', '2026-7', '2026-8', '2026-9', '2026-10']);
  });
  it('mantenimiento de 3° como mínimo y orden ENCENDIDO, APAGADO, EVENTO dentro del mes', () => {
    const corto = donaMeses(LT, D0, D0, FIN, [{ inicio: t('2026-08-03T00:00:00Z'), fin: t('2026-08-03T01:00:00Z') }], []);
    const m = corto.find((p) => p.tipo === 'mantenimiento')!;
    expect(m.a1 - m.a0).toBeCloseTo(3, 9);
    const jul = ps.find((p) => p.mes === 6)!;
    expect(jul.franjas.map((f) => f.estado)).toEqual(['ENCENDIDO', 'APAGADO', 'EVENTO']);
  });
  it('piso por estado: un evento de 5 min ocupa 3° (o ancho/6) y un estado sin horas no tiene franja', () => {
    const jul = ps.find((p) => p.mes === 6)!;
    const ev = jul.franjas.find((f) => f.estado === 'EVENTO')!;
    expect(ev.a1 - ev.a0).toBeGreaterThanOrEqual(Math.min(3, (jul.a1 - jul.a0) / 6) - 1e-9);
    expect(suma(jul.franjas.map((f) => f.a1 - f.a0))).toBeCloseTo(jul.a1 - jul.a0, 9);
    const solo = franjasDe({ ENCENDIDO: 10, APAGADO: 0, EVENTO: 0, MANTENIMIENTO: 0 }, 0, 40);
    expect(solo).toEqual([{ estado: 'ENCENDIDO', a0: 0, a1: 40 }]);
    const peq = franjasDe({ ENCENDIDO: 1000, APAGADO: 0, EVENTO: 0.01, MANTENIMIENTO: 0 }, 0, 6);
    expect(peq[1].a1 - peq[1].a0).toBeGreaterThanOrEqual(1 - 1e-9);
  });
  it('un mes partido por un ciclo nuevo queda en dos piezas con su ciclo', () => {
    const a = ps.filter((p) => p.anio === 2026 && p.mes === 7);
    expect(a.map((p) => p.tipo)).toEqual(['mes', 'mantenimiento', 'mes']);
    expect(a.map((p) => p.ciclo)).toEqual([-1, -1, 0]);
  });
  it('el mes cambia a las 05:00Z (medianoche de Colombia)', () => {
    const r = donaMeses([['ENCENDIDO', 0, 100000]], D0, t('2026-07-31T04:00:00Z'), t('2026-08-01T06:00:00Z'), [], []);
    expect(r.map((p) => [p.mes, p.fin])).toEqual([[6, t('2026-08-01T05:00:00Z')], [7, t('2026-08-01T06:00:00Z')]]);
  });
});
