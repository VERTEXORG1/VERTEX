import type { Estado } from '../../contracts/series';
import { DORD } from './dashComun';

/** Piezas de la dona: un solo aro cortado por mes, con los estados agrupados dentro de cada mes (función pura) */
export type Horas = Record<Estado, number>;
export type Linea = [Estado, number, number, string[]?][];
export interface Franja { estado: Estado; a0: number; a1: number }
export interface Pieza {
  tipo: 'mes' | 'mantenimiento';
  anio: number;
  /** 0 a 11 */
  mes: number;
  /** ms UTC */
  inicio: number;
  fin: number;
  /** Ángulos relativos al inicio de la vuelta (0 a 360) */
  a0: number;
  a1: number;
  horas: Horas;
  franjas: Franja[];
  /** Índice en `inicios` del ciclo al que pertenece; -1 si es anterior al primero */
  ciclo: number;
  /** Índice del mantenimiento de origen (solo tipo mantenimiento); -1 en los meses */
  mtto: number;
}

const BOG = 5 * 3600000; // Colombia, UTC−5: el mes empieza el día 1 a las 05:00Z
const MIN_MTTO = 3;
const PISO = 3;

/** Una franja por estado con horas: piso de min(3°, ancho/6) y el resto en proporción a las horas */
export function franjasDe(horas: Horas, a0: number, a1: number): Franja[] {
  const w = a1 - a0, act = DORD.filter((e) => horas[e] > 0);
  if (!act.length || w <= 0) return [];
  const piso = Math.min(PISO, w / 6), tot = act.reduce((s, e) => s + horas[e], 0), libre = w - piso * act.length;
  let d = a0;
  return act.map((e) => {
    const f = { estado: e, a0: d, a1: d + piso + (libre * horas[e]) / tot };
    d = f.a1;
    return f;
  });
}

/**
 * Línea de tiempo ([estado, minIni, minFin] desde `desde`) entre T0 y T1, en piezas por orden de tiempo.
 * El mes se parte donde hay un mantenimiento y donde empieza un ciclo (`inicios`). Cada mantenimiento es una pieza propia (mínimo 3°).
 */
export function donaMeses(lt: Linea, desde: number, T0: number, T1: number, mttos: { inicio: number; fin: number }[], inicios: number[]): Pieza[] {
  if (!(T1 > T0)) return [];
  const mt = mttos.map((m, i) => ({ i, a: Math.max(m.inicio, T0), b: Math.min(m.fin, T1) })).filter((m) => m.b > m.a).sort((x, y) => x.a - y.a);
  const segs: { a: number; b: number; mtto: number }[] = [];
  let t = T0;
  for (const m of mt) {
    const a = Math.max(m.a, t);
    if (m.b <= a) continue;
    if (a > t) segs.push({ a: t, b: a, mtto: -1 });
    segs.push({ a, b: m.b, mtto: m.i });
    t = m.b;
  }
  if (t < T1) segs.push({ a: t, b: T1, mtto: -1 });

  const sinAng = (tipo: Pieza['tipo'], inicio: number, fin: number, mtto: number): Pieza => {
    const q = new Date(inicio - BOG);
    return { tipo, anio: q.getUTCFullYear(), mes: q.getUTCMonth(), inicio, fin, a0: 0, a1: 0, horas: { ENCENDIDO: 0, APAGADO: 0, EVENTO: 0, MANTENIMIENTO: 0 }, franjas: [], ciclo: inicios.findLastIndex((x) => x <= inicio), mtto };
  };
  const ps: Pieza[] = [];
  for (const s of segs) {
    if (s.mtto >= 0) { ps.push(sinAng('mantenimiento', s.a, s.b, s.mtto)); continue; }
    const cortes = inicios.filter((x) => x > s.a && x < s.b);
    for (let p = s.a; p < s.b;) {
      const q = new Date(p - BOG);
      const e = Math.min(s.b, Date.UTC(q.getUTCFullYear(), q.getUTCMonth() + 1, 1) + BOG, ...cortes.filter((x) => x > p));
      ps.push(sinAng('mes', p, e, -1));
      p = e;
    }
  }

  // Grados: el mantenimiento tiene un mínimo; el resto de piezas se reparte lo que queda, en proporción a su duración
  const dur = (p: Pieza) => p.fin - p.inicio;
  const total = ps.reduce((s, p) => s + dur(p), 0), durMes = ps.filter((p) => p.tipo === 'mes').reduce((s, p) => s + dur(p), 0);
  const ang = ps.map((p) => (p.tipo === 'mantenimiento' ? Math.max(MIN_MTTO, (dur(p) / total) * 360) : 0));
  const sumM = ang.reduce((s, x) => s + x, 0);
  ps.forEach((p, i) => { if (p.tipo === 'mes') ang[i] = (Math.max(360 - sumM, 0) * dur(p)) / durMes; });
  const sumA = ang.reduce((s, x) => s + x, 0);
  let acc = 0;
  ps.forEach((p, i) => {
    p.a0 = acc;
    acc += (ang[i] * 360) / sumA;
    p.a1 = i === ps.length - 1 ? 360 : acc;
    for (const [e, a, b] of lt) p.horas[e] += Math.max(0, Math.min(b, (p.fin - desde) / 60000) - Math.max(a, (p.inicio - desde) / 60000)) / 60;
    p.franjas = p.tipo === 'mantenimiento' ? [{ estado: 'MANTENIMIENTO', a0: p.a0, a1: p.a1 }] : franjasDe(p.horas, p.a0, p.a1);
  });
  return ps;
}
