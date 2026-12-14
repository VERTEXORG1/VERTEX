/*
 * Reproducción fiel de la pestaña «07 · RED Y NODOS» del boceto C3 (boceto_C3_aprobado.html, líneas 1996–2054):
 * receptorPlano, vistaRed y paquete. Mismas cadenas HTML/SVG; solo cambian los datos (contrato src/contracts/red.ts).
 * Lo que falta es «—». Omitido: los dBm inventados de los CEROS del receptor (el contrato no trae lecturas de balizas por CERO)
 * y las clases de interrupción distintas de las tres del boceto. Todo bucle de dibujo tiene tope (datosRed.ts).
 */
import type { Interrupcion, NodoRed, RespuestaRedC3 } from '../../../contracts/red';
import { RSSI_DEBIL, RSSI_META } from '../../../contracts/red';
import { LCOLV, MAX_INTERRUP, MAX_RECEPTORES, lineasPorAp, nodosDeLinea, ordenRssi } from './datosRed';

const esc = (s: unknown): string => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c] as string);
const fx = (n: number | null | undefined, d = 0): string => (n == null || Number.isNaN(Number(n)) ? '—' : Number(n).toLocaleString('es-CO', { minimumFractionDigits: d, maximumFractionDigits: d }));
const dbm = (n: number | null | undefined): string => (n == null ? '—' : `${fx(n)} dBm`);

export interface EstadoRed {
  /** Selección global */
  linea: number | null;
  /** Caja donde está el CERO elegido (de /api/periodo/momento); null si no hay CERO o no se sabe */
  cajaCero: string | null;
  /** Nodo resaltado por clic (S.redSel del boceto): nodoNum */
  sel: number | null;
  cargando?: boolean;
}

/** Paquete animado sobre un camino (boceto, línea 979) */
export function paquete(path: string, dur: number, beg: number, color = '#A98BFF', r = 3.5): string {
  return `<circle r="${r}" fill="${color}" opacity="0"><animateMotion dur="${dur}s" begin="${beg}s" repeatCount="indefinite" path="${path}"/><animate attributeName="opacity" dur="${dur}s" begin="${beg}s" repeatCount="indefinite" values="0;1;1;0" keyTimes="0;.08;.9;1"/></circle>`;
}

export interface CajaRed { t: string; b: string; i: string; color?: string }
/** Las 5 cajas de la franja (boceto, vistaRed): Nodos · Con señal · Señal débil · Ventanas hoy · Meta de señal; lo que falta, «—» */
export function cajasRed(R: RespuestaRedC3): CajaRed[] {
  const r = R.resumen;
  const conSenal = r.conSenal != null && r.debiles != null ? r.conSenal - r.debiles : null;
  return [
    { t: 'Nodos', b: fx(r.nodos), i: '' },
    { t: 'Con señal', b: fx(conSenal), i: '', color: 'var(--ok)' },
    { t: 'Señal débil (< −75 dBm)', b: fx(r.debiles), i: '', color: 'var(--warn)' },
    { t: 'Ventanas recibidas hoy', b: r.ventanasHoyPct == null ? '—' : `${fx(r.ventanasHoyPct, 1)} %`, i: '' },
    { t: 'Meta de señal', b: String(RSSI_META).replace('-', '−'), i: 'dBm' },
  ];
}

export function crearRed(R: RespuestaRedC3, E: EstadoRed) {
  const colorNodo = (k: NodoRed): string => (k.estado === 'sin' ? '#FF5468' : k.estado === 'debil' ? '#F6B83C' : '#5FE29A');

  /** Receptor de banco y baliza fija: ubica por baliza los CEROS del banco (sin CEROS inventados) */
  function receptorPlano(): string {
    const W = 1500;
    const rs = R.receptores.slice(0, MAX_RECEPTORES);
    const ap = R.aps[0]?.nombre ?? null;
    const cabeza = `<div class="plt"><span>Receptor de banco · escucha balizas BLE y las compara con la baliza fija</span><span>Nodos.tipo = RECEPTOR_BANCO · Nodos.lugar_id · Balizas.es_referencia</span></div>`;
    if (!rs.length) {
      return `<section class="plano" data-pend="sin receptores de banco en la base"><div class="plt"><span>Receptor de banco · escucha balizas BLE y las compara con la baliza fija</span><span>Nodos.tipo = RECEPTOR_BANCO · Nodos.lugar_id · Balizas.es_referencia</span></div><svg class="sheet" viewBox="0 0 ${W} 150" role="img" aria-label="Receptor de banco"><rect x="20" y="20" width="${W - 360}" height="110" class="zona"/><text x="32" y="40" class="lbl">BANCO · MANTENIMIENTO</text><text x="${(W - 360) / 2 + 20}" y="82" text-anchor="middle" class="lblm">Sin receptores de banco en la base</text></svg></section>`;
    }
    let svgs = '';
    rs.forEach((r) => {
      svgs += `<svg class="sheet" viewBox="0 0 ${W} 150" role="img" aria-label="Receptor de banco"><rect x="20" y="20" width="${W - 360}" height="110" class="zona"/><text x="32" y="40" class="lbl">${esc(r.lugar ?? '—')} · MANTENIMIENTO</text>`;
      svgs += `<g><rect x="60" y="62" width="130" height="40" class="hb" style="stroke:#2BE0F0"/><text x="125" y="80" text-anchor="middle" font-size="11.5" fill="#DCE6E2">Baliza fija</text><text x="125" y="95" text-anchor="middle" class="lblm">referencia ${esc(r.balizaReferencia ?? '—')}</text></g>`;
      svgs += `<rect x="${W - 320}" y="55" width="150" height="54" class="hb" style="stroke:#A98BFF"/><text x="${W - 245}" y="77" text-anchor="middle" font-size="11.5" fill="#A98BFF">${esc(r.nodo)}</text><text x="${W - 245}" y="94" text-anchor="middle" class="lblm">RECEPTOR_BANCO</text><path d="M${W - 170} 82H${W - 60}" class="netl"/><rect x="${W - 60}" y="62" width="50" height="40" class="hb"/><text x="${W - 35}" y="86" text-anchor="middle" class="lblm">${esc(ap ?? '—')}</text></svg>`;
    });
    return `<section class="plano" data-pend="falta la prueba de alcance baliza↔banco 8–10 m; el receptor no lee inversores">${cabeza}${svgs}</section>`;
  }

  function topologia(): string {
    const grupos = lineasPorAp(R);
    const n = grupos.length;
    // Geometría del boceto: 2 AP en x = 380 y 1120; con otro número se reparten parejo
    const xs = n === 2 ? [380, 1120] : grupos.map((_, i) => Math.round((1500 * (2 * i + 1)) / (2 * n)));
    const srv = [750, 40];
    let W = 1500, H = 520;
    // Ancho/alto ampliados si caben más nodos o líneas que en el boceto (misma geometría, más lienzo)
    grupos.forEach((g, i) => {
      const mx = Math.max(0, ...g.lineas.map((l) => nodosDeLinea(R, l).length));
      W = Math.max(W, xs[i] - 300 + Math.max(0, mx - 1) * 104 + 70);
      H = Math.max(H, 240 + g.lineas.length * 92 + 20);
    });
    let s = `<svg class="sheet" viewBox="0 0 ${W} ${H}" role="img" aria-label="Topología de la red">`;
    s += `<rect x="${srv[0] - 90}" y="${srv[1] - 24}" width="180" height="48" class="hb"/><text x="${srv[0]}" y="${srv[1] - 2}" text-anchor="middle" font-size="12.5" fill="#DCE6E2">Servidor VERTEX</text><text x="${srv[0]}" y="${srv[1] + 14}" text-anchor="middle" class="lblm">recibe ventanas de 5 min</text>`;
    if (!n) s += `<text x="${srv[0]}" y="${srv[1] + 70}" text-anchor="middle" class="lblm">Sin puntos de acceso en la base</text>`;
    let beg = 0;
    grupos.forEach(({ ap, lineas }, gi) => {
      const ax = xs[gi], ay = 140;
      const an = `${ap.nombre}${ap.lado ? ' · ' + ap.lado : ''}`;
      const pa = `M${ax} ${ay - 20}C${ax} 80 ${srv[0]} 110 ${srv[0]} ${srv[1] + 24}`;
      s += `<path d="${pa}" class="netl"/>` + paquete(pa, 2.2, beg) + paquete(pa, 2.2, beg + 1.1);
      const aw = Math.max(180, Math.ceil(an.length * 7.4) + 24);
      s += `<g><title>${esc(an)}</title><rect x="${ax - aw / 2}" y="${ay - 20}" width="${aw}" height="40" class="hb"/><text x="${ax}" y="${ay + 5}" text-anchor="middle" font-size="12" fill="#A98BFF">${esc(an)}</text></g>`;
      lineas.forEach((ln, li) => {
        const y = 240 + li * 92;
        const op = E.linea != null && E.linea !== ln ? '0.3' : '1';
        s += `<g data-linea-red="${ln}" opacity="${op}"><text x="${ax - 350}" y="${y + 5}" font-family="Consolas,monospace" font-weight="700" font-size="15" fill="${LCOLV[ln] ?? '#5B6B70'}">L${ln}</text>`;
        nodosDeLinea(R, ln).forEach((k, j) => {
          const nx = ax - 300 + j * 104, ny = y, sin = k.estado === 'sin';
          const foco = E.sel === k.nodoNum || (E.cajaCero != null && k.caja === E.cajaCero);
          const col = colorNodo(k);
          const pth = `M${nx} ${ny - 14}L${ax} ${ay + 20}`;
          s += `<path d="${pth}" stroke="${sin ? '#4A2028' : '#2A2F4A'}" stroke-width="1.2" ${sin ? 'stroke-dasharray="3 5"' : ''}/>`;
          if (!sin) s += paquete(pth, 3 + (j % 3) * 0.4, (beg += 0.37) % 5, '#A98BFF', 2.6);
          if (foco) s += `<rect x="${nx - 45}" y="${ny - 19}" width="90" height="40" rx="4" fill="rgba(43,224,240,.08)" stroke="#2BE0F0" stroke-width="2.5" style="filter:drop-shadow(0 0 4px #2BE0F0)" data-foco="${k.nodoNum}"/>`;
          s += `<g class="tm" data-red="${k.nodoNum}" role="button" tabindex="0" aria-label="${esc(k.nombre)}"><rect x="${nx - 40}" y="${ny - 14}" width="80" height="30" rx="2" fill="#0F1C22" stroke="${col}" stroke-width="1.4" ${sin ? 'class="blink"' : ''}/>
          <text x="${nx}" y="${ny + 1}" text-anchor="middle" font-family="Consolas,monospace" font-size="10.5" fill="#DCE6E2">${esc(k.nombre)}</text><text x="${nx}" y="${ny + 12}" text-anchor="middle" class="lblm" fill="${col}">${sin ? 'sin señal' : dbm(k.rssiAhora)}</text></g>`;
          if (sin) {
            const w = k.cola == null ? 0 : Math.max(0, Math.min(80, (k.cola / 864) * 80 * 6));
            s += `<rect x="${nx - 40}" y="${ny + 20}" width="80" height="6" fill="#1F3038"/><rect x="${nx - 40}" y="${ny + 20}" width="${w}" height="6" fill="#F6B83C"/><text x="${nx}" y="${ny + 38}" text-anchor="middle" class="lblm" fill="#F6B83C">${fx(k.cola)} en memoria</text>`;
          }
        });
        s += '</g>';
      });
    });
    return s + '</svg>';
  }

  function interrupciones(): string {
    const W2 = 1500, x0 = 140, dd = (W2 - x0 - 20) / 7;
    const rows = R.interrupciones.slice(0, MAX_INTERRUP);
    const dias = R.dias7.slice(0, 7);
    const ini0 = dias.length ? Date.parse(`${dias[0]}T05:00:00Z`) : NaN;
    let t = `<svg class="sheet" viewBox="0 0 ${W2} 140" role="img" aria-label="Interrupciones de 7 días">`;
    // Eje de 7 días y las 3 filas siempre; sin eventos solo faltan los rectángulos
    for (let i = 0; i < 7; i++) {
      const d = dias[i];
      t += `${d ? `<text x="${x0 + i * dd + 4}" y="14" class="lblm">${esc(d.slice(8, 10))}/${esc(d.slice(5, 7))}</text>` : ''}<path d="M${x0 + i * dd} 20V130" stroke="#1F3038"/>`;
    }
    // v2: 6 clases de EventosRed agrupadas en las 3 filas del boceto
    const clases: [string, string, string[]][] = [['ENERGÍA (PLANTA / CAJA)', '#FF8A4C', ['ENERGIA_PLANTA', 'ENERGIA_CAJA']], ['RED (TOTAL / LOCAL)', '#A98BFF', ['RED_TOTAL', 'RED_LOCAL']], ['NODO (FALLA / SIN DATOS)', '#F6B83C', ['FALLA_NODO', 'SIN_DATOS']]];
    clases.forEach(([nom, c, claves], i) => {
      const y = 34 + i * 34;
      t += `<text x="8" y="${y + 12}" class="lbl">${nom}</text>`;
      rows.filter((r: Interrupcion) => claves.includes(r.clase)).forEach((r) => {
        const a = (Date.parse(r.inicio) - ini0) / 86400000;
        if (Number.isNaN(a)) return;
        const w = (r.duracionMin ?? 0) / 1440;
        const ac = Math.max(0, Math.min(7, a));
        t += `<rect x="${(x0 + ac * dd).toFixed(1)}" y="${y}" width="${Math.max(4, w * dd).toFixed(1)}" height="16" fill="${c}"><title>${esc(r.inicio)} · ${r.duracionMin == null ? '—' : fx(r.duracionMin) + ' min'}${r.linea != null ? ' · L' + r.linea : ''}${r.cajasAfectadas != null ? ' · ' + r.cajasAfectadas + ' cajas' : ''} · ${esc(r.clase)}</title></rect>`;
      });
    });
    t += '</svg>';
    return rows.length ? t : `${t}<p class="nota" style="padding:0 12px 8px">Sin interrupciones registradas en los últimos 7 días</p>`;
  }

  function tabla(): string {
    const apDe = (k: NodoRed): string => k.ap ?? '—';
    const filas = ordenRssi(R.nodos).map((k) => {
      const mal = k.rssiProm != null && k.rssiProm < RSSI_DEBIL;
      const ahora = k.estado === 'sin' ? 'sin señal' : dbm(k.rssiAhora);
      const cAhora = k.estado === 'sin' ? 'var(--err)' : k.rssiAhora != null && k.rssiAhora < RSSI_DEBIL ? 'var(--warn)' : 'inherit';
      return `<tr class="ck${E.sel === k.nodoNum ? ' sel' : ''}" data-red="${k.nodoNum}"><td>${esc(k.nombre)}</td><td>${k.linea == null ? '—' : 'L' + k.linea} · ${esc(apDe(k))}</td><td class="r" style="color:${cAhora}">${ahora}</td><td class="r">${dbm(k.rssiProm)}</td><td class="r">${dbm(k.rssiMin)}</td><td class="r">${fx(k.ventanasBajo)}</td><td class="f" style="color:${mal ? 'var(--warn)' : 'var(--mute)'}">${k.rssiProm == null ? '—' : mal ? 'Repotenciar: repetidor o mover el AP' : 'ok'}</td></tr>`;
    });
    return `<table class="tabla"><thead><tr><th>Nodo</th><th>Línea · AP</th><th class="r">RSSI ahora</th><th class="r">RSSI promedio (mes)</th><th class="r">RSSI mínimo</th><th class="r">Ventanas &lt; −75 dBm</th><th>Sugerencia</th></tr></thead><tbody>${filas.join('')}</tbody></table>`;
  }

  function vista(): string {
    const selN = E.sel != null ? R.nodos.find((k) => k.nodoNum === E.sel)?.nombre : null;
    const carga = E.cargando ? '<p class="nota">Cargando…</p>' : '';
    return `${carga}<div class="marco" style="padding:10px;margin-top:16px"><span class="mt">Topología · nodo → punto de acceso → servidor${selN ? ' · resaltado: ' + esc(selN) : ''}</span>${topologia()}</div>${receptorPlano()}
    <div class="sec">Interrupciones · últimos 7 días (energía separada de red)</div><div class="marco" style="padding:8px">${interrupciones()}</div>
    <div class="sec">RSSI por nodo · tabla para medir dónde repotenciar (ResumenMensualNodo.rssi_prom · rssi_min · ventanas &lt; −75 dBm)</div>
    <div class="lista" style="padding:4px 8px;max-height:340px;overflow:auto">${tabla()}</div>`;
  }

  return { vista };
}
