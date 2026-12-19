/*
 * Pestaña «05 · PRODUCCIÓN» del boceto C3 (boceto_C3_trabajo.html, líneas 1710–1859): Flujo y Calendario como texto SVG/HTML.
 * Mismas cadenas del boceto; solo cambian los datos (contrato produccion.ts). Lo que falta es «—». Todo bucle tiene tope fijo.
 */
import type { DetalleLoteC3, RespuestaProduccionC3 } from '../../../contracts/produccion';
import { LCOLV, MAX_FILAS, diaEnMes, esc, fx, hoyEnMes, lineaResaltada, mesNombre, seisFilas } from './datosProd';

/** Azul del borde de las piezas esmaltadas (--dat), único para todas las líneas: parte de la dona hecha en meses anteriores */
export const COLOR_PREVIO = '#2BE0F0';
/** Dona en dos partes: azul lo hecho antes del período y, a continuación, el color de la línea para lo del período */
export function anilloDoble(cx: number, cy: number, r: number, w: number, total: number | null, previo: number, color: string): string {
  const t = Math.max(0, Math.min(1, total ?? 0)), p = Math.max(0, Math.min(t, previo));
  if (p <= 0) return anillo(cx, cy, r, w, total, color);
  const C = 2 * Math.PI * r;
  const arco = (f: number, desde: number, col: string, cl: string) => `<circle class="${cl}" cx="${cx}" cy="${cy}" r="${r}" fill="none" stroke="${col}" stroke-width="${w}" stroke-dasharray="${(C * f).toFixed(1)} ${C.toFixed(1)}" transform="rotate(${(-90 + 360 * desde).toFixed(1)} ${cx} ${cy})"/>`;
  return `<circle cx="${cx}" cy="${cy}" r="${r}" fill="none" stroke="#1F3038" stroke-width="${w}"/>${arco(p, 0, COLOR_PREVIO, 'prd-previo')}${t > p ? arco(t - p, p, color, 'prd-actual') : ''}`;
}
/** Porcentajes enteros que suman 100 (mayor resto) */
export function enteros100(v: number[]): number[] {
  const tot = v.reduce((a, b) => a + b, 0);
  if (!(tot > 0)) return v.map(() => 0);
  const e = v.map((x) => (x / tot) * 100), r = e.map(Math.floor);
  const falta = 100 - r.reduce((a, b) => a + b, 0);
  e.map((x, i) => ({ i, d: x - r[i] })).sort((a, b) => b.d - a.d || a.i - b.i).slice(0, falta).forEach(({ i }) => { r[i]++; });
  return r;
}

export function anillo(cx: number, cy: number, r: number, w: number, frac0: number | null, color: string, fondo = '#1F3038'): string {
  const C = 2 * Math.PI * r, f = Math.max(0, Math.min(1, frac0 ?? 0));
  return `<circle cx="${cx}" cy="${cy}" r="${r}" fill="none" stroke="${fondo}" stroke-width="${w}"/>` +
    `<circle class="prd-sweep" cx="${cx}" cy="${cy}" r="${r}" fill="none" stroke="${color}" stroke-width="${w}" stroke-dasharray="${(C * f).toFixed(1)} ${C.toFixed(1)}" transform="rotate(-90 ${cx} ${cy})"/>`;
}

/** Cinta del boceto; `activa` = aspecto (apagada: rayada); `anima` = baldosas en movimiento */
export function cintaSVG(x0: number, x1: number, y: number, h: number, activa: boolean, anima: boolean, id: string, glazeX: number | null): string {
  let tiles = '';
  for (let x = x0 - 44, n = 0; x < x1 + 44 && n < 80; x += 44, n++) tiles += `<rect x="${x}" y="${y - h / 2 + 5}" width="30" height="${h - 10}" rx="1"/>`;
  const b = anima ? 'prd-belt' : '';
  let s = `<defs><clipPath id="cb${id}"><rect x="${x0}" y="${y - h / 2}" width="${x1 - x0}" height="${h}"/></clipPath>`;
  if (glazeX) s += `<clipPath id="cr${id}"><rect x="${x0}" y="${y - h / 2}" width="${glazeX - x0}" height="${h}"/></clipPath><clipPath id="cg${id}"><rect x="${glazeX}" y="${y - h / 2}" width="${x1 - glazeX}" height="${h}"/></clipPath>`;
  s += `</defs><rect x="${x0}" y="${y - h / 2}" width="${x1 - x0}" height="${h}" class="prd-cinta${activa ? '' : ' prd-off'}"/>`;
  if (glazeX) {
    s += `<g clip-path="url(#cr${id})"><g class="${b}"><g class="prd-tile prd-p">${tiles}</g></g></g>`;
    s += `<g clip-path="url(#cg${id})"><g class="${b}"><g class="prd-tile prd-g">${tiles}</g></g></g>`;
  } else s += `<g clip-path="url(#cb${id})"><g class="${b}"><g class="prd-tile${activa ? ' prd-p' : ''}">${tiles}</g></g></g>`;
  if (!activa) s += `<rect x="${x0}" y="${y - h / 2}" width="${x1 - x0}" height="${h}" fill="url(#hatch)" opacity=".55"/>`;
  return s;
}

export interface SelFlujo { linea: number | null; cero: string | null; loteId: number | null; momentoActiva: boolean; rh?: number }

export function flujoHtml(R: RespuestaProduccionC3, S: SelFlujo = { linea: null, cero: null, loteId: null, momentoActiva: false }): string {
  const W = 1200, RH = S.rh ?? 98.5, F = R.flujo, filas = seisFilas(R), prom = F.kwhPorM2Prom, res = lineaResaltada(R, S.linea, S.cero);
  let s = `<svg class="prd-sheet" data-fit="prod" data-w="${W}" viewBox="0 0 ${W} ${6 * RH + 60}" role="img" aria-label="Flujo de producción">`;
  [[10, 'LÍNEA'], [90, 'CINTA (PIEZAS / MIN)'], [388, 'LOTE EN CURSO'], [684, 'M² POR LOTE'], [950, 'KWH DE LA LÍNEA'], [1090, 'KWH / M²']].forEach(([x, t]) => { s += `<text x="${x}" y="20" class="prd-lbl" style="font-size:12px">${t}</text>`; });
  filas.forEach((L, i) => {
    const y = 40 + i * RH, cy = y + 32, a = L.activa, col = a ? LCOLV[L.linea] : '#3D4E54';
    const anima = a && ((L.ppm ?? 0) > 0 || (S.momentoActiva && S.linea === L.linea));
    s += `<g class="prd-fila" data-linea="${L.linea}"${L.lote ? ` data-lote="${L.lote.loteId}"` : ''} opacity="${res != null && res !== L.linea ? .3 : 1}" style="cursor:pointer"><rect x="2" y="${y - 6}" width="${W - 4}" height="${RH - 4}" class="prd-fondo" fill="#000" fill-opacity="0"${res === L.linea ? ' stroke="#2BE0F0" stroke-width="2.5"' : ''}/>`;
    s += `<text x="10" y="${cy + 9}" font-family="Consolas,monospace" font-size="28" font-weight="700" fill="${col}">L${L.linea}</text>`;
    s += cintaSVG(90, 360, cy, 28, a, anima, 'p' + L.linea, a ? 250 : null);
    if (anima) for (let d = 0; d < 3; d++) s += `<circle cx="250" cy="${cy - 30}" r="3" fill="#2BE0F0" class="prd-drop" style="animation-delay:${d * .3}s"/>`;
    s += `<text x="90" y="${cy + 31}" font-size="12.5" fill="#86999A">${a ? `${L.ppm == null ? '—' : fx(L.ppm)} piezas/min · ${esc(L.formato ?? '—')}` : 'apagada por programa'}</text>`;
    s += `<path d="M360 ${cy}H386" stroke="${col}" stroke-width="2" ${anima ? 'class="prd-netl"' : ''}/>`;
    if (!a) { s += `<text x="392" y="${cy + 5}" font-size="13" fill="#86999A" letter-spacing="1">SIN LOTE · SIN COSTO DE OPORTUNIDAD (LÍNEA NO ACTIVA EN EL CALENDARIO)</text></g>`; return; }
    if (!L.lote) {
      s += `<text x="392" y="${cy + 5}" font-size="13" fill="#86999A" letter-spacing="1">SIN LOTE EN EL PERÍODO</text>`;
      s += `<text x="684" y="${y + 62}" font-size="13" fill="#9FB3B4">— m² · primera — %</text>`;
      s += `<rect x="950" y="${y + 14}" width="130" height="34" class="prd-hb"/><text x="1015" y="${y + 37}" text-anchor="middle" font-family="Consolas,monospace" font-size="16" fill="#FF8A4C">—</text>`;
      s += `<text x="1090" y="${cy + 3}" font-family="Consolas,monospace" font-size="22" font-weight="700" fill="#86999A">—</text></g>`;
      return;
    }
    const lo = L.lote, av = lo.avancePct, prev = Math.min(av ?? 0, lo.avancePrevioPct ?? 0);
    // Lotes de la línea en el período (campos opcionales del backend): con ellos la caja gana la flecha ▾ y el «· y N más» del mes completo
    const lm = L.lotesMes ?? [], flecha = lm.length > 0, mas = L.loteElegidoId == null && lm.length > 1 ? lm.length - 1 : 0;
    const nomLote = `${lo.codigo} · ${lo.producto} ${lo.formato}`;
    const tit = mas > 0 ? `Mes completo · lotes: ${lm.map((l) => `${l.codigo} · ${l.producto} ${l.formato}`).join(' | ')}` : nomLote;
    // La flecha ocupa x 632–660: el texto (desde x 448) se recorta con «…» para no chocar con ella; el tamaño de letra no cambia
    const ancho = flecha ? 186 : 1e4, sufijo = mas > 0 ? ` · y ${mas} más` : '';
    const recorta = (t: string, px: number, max: number): string => (t.length * px > max ? `${t.slice(0, Math.max(1, Math.floor(max / px) - 1))}…` : t);
    const cod = recorta(lo.codigo, 9.2, Math.max(40, ancho - sufijo.length * 9.2));
    const prod = recorta(`${lo.producto} ${lo.formato}`, 7.4, ancho);
    s += `${flecha ? `<g data-lcaja="${L.linea}" role="button" tabindex="0" aria-label="Línea ${L.linea}: ${esc(nomLote)}" style="cursor:pointer"><title>${esc(tit)}</title>` : ''}<rect x="388" y="${y + 4}" width="272" height="58" class="prd-hb"/><g>${av == null ? '' : `<title>${prev > 0 ? `${prev} % en meses anteriores (azul) · ${av - prev} % en este período` : `${av} % del lote`}${av < 100 ? ` · falta ${100 - av} %` : ''}</title>`}${anilloDoble(418, cy + 1, 19, 6, av == null ? null : av / 100, prev / 100, col)}</g><text x="418" y="${cy + 5.5}" text-anchor="middle" font-size="12" font-weight="700" fill="#DCE6E2">${av == null ? '—' : av + '%'}</text>
      <text x="448" y="${cy - 3}" font-family="Consolas,monospace" font-size="16" fill="#DCE6E2">${esc(cod)}${sufijo ? `<tspan class="prd-mas" fill="#86999A">${esc(sufijo)}</tspan>` : ''}</text><text x="448" y="${cy + 16}" font-size="13.5" fill="#9FB3B4">${esc(prod)}</text>`;
    if (flecha) s += `<g data-lflecha="${L.linea}" role="button" tabindex="0" aria-haspopup="true" aria-label="Línea ${L.linea}: abrir lista de lotes" style="cursor:pointer"><title>Lotes de la línea ${L.linea}</title><rect x="632" y="${y + 4}" width="28" height="58" fill="transparent"/><text class="prd-fl" x="646" y="${cy + 7}" text-anchor="middle" font-size="17" fill="#2BE0F0">▾</text></g></g>`;
    s += `<path d="M660 ${cy}H682" stroke="${col}" stroke-width="2" ${anima ? 'class="prd-netl"' : ''}/>`;
    // Barra = 100 % de los m² de la línea en el período; barra continua; una sección por lote (en orden), con una línea tenue entre lotes
    const tm2 = L.m2Total, prim = L.m2?.[0], util = 250;
    const sec = (lm.length ? lm : tm2 ? [{ loteId: lo.loteId, codigo: lo.codigo, producto: lo.producto, formato: lo.formato, m2: L.m2 ?? [], m2Total: tm2 }] : []).filter((l) => (l.m2Total ?? 0) > 0);
    const pcs = enteros100(sec.map((l) => l.m2Total ?? 0)), sumaSec = sec.reduce((a, l) => a + (l.m2Total ?? 0), 0);
    let x = 684;
    sec.forEach((l, k) => {
      const w = Math.max(2, (l.m2Total ?? 0) / sumaSec * util), tenue = L.loteElegidoId != null && L.loteElegidoId !== l.loteId;
      const cal = ['primera', 'segunda', 'rotura'].map((n, q) => (l.m2?.[q] != null ? `${n} ${fx(l.m2[q]! / l.m2Total! * 100, 1)} %` : '')).filter(Boolean).join(' · ');
      s += `<g class="prd-sec" data-sec="${l.loteId}" opacity="${tenue ? .3 : 1}"><title>${esc(`${l.codigo} · ${l.producto} ${l.formato} · ${fx(l.m2Total)} m² · ${pcs[k]} % de la línea${cal ? ` · ${cal}` : ''}`)}</title><rect x="${x.toFixed(1)}" y="${y + 12}" width="${w.toFixed(1)}" height="32" fill="#5FE29A" fill-opacity=".55"/><text x="${(x + w / 2).toFixed(1)}" y="${w >= 30 ? y + 33 : y + 8}" text-anchor="middle" font-size="${w >= 38 ? 13.5 : 12}" font-weight="300" style="letter-spacing:0" class="${w >= 30 ? 'prd-pct' : 'prd-pctf'}">${pcs[k]} %</text></g>`;
      if (k) s += `<path class="prd-div" d="M${x.toFixed(1)} ${y + 12}V${y + 44}"/>`;
      x += w;
    });
    const kSel = L.loteElegidoId == null ? -1 : sec.findIndex((l) => l.loteId === L.loteElegidoId);
    s += `<text x="684" y="${y + 62}" font-size="13" fill="#9FB3B4">${fx(tm2)} m²${kSel >= 0 ? ` · ${pcs[kSel]} % de la línea` : ''} · primera ${tm2 && prim != null ? fx(prim / tm2 * 100, 1) : '—'} %</text>`;
    s += `<path d="M1015 ${y - 2}V${y + 14}" stroke="#FF8A4C" stroke-width="4" ${anima ? 'class="prd-powl"' : ''}/><rect x="950" y="${y + 14}" width="130" height="34" class="prd-hb"/><text x="1015" y="${y + 37}" text-anchor="middle" font-family="Consolas,monospace" font-size="16" fill="#FF8A4C">${L.kwh == null ? '—' : fx(L.kwh) + ' kWh'}</text>`;
    const k = L.kwhPorM2;
    if (k == null) { s += `<text x="1090" y="${cy + 3}" font-family="Consolas,monospace" font-size="22" font-weight="700" fill="#86999A">—</text></g>`; return; }
    const wbar = prom ? Math.min(100, k / (prom * 2) * 100) : 0, c2 = prom != null && k > prom ? '#F6B83C' : '#5FE29A';
    s += `<text x="1090" y="${cy + 3}" font-family="Consolas,monospace" font-size="22" font-weight="700" fill="${c2}">${fx(k, 3)}</text><rect x="1090" y="${cy + 12}" width="100" height="6" fill="#1F3038"/><rect x="1090" y="${cy + 12}" width="${wbar}" height="6" fill="${c2}"/><path d="M${1090 + 50} ${cy + 8}V${cy + 22}" stroke="#DCE6E2"/></g>`;
  });
  s += `<text x="1195" text-anchor="end" y="${6 * RH + 52}" font-size="12" fill="#86999A">raya = promedio planta ${fx(prom, 3)}</text></svg>`;
  return `${F.mesCerrado ? '<div class="prd-mes">Mes cerrado: m² y kWh salen de ProduccionLoteCierre y ResumenMensualLinea.</div>' : ''}<div class="prd-marco" style="padding:8px">${s}</div>`;
}

export function calendarioSvg(R: RespuestaProduccionC3, ahora = Date.now(), lineaSel: number | null = null): string {
  const C = R.calendario, dm = Math.min(31, Math.max(0, C.diasMes || 0)), W = 1500, x0 = 90, dw = (W - x0 - 20) / Math.max(1, dm);
  const hoy = hoyEnMes(C.mes, ahora);
  let s = `<svg class="prd-sheet" viewBox="0 0 ${W} 300" role="img" aria-label="Calendario de líneas">`;
  for (let d = 1; d <= dm; d++) s += `<text x="${x0 + (d - .5) * dw}" y="18" text-anchor="middle" class="prd-lblm" fill="${d === hoy ? '#2BE0F0' : '#86999A'}">${d}</text>`;
  for (let n = 1; n <= 6; n++) {
    const y = 34 + (n - 1) * 42;
    s += `<g data-cal-linea="${n}"${lineaSel != null && lineaSel !== n ? ' opacity=".3"' : ''}>`;
    if (lineaSel === n) s += `<rect class="prd-lsel" x="2" y="${y - 4}" width="${W - 4}" height="36" fill="none" stroke="#2BE0F0" stroke-width="2" rx="3"/>`;
    s += `<text x="10" y="${y + 20}" font-family="Consolas,monospace" font-size="16" font-weight="700" fill="${LCOLV[n]}">L${n}</text>`;
    C.tramos.slice(0, MAX_FILAS).filter((t) => t.linea === n).forEach((t) => {
      const a = diaEnMes(t.desde, C.mes, dm), b = diaEnMes(new Date((Date.parse(t.hasta) || 0) - 1).toISOString(), C.mes, dm);
      if (a == null || b == null || b < a) return;
      const x = x0 + (a - 1) * dw, w = (b - a + 1) * dw - 2, ty = t.estado;
      s += `<rect x="${x}" y="${y}" width="${w}" height="28" fill="${ty === 'ACTIVA' ? 'rgba(95,226,154,.18)' : ty === 'PARO_PROGRAMADO' ? 'url(#hatchA)' : 'url(#hatch)'}" stroke="${ty === 'ACTIVA' ? '#3E8A62' : ty === 'PARO_PROGRAMADO' ? '#F6B83C' : '#3A4A50'}"><title>${esc(t.motivo ?? '')}</title></rect><text x="${x + 6}" y="${y + 18}" font-size="10.5" fill="#DCE6E2">${ty === 'ACTIVA' ? 'ACTIVA' : ty === 'PARO_PROGRAMADO' ? 'PARO PROGRAMADO' : 'APAGADA POR PROGRAMA'}</text>`;
    });
    s += '</g>';
  }
  if (hoy != null) s += `<path d="M${x0 + (hoy - .5) * dw} 26V290" stroke="#2BE0F0" stroke-width="2"/><text x="${x0 + (hoy - .5) * dw + 4}" y="296" class="prd-lblm" fill="#2BE0F0">hoy</text>`;
  return `<div class="prd-marco" style="padding:10px"><span class="prd-mt">Calendario de líneas · ${esc(mesNombre(C.mes))} · sin solapes</span>${s}</svg></div>`;
}

/** Proceso del lote (clic en la fila del Flujo): línea de tiempo de tramos y barras por día de m² y kWh */
export function procesoSvg(D: DetalleLoteC3): string {
  const W = 900, x0 = 50, ancho = W - x0 - 10;
  const tr = D.tramos.slice(0, 50), dias = D.dias.slice(0, 62);
  const ts = [D.lote.inicio, D.lote.fin, ...tr.flatMap((x) => [x.inicio, x.fin])].map((v) => (v ? Date.parse(v) : NaN)).filter((n) => !Number.isNaN(n));
  const t0 = ts.length ? Math.min(...ts) : 0, t1 = ts.length ? Math.max(...ts) : 1, span = Math.max(1, t1 - t0);
  let s = `<svg class="prd-sheet" viewBox="0 0 ${W} 250" role="img" aria-label="Proceso del lote">`;
  s += `<text x="4" y="14" class="prd-lbl">TRAMOS</text>`;
  tr.forEach((x, i) => {
    const a = x.inicio ? Date.parse(x.inicio) : t0, b = x.fin ? Date.parse(x.fin) : t1;
    const xa = x0 + (Math.min(a, b) - t0) / span * ancho, w = Math.max(3, Math.abs(b - a) / span * ancho);
    s += `<rect x="${xa.toFixed(1)}" y="${22 + (i % 2) * 18}" width="${w.toFixed(1)}" height="14" fill="rgba(43,224,240,.22)" stroke="#2BE0F0"><title>Tramo ${esc(x.numero)} · ${esc(x.formato)}${x.fin ? '' : ' · abierto'}</title></rect><text x="${(xa + 4).toFixed(1)}" y="${33 + (i % 2) * 18}" font-size="10" fill="#DCE6E2">${esc(x.numero)} · ${esc(x.formato)}</text>`;
  });
  const n = Math.max(1, dias.length), bw = Math.max(2, Math.min(24, ancho / n - 3));
  const mm = Math.max(1, ...dias.map((d) => d.m2 ?? 0)), mk = Math.max(1, ...dias.map((d) => d.kwh ?? 0));
  s += `<text x="4" y="78" class="prd-lbl">M² POR DÍA</text><text x="4" y="168" class="prd-lbl">KWH POR DÍA</text>`;
  dias.forEach((d, i) => {
    const x = x0 + i * (ancho / n), hm = (d.m2 ?? 0) / mm * 60, hk = (d.kwh ?? 0) / mk * 60;
    s += `<rect x="${x.toFixed(1)}" y="${150 - hm}" width="${bw}" height="${Math.max(0, hm)}" fill="#5FE29A" opacity=".7"><title>${esc(d.dia)} · ${d.m2 == null ? '—' : fx(d.m2)} m²</title></rect>`;
    s += `<rect x="${x.toFixed(1)}" y="${240 - hk}" width="${bw}" height="${Math.max(0, hk)}" fill="#FF8A4C" opacity=".8"><title>${esc(d.dia)} · ${d.kwh == null ? '—' : fx(d.kwh)} kWh</title></rect>`;
    if (n <= 31 || i % 5 === 0) s += `<text x="${(x + bw / 2).toFixed(1)}" y="${i % 2 ? 248 : 248}" text-anchor="middle" class="prd-lblm">${esc(String(d.dia).slice(-2))}</text>`;
  });
  return s + '</svg>';
}
