import type { Agregacion, Ambito, Banda, SeriesGraficas, VariableId } from '../../../contracts/graficas';
import { GAGR, GAMB, GOPN, GVI } from './datosGraficas';
import type { VarGraf } from './datosGraficas';

/** Gráfica SVG, lectura, tabla y CSV de la pestaña Gráficas: port literal de gChart/gLect/gCSV del boceto C3 (2991–3160) */

export const esc = (s: unknown): string => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c] as string);
export const fx = (n: number, d = 0): string => Number(n).toLocaleString('es-CO', { minimumFractionDigits: d, maximumFractionDigits: d });
export const fxA = (n: number): string => {
  const a = Math.abs(n);
  return fx(n, a >= 100 ? 0 : a >= 10 ? 1 : 2);
};

const D2 = (n: number) => String(n).padStart(2, '0');
const MS_H = 3_600_000;
const MS_DIA = 24 * MS_H;
/** Colombia = UTC−5 todo el año */
const OFFSET_COL = -5 * MS_H;
const colParts = (ms: number) => {
  const d = new Date(ms + OFFSET_COL);
  return { y: d.getUTCFullYear(), mo: d.getUTCMonth() + 1, d: d.getUTCDate(), h: d.getUTCHours(), mi: d.getUTCMinutes() };
};
/** «dd/mm hh:mm» en hora de Colombia */
export const gT = (ms: number): string => {
  const p = colParts(ms);
  return `${D2(p.d)}/${D2(p.mo)} ${D2(p.h)}:${D2(p.mi)}`;
};
/** «AAAA-MM-DD hh:mm» en hora de Colombia (CSV) */
export const gISO = (ms: number): string => {
  const p = colParts(ms);
  return `${p.y}-${D2(p.mo)}-${D2(p.d)} ${D2(p.h)}:${D2(p.mi)}`;
};
export const gDM = (s: string): string => s.slice(8, 10) + '/' + s.slice(5, 7);

export const pasoMs = (agr: Agregacion): number => (agr === '5' ? 5 * 60_000 : agr === 'h' ? MS_H : MS_DIA);

export interface SerieG {
  v: VarGraf;
  c: string;
  d: [number, number | null][];
}

/** Series de las variables que aplican en el ámbito (catálogo y respuesta) con su color por posición en la lista elegida */
export function construirSeries(resp: SeriesGraficas | null, ids: VariableId[], amb: Ambito, cols: string[]): SerieG[] {
  if (!resp) return [];
  return ids
    .filter((id) => GVI[id]?.amb.includes(amb) && !resp.noAplican.includes(id))
    .map((id) => ({
      v: GVI[id],
      c: cols[ids.indexOf(id)] ?? cols[0],
      d: resp.puntos.map((p) => [Date.parse(p.t), p.v[id] ?? null] as [number, number | null]),
    }));
}

/** Rango de tiempo del gráfico: el efectivo de la respuesta (con 5 min, las últimas 48 h) */
export function rangoT(resp: SeriesGraficas): [number, number, number] {
  const st = pasoMs(resp.agr);
  const t0 = Date.parse(resp.desde);
  let t1 = Date.parse(resp.hasta);
  const ult = resp.puntos.length ? Date.parse(resp.puntos[resp.puntos.length - 1].t) + st : t0 + st;
  if (!(t1 > t0)) t1 = ult;
  return [t0, t1, st];
}

export function gCorr(a: [number, number | null][], b: [number, number | null][]): number | null {
  const p = a.map((x, i) => [x[1], b[i] ? b[i][1] : null] as [number | null, number | null]).filter((q): q is [number, number] => q[0] != null && q[1] != null);
  const n = p.length;
  if (n < 3) return null;
  const mx = p.reduce((s, [x]) => s + x, 0) / n;
  const my = p.reduce((s, [, y]) => s + y, 0) / n;
  let sxy = 0, sxx = 0, syy = 0;
  p.forEach(([x, y]) => { sxy += (x - mx) * (y - my); sxx += (x - mx) ** 2; syy += (y - my) ** 2; });
  return sxx && syy ? sxy / Math.sqrt(sxx * syy) : null;
}
/** Retraso (en intervalos) de b respecto de a con la correlación más alta */
export function gLag(a: [number, number | null][], b: [number, number | null][]): [number, number | null] {
  let best: [number, number | null] = [0, gCorr(a, b)];
  for (let k = 1; k <= 3; k++) {
    const r = gCorr(a.slice(0, -k), b.slice(k));
    if (r != null && (best[1] == null || Math.abs(r) > Math.abs(best[1]) + 0.02)) best = [k, r];
  }
  return best;
}

/** Lectura bajo la gráfica (HTML con textos escapados) */
export function gLect(ser: SerieG[], st: number): string {
  if (ser.length < 2) return 'Elige al menos 2 variables que apliquen en este ámbito.';
  const [k, r] = gLag(ser[0].d, ser[1].d);
  if (r == null) return 'Sin datos suficientes para comparar.';
  const fuerza = Math.abs(r) >= 0.7 ? 'fuerte' : Math.abs(r) >= 0.4 ? 'moderada' : 'débil';
  const ret = st === MS_DIA ? k + ' d' : st === MS_H ? k + ' h' : k * 5 + ' min';
  return `<b>${esc(ser[0].v.n)}</b> y <b>${esc(ser[1].v.n)}</b>: relación ${fuerza} ${r >= 0 ? 'en la misma dirección' : 'en dirección contraria'} (r = ${fx(r, 2)})${k ? `; el mejor ajuste aparece con ${ret} de retraso de la segunda` : ''}. <small>Correlación no es causa: confirmar con la Bandeja y las órdenes.</small>`;
}

export interface OpcionesChart {
  doble: boolean;
  eje: Partial<Record<VariableId, 'I' | 'D'>>;
  bandas: { lote: boolean; paro: boolean; corte: boolean };
  amb: Ambito;
}

export function gChart(ser: SerieG[], resp: SeriesGraficas, o: OpcionesChart): string {
  const [t0, t1, st] = rangoT(resp);
  const W = 1100, H = 330, ml = 64, mr = o.doble ? 64 : 18, mt = 24, mb = 34, pw = W - ml - mr, ph = H - mt - mb;
  const X = (t: number) => ml + ((Math.min(t, t1) - t0) / (t1 - t0 || 1)) * pw;
  const eje = (s: SerieG) => (o.doble ? o.eje[s.v.id] || 'I' : 'I');
  const rango = (arr: SerieG[]): [number, number] => {
    let mn = Infinity, mx = -Infinity;
    arr.forEach((s) => {
      s.d.forEach(([, y]) => { if (y != null) { mn = Math.min(mn, y); mx = Math.max(mx, y); } });
      (s.v.ref || []).forEach(([r]) => { mn = Math.min(mn, r); mx = Math.max(mx, r); });
    });
    if (!isFinite(mn)) { mn = 0; mx = 1; }
    if (mn === mx) { mn -= 1; mx += 1; }
    const p = (mx - mn) * 0.08;
    return [mn - p, mx + p];
  };
  const dom = { I: rango(ser.filter((s) => eje(s) === 'I')), D: rango(ser.filter((s) => eje(s) === 'D')) };
  const Y = (s: SerieG, y: number) => {
    const r = o.doble ? dom[eje(s) as 'I' | 'D'] : rango([s]);
    return mt + ph - ((y - r[0]) / (r[1] - r[0])) * ph;
  };
  let h = `<svg id="gSvg" class="gsvg" viewBox="0 0 ${W} ${H}" role="img" aria-label="Gráfica: ${esc(ser.map((s) => s.v.n).join(', '))}">`;
  const banda = (a: number, b: number | null, cls: string, txt: string) => {
    const fin = b ?? t1;
    if (fin <= t0 || a >= t1) return '';
    const x0 = X(Math.max(a, t0)), x1 = X(Math.min(fin, t1));
    return `<rect class="${cls}" x="${x0.toFixed(1)}" y="${mt}" width="${Math.max(2, x1 - x0).toFixed(1)}" height="${ph}"><title>${esc(txt)}</title></rect>` + (x1 - x0 > 70 ? `<text class="gbt" x="${(x0 + 4).toFixed(1)}" y="${mt + 12}">${esc(txt.split(' · ')[0])}</text>` : '');
  };
  const poner = (lista: Banda[], cls: (i: number) => string) => lista.forEach((b, i) => { h += banda(Date.parse(b.inicio), b.fin ? Date.parse(b.fin) : null, cls(i), b.texto); });
  if (o.bandas.lote && 'LP'.includes(o.amb)) poner(resp.bandas.lotes, (i) => 'gband' + (i % 2 ? ' l1' : ''));
  if (o.bandas.paro) poner(resp.bandas.paros, () => 'gparo');
  if (o.bandas.corte) poner(resp.bandas.cortes, () => 'gcorte');
  const hayI = ser.some((s) => eje(s) === 'I'), hayD = ser.some((s) => eje(s) === 'D');
  for (let k = 0; k <= 4; k++) {
    const y = mt + (ph * k) / 4;
    const lab = (r: [number, number]) => fxA(r[1] - ((r[1] - r[0]) * k) / 4);
    h += `<path class="ggl" d="M${ml} ${y}H${ml + pw}"/>`;
    if (!o.doble) h += `<text x="${ml - 6}" y="${y + 3}" text-anchor="end">${100 - k * 25} %</text>`;
    else {
      if (hayI) h += `<text x="${ml - 6}" y="${y + 3}" text-anchor="end">${lab(dom.I)}</text>`;
      if (hayD) h += `<text x="${ml + pw + 6}" y="${y + 3}">${lab(dom.D)}</text>`;
    }
  }
  h += `<path class="gax" d="M${ml} ${mt}V${mt + ph}H${ml + pw}"/>`;
  // Marcas del eje X a horas redondas de Colombia
  const horas = (t1 - t0) / MS_H;
  const pasoH = horas <= 30 ? 6 : horas <= 60 ? 12 : 24 * Math.max(1, Math.ceil(horas / 24 / 10));
  const pasoT = pasoH * MS_H;
  for (let tc = Math.ceil((t0 + OFFSET_COL) / pasoT) * pasoT; tc - OFFSET_COL <= t1; tc += pasoT) {
    const t = tc - OFFSET_COL;
    h += `<path class="gax" d="M${X(t).toFixed(1)} ${mt + ph}v5"/><text x="${X(t).toFixed(1)}" y="${mt + ph + 18}" text-anchor="middle">${tc % MS_DIA === 0 ? gT(t).slice(0, 5) : gT(t).slice(6)}</text>`;
  }
  const uni = (k: string) => [...new Set(ser.filter((s) => eje(s) === k).map((s) => s.v.u))].join(' · ');
  if (!o.doble) h += `<text class="gbt" x="4" y="12">% del rango propio de cada variable</text>`;
  else {
    if (hayI) h += `<text class="gbt" x="4" y="12">◧ ${esc(uni('I'))}</text>`;
    if (hayD) h += `<text class="gbt" x="${W - 4}" y="12" text-anchor="end">${esc(uni('D'))} ◨</text>`;
  }
  ser.forEach((s) => (s.v.ref || []).forEach(([rv, rn]) => {
    const y = Y(s, rv);
    if (y < mt || y > mt + ph) return;
    h += `<path d="M${ml} ${y.toFixed(1)}H${ml + pw}" stroke="${s.c}" stroke-dasharray="6 4" opacity=".75" fill="none"/><text x="${ml + pw - 4}" y="${(y - 4).toFixed(1)}" text-anchor="end" style="fill:${s.c}">${fxA(rv)} ${esc(s.v.u)} · ${esc(rn)}</text>`;
  }));
  ser.forEach((s) => {
    let p = '', up = false;
    s.d.forEach(([t, y]) => {
      if (y == null) { up = false; return; }
      p += (up ? 'L' : 'M') + X(t + st / 2).toFixed(1) + ' ' + Y(s, y).toFixed(1);
      up = true;
    });
    h += `<path d="${p}" fill="none" stroke="${s.c}" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round"/>`;
    // Puntos sueltos (con huecos a ambos lados) o pocos puntos: marca visible
    s.d.forEach(([t, y], k) => {
      if (y == null) return;
      const solo = (k === 0 || s.d[k - 1][1] == null) && (k === s.d.length - 1 || s.d[k + 1][1] == null);
      if (s.d.length <= 8 || solo) h += `<circle cx="${X(t + st / 2).toFixed(1)}" cy="${Y(s, y).toFixed(1)}" r="3.5" fill="${s.c}"/>`;
    });
  });
  if (ser.length) {
    ser[0].d.forEach(([t], k) => {
      const x0 = X(t), x1 = X(t + st);
      h += `<rect class="ghov" x="${x0.toFixed(1)}" y="${mt}" width="${Math.max(1, x1 - x0).toFixed(1)}" height="${ph}"><title>${gT(t)}\n${ser.map((s) => `${esc(s.v.n)}: ${s.d[k][1] == null ? '—' : fxA(s.d[k][1] as number)} ${esc(s.v.u)}`).join('\n')}</title></rect>`;
    });
  }
  return h + '</svg>';
}

/** Filas de la tabla mín/prom/máx */
export function estadisticas(ser: SerieG[]) {
  return ser.map((s) => {
    const y = s.d.map((p) => p[1]).filter((x): x is number => x != null);
    return { s, n: y.length, min: y.length ? Math.min(...y) : null, prom: y.length ? y.reduce((a, b) => a + b, 0) / y.length : null, max: y.length ? Math.max(...y) : null };
  });
}

/** CSV del boceto: separador «;», coma decimal, BOM, instante en hora de Colombia */
export function gCSV(ser: SerieG[]): string {
  const n = (x: number | null) => (x == null ? '' : String(Math.round(x * 1000) / 1000).replace('.', ','));
  const filas = ['instante (hora de Colombia);' + ser.map((s) => `${s.v.n} (${s.v.u}) [${s.v.col}]`).join(';')].concat(
    ser[0].d.map(([t], k) => gISO(t) + ';' + ser.map((s) => n(s.d[k][1])).join(';')),
  );
  return '﻿' + filas.join('\r\n');
}
export const nombreArchivo = (obj: string, desde: string, hasta: string, agr: Agregacion): string => (obj + '_' + desde + '_' + hasta + '_' + agr).replace(/[^\w-]+/g, '_');

/** Para el SVG exportado: estilos propios con los colores del tema */
export function svgExportable(sv: SVGElement, c: (k: string) => string): string {
  const k = sv.cloneNode(true) as SVGElement;
  k.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
  k.insertAdjacentHTML('afterbegin', `<style>text{font:10.5px Consolas,monospace;fill:${c('--mute')}}.gbt{font-size:9.5px}.ggl{stroke:${c('--ln')};fill:none}.gax{stroke:${c('--ln2')};fill:none}.gband{fill:${c('--dat')};opacity:.06}.gband.l1{opacity:.12}.gparo{fill:${c('--err')};opacity:.13}.gcorte{fill:${c('--off')};opacity:.28}.ghov{fill:transparent}</style><rect width="100%" height="100%" fill="${c('--pan')}"/>`);
  return k.outerHTML;
}

export const textoAgr = (a: Agregacion) => GAGR[a];
export const textoOp = (v: VarGraf) => `${GOPN[v.a]}`;
export const textoAmb = (a: Ambito) => GAMB[a];
