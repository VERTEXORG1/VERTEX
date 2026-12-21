/*
 * Reproducción fiel de la pestaña «04 · MANTENIMIENTO» del boceto C3 (boceto_C3_trabajo.html, líneas 1617–1709):
 * colCiclo, colSap, vistaMant, mantKpi, ordenesMant y repuestosMant. Devuelven las mismas cadenas HTML/SVG del boceto.
 * Solo cambian los datos: salen del contrato (src/contracts/mantenimiento.ts); lo que falta es «—».
 * Todo bucle de dibujo tiene tope (grupos fijos, MAX_POR_GRUPO, 60 marcas del reloj).
 */
import type { CicloCero, KpiFila, OrdenMant, RespuestaKpi, RespuestaMantenimiento, RespuestaTendencia } from '../../../contracts/mantenimiento';
import { conM, marcaM } from '../motores';
import { formatearDiaMes, formatearFecha, formatearFechaHora } from '../../../shared/hora/horaColombia';
import { COLOR_GRUPO, GRUPOS, MAX_POR_GRUPO, MESES, claveMes, fechaOrden, filasPorCero, frac } from './datosMant';
import type { MetricaTend, ModoFia } from './datosMant';

const TIPOS: Record<string, string> = { PREVENTIVO: 'Preventivo', CORRECTIVO: 'Correctivo', INSPECCION: 'Inspección' };

export const SUBS_MANT: [string, string][] = [['ciclo', 'SAP vs VERTEX'], ['ordenes', 'Órdenes'], ['rep', 'Repuestos']];

const esc = (s: unknown): string => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c] as string);
const fx = (n: number | null | undefined, d = 0): string => (n == null || Number.isNaN(Number(n)) ? '—' : Number(n).toLocaleString('es-CO', { minimumFractionDigits: d, maximumFractionDigits: d }));
const pad = (n: number): string => String(n).padStart(3, '0');
const fh = (h: number | null): string => (h == null ? '—' : `${fx(h)} h`);

export const colCiclo = (f: number | null): string => (f != null && f >= 1 ? '#FF5468' : '#5FE29A');
export const colSap = (f: number | null): string => (f != null && f >= 1 ? '#FF5468' : '#F6B83C');

export function anillo(cx: number, cy: number, r: number, w: number, frac0: number | null, color: string, fondo = '#1F3038'): string {
  const C = 2 * Math.PI * r, f = Math.max(0, Math.min(1, frac0 ?? 0));
  return `<circle cx="${cx}" cy="${cy}" r="${r}" fill="none" stroke="${fondo}" stroke-width="${w}"/>` +
    `<circle class="sweep" cx="${cx}" cy="${cy}" r="${r}" fill="none" stroke="${color}" stroke-width="${w}" stroke-dasharray="${(C * f).toFixed(1)} ${C.toFixed(1)}" transform="rotate(-90 ${cx} ${cy})"/>`;
}

export interface EstadoMant {
  sub: string;
  /** CERO elegido (ya resuelto) */
  sel: string | null;
  /** Índice 0–5 del botón de mes (Jul…Dic) */
  kmes: number;
  /** Índice del mes del corte (para decir «en curso»), o -1 */
  mesCorte: number;
  /** Año de la planta (Jul…Dic) */
  anio: number;
  kpi: RespuestaKpi | 'cargando' | 'error' | null;
  tend: RespuestaTendencia | 'cargando' | 'error' | null;
  modo: ModoFia;
  /** Índices (0–5) de los meses que toca el rango de la pestaña: son los botones de Mes */
  mesesRango: number[];
  tmet: MetricaTend;
  /** El usuario puede cargar el archivo de esta subpestaña: se deja el hueco de la consola encima de la lista */
  conConsola?: boolean;
  cargando?: boolean;
}

export function crearMant(R: RespuestaMantenimiento, E: EstadoMant) {
  const porCero = new Map<string, CicloCero>();
  R.ceros.forEach((c) => porCero.set(c.cero, c));
  const c = E.sel ? porCero.get(E.sel) ?? null : null;
  /** Horas de calendario SAP al corte: las exactas del contrato o, si no vienen, días del ciclo × 24 */
  const hCal = (k: CicloCero): number | null => {
    const h = (k as CicloCero & { horasCalendario?: number | null }).horasCalendario;
    return h ?? (k.diasCiclo == null ? null : k.diasCiclo * 24);
  };
  const fCal = (k: CicloCero): number | null => { const h = hCal(k); return h == null || !k.cadaDias ? null : h / (k.cadaDias * 24); };
  const alCorte = (() => { const s = formatearFechaHora(R.corte); return s === '—' ? '' : ` · ${s.slice(0, 5)} ${s.slice(11)}`; })();

  const grupos = GRUPOS.map((g) => [g, R.ceros.filter((x) => x.grupo === g).slice(0, MAX_POR_GRUPO), COLOR_GRUPO[g]] as const);
  const dibujados = grupos.reduce((a, g) => a + g[1].length, 0);
  const sinDibujar = R.ceros.length - dibujados;

  /** Número de 3 cifras del CERO («CERO-010» → «010»); sin dígitos en el código, el equipoNum */
  const numCero = (x: CicloCero): string => { const d = /(\d+)\D*$/.exec(x.cero); return d ? d[1].slice(-3).padStart(3, '0') : pad(x.equipoNum); };

  const MAPA_ANCHO = 66 + 7 * 57 + 27 + 10; // ancho del mapa: fija la columna izquierda
  function mapa(): string {
    // Una fila por grupo con su rótulo a la izquierda; 8 CEROS por renglón y los que sobren siguen debajo bajo el mismo rótulo
    const POR_FILA = 8;
    const renglones = grupos.map(([, cs]) => Math.max(1, Math.ceil(cs.length / POR_FILA)));
    const total = renglones.reduce((a, n) => a + n, 0);
    const ancho = MAPA_ANCHO;
    let m = `<svg class="sheet" style="width:${ancho}px;max-width:none" viewBox="0 0 ${ancho} ${total * 50 + 10}" role="img" aria-label="Mapa de desgaste">`;
    let fila = 0;
    grupos.forEach(([n, cs, col], gi) => {
      m += `<text x="4" y="${30 + fila * 50 + 5}" font-family="Consolas,monospace" font-weight="700" font-size="13" fill="${col}">${n}</text>`;
      cs.forEach((x, j) => {
        const y = 30 + (fila + Math.floor(j / POR_FILA)) * 50;
        const cx = 66 + (j % POR_FILA) * 57, fd = fCal(x), fhh = frac(x.horasCiclo, x.cadaHoras), sel = x.cero === E.sel;
        // Pendientes: titila en rojo suave; el CERO elegido lleva su aro cian y no titila
        const pend = !sel && (x.pendientes ?? 0) > 0 ? `<circle class="vxm-pend" cx="${cx}" cy="${y}" r="25" fill="rgba(255,84,104,.22)" stroke="#FF5468" stroke-width="1.5"/>` : '';
        m += `<g class="tm" data-mant="${esc(x.cero)}"><circle cx="${cx}" cy="${y}" r="27" fill="#000" fill-opacity="0"/>${pend}<g class="tmv">${anillo(cx, y, 18, 4, fd, colSap(fd))}${anillo(cx, y, 12, 3, fhh, colCiclo(fhh))}<text x="${cx}" y="${y + 3.5}" text-anchor="middle" font-family="Consolas,monospace" font-size="9" fill="${sel ? '#2BE0F0' : '#DCE6E2'}">${numCero(x)}</text>${marcaM(x.cero) ? `<text x="${cx}" y="${y + 28}" text-anchor="middle" font-family="Consolas,monospace" font-size="8" font-weight="700" fill="#2BE0F0">${marcaM(x.cero)}</text>` : ''}${sel ? `<circle cx="${cx}" cy="${y}" r="24" fill="none" stroke="#2BE0F0" stroke-width="1.5"/>` : ''}</g><title>${esc(x.cero)}${conM(x.cero)} · SAP ${fx(hCal(x))} de ${x.cadaDias == null ? '—' : fx(x.cadaDias * 24)} h calendario · VERTEX ${fh(x.horasCiclo)} de ${fh(x.cadaHoras)} reales${(x.pendientes ?? 0) > 0 ? ` · ${x.pendientes} pendientes` : ''}</title></g>`;
      });
      fila += renglones[gi];
    });
    return m + '</svg>';
  }

  function reloj(k: CicloCero): string {
    const fH = frac(k.horasCiclo, k.cadaHoras), fD = fCal(k);
    let r = `<svg class="sheet reloj" viewBox="12 12 296 296" role="img" aria-label="Ciclo de ${esc(k.cero)}">`;
    r += anillo(160, 160, 128, 18, fD, colSap(fD)) + anillo(160, 160, 100, 12, fH, colCiclo(fH));
    for (let i = 0; i < 60; i++) {
      const a = i / 60 * Math.PI * 2 - Math.PI / 2, r1 = i % 5 ? 141 : 146;
      r += `<path d="M${(160 + 138 * Math.cos(a)).toFixed(1)} ${(160 + 138 * Math.sin(a)).toFixed(1)}L${(160 + r1 * Math.cos(a)).toFixed(1)} ${(160 + r1 * Math.sin(a)).toFixed(1)}" stroke="#35505A"/>`;
    }
    if (fD != null) {
      // Marca corta solo sobre el aro exterior (radio 119–137), sin tocar el texto del centro
      const an = Math.min(1, fD) * Math.PI * 2 - Math.PI / 2;
      r += `<path d="M${(160 + 119 * Math.cos(an)).toFixed(1)} ${(160 + 119 * Math.sin(an)).toFixed(1)}L${(160 + 137 * Math.cos(an)).toFixed(1)} ${(160 + 137 * Math.sin(an)).toFixed(1)}" stroke="#DCE6E2" stroke-width="3"/>`;
    }
    r += `<text x="160" y="142" text-anchor="middle" font-family="Consolas,monospace" font-size="34" font-weight="700" fill="#F6B83C">${hCal(k) == null ? '—' : fx(hCal(k)) + ' h'}</text><text x="160" y="160" text-anchor="middle" class="lbl">DE ${k.cadaDias == null ? '—' : fx(k.cadaDias * 24) + ' h'} · CALENDARIO SAP</text>
    <text x="160" y="190" text-anchor="middle" font-family="Consolas,monospace" font-size="17" fill="${colCiclo(fH)}">${k.horasCiclo == null ? '—' : fx(k.horasCiclo)} / ${k.cadaHoras == null ? '—' : fx(k.cadaHoras)} h</text><text x="160" y="206" text-anchor="middle" class="lbl">HORAS REALES DE MARCHA</text>
    <g class="ver" data-eq="${esc(k.cero)}" tabindex="0" role="link" aria-label="Ver equipo ${esc(k.cero)}"><rect x="110" y="214" width="100" height="22" fill="transparent"/><text x="160" y="229" text-anchor="middle" font-size="11" style="fill:var(--dat)">Ver equipo →</text></g>`;
    r += `</svg>`;
    // Leyenda en una fila, centrada sobre los tres cuadros: amarillo SAP, verde VERTEX y rojo cumplido
    r += `<div class="leyR"><span><i style="background:#F6B83C"></i>Horas calendario SAP</span><span><i style="background:#5FE29A"></i>Horas reales VERTEX</span><span><i style="background:#FF5468"></i>Tiempo cumplido SAP</span></div>`;
    return r;
  }

  /** Tres datos bajo la dona: SAP, horas y ritmo; y los días sin medir si los hay */
  function tresDatos(k: CicloCero): string {
    const f = (v: string | null) => (v ? formatearFecha(v) : '—');
    const sin = k.diasSinMedir > 0
      ? `<p class="nota" title="Última orden ${esc(k.sapInicio ? formatearDiaMes(k.sapInicio) : '—')}, primera medición ${esc(k.vertexInicio ? formatearDiaMes(k.vertexInicio) : '—')}">${fx(k.diasSinMedir)} ${k.diasSinMedir === 1 ? 'día sin medir' : 'días sin medir'}</p>`
      : '';
    return `<div class="tres"><div class="t sap"><small>SAP lo pide</small><b>${esc(f(k.fechaSap))}</b></div><div class="t hor"><small>Por horas</small><b>${esc(f(k.fechaHoras))}</b></div><div class="t rit"><small>Ritmo, h/día</small><b>${fx(k.ritmoHorasDia, 1)}</b></div></div>${sin}`;
  }

  function tendencia(): string {
    const T = E.tend;
    const d = T && T !== 'cargando' && T !== 'error' ? T : null;
    const boton = ([k, n]: [MetricaTend, string]) => `<button class="btn ${E.tmet === k ? 'pri' : ''}" data-tmet="${k}" style="padding:4px 9px;font-size:11px">${n}</button>`;
    const ctl = `<div class="row" style="margin:3px 0 2px">${([['mtbf', 'MTBF'], ['mttr', 'MTTR'], ['preventivoATiempo', 'A tiempo']] as [MetricaTend, string][]).map(boton).join('')}</div>`;
    if (!d) return `${ctl}<p class="nota">${T === 'cargando' ? 'Cargando…' : T === 'error' ? 'No se pudo consultar la tendencia' : '—'}</p>`;
    const pct = E.tmet === 'preventivoATiempo';
    const vals = MESES.map((_, i) => d.meses.find((m) => m.mes === claveMes(i, E.anio))?.[E.tmet] ?? null);
    // Escala "bonita": paso 1, 2 o 5 × 10^k con a lo sumo 4 tramos; porcentaje fijo 0–100
    const mx = Math.max(1, ...vals.map((v) => v ?? 0));
    let paso = 25;
    if (!pct) {
      const p10 = Math.pow(10, Math.floor(Math.log10(mx / 4)));
      paso = [1, 2, 5, 10].map((m) => m * p10).find((p) => mx / p <= 4) ?? 10 * p10;
    }
    const tope = pct ? 100 : Math.ceil(mx / paso) * paso;
    const W = 470, H = 117, x0 = 44, x1 = 462, yTop = 18, base = 98;
    const slot = (x1 - x0) / MESES.length;
    const yDe = (v: number) => base - Math.max(0, Math.min(1, v / tope)) * (base - yTop);
    let s = `<svg class="tend" viewBox="0 0 ${W} ${H}" preserveAspectRatio="xMidYMax meet" role="img" aria-label="Tendencia por mes">`;
    for (let t = 0; t <= tope + 1e-9; t += paso) {
      const y = yDe(t);
      s += `<line x1="${x0}" y1="${y.toFixed(1)}" x2="${x1}" y2="${y.toFixed(1)}" style="stroke:var(--ln2);opacity:${t === 0 ? 1 : 0.45}"/><text x="${x0 - 6}" y="${(y + 4).toFixed(1)}" text-anchor="end" font-size="11" font-family="Consolas,monospace" style="fill:var(--mute)">${fx(t, paso < 1 ? 1 : 0)}</text>`;
    }
    s += `<line x1="${x0}" y1="${yTop - 6}" x2="${x0}" y2="${base}" style="stroke:var(--ln2)"/><text x="4" y="10" font-size="11" style="fill:var(--mute)">${pct ? '%' : 'h'}</text>`;
    vals.forEach((v, i) => {
      const cx = x0 + slot * i + slot / 2, on = i === E.kmes;
      if (v != null) {
        const y = yDe(v);
        s += `<rect x="${cx - 18}" y="${y.toFixed(1)}" width="36" height="${(base - y).toFixed(1)}" rx="2" style="fill:${on ? 'var(--dat)' : 'var(--mute)'};opacity:${on ? 1 : 0.55}"><title>${MESES[i]}: ${pct ? fx(v) + ' %' : fx(v, 1) + ' h'}</title></rect><text x="${cx}" y="${(y - 5).toFixed(1)}" text-anchor="middle" font-size="11" font-family="Consolas,monospace"${on ? ' font-weight="700"' : ''} style="fill:${on ? 'var(--ink)' : 'var(--mute)'}">${pct ? fx(v) + '%' : fx(v, 1)}</text>`;
      }
      s += `<text x="${cx}" y="${base + 16}" text-anchor="middle" font-size="11" style="fill:${on ? 'var(--dat)' : 'var(--mute)'}"${on ? ' font-weight="700"' : ''}>${MESES[i]}</text>`;
    });
    return `${ctl}${s}</svg>`;
  }

  function mantKpi(): string {
    const k = E.kpi;
    const datos = k && k !== 'cargando' && k !== 'error' ? k : null;
    const enCiclo = E.modo === 'ciclo';
    const per = E.modo === 'mes' ? 'en el mes' : 'en el ciclo';
    const nota = k === 'cargando' ? 'Cargando…' : k === 'error' ? 'No se pudo consultar la fiabilidad' : enCiclo ? (c ? 'Sin mediciones del CERO' : 'Elige un CERO en el mapa para ver su ciclo') : '—';
    const fm = (v: number | null) => (v == null ? '—' : fx(v, 1));
    const colCump = (v: number | null) => (v == null ? '' : `color:${v < 80 ? 'var(--warn)' : 'var(--ok)'}`);
    // Ciclo: las tarjetas son del CERO elegido (su fila); Mes, de la planta
    const tot = (enCiclo ? datos?.porCero.find((x) => x.etiqueta === E.sel) : datos?.planta) ?? null;
    const fraseMtbf = enCiclo && tot ? `${fx(tot.horasMarcha)} h de marcha, ${fx(tot.fallas)} ${tot.fallas === 1 ? 'falla' : 'fallas'}` : 'Horas de marcha entre una falla y la siguiente';
    const tarjeta = (t: string, v: number | null | undefined, val: string, vacio: string, frase: string, st = '') =>
      `<div class="k"><small>${t}</small>${tot && v != null ? `<b style="${st}">${val}</b>` : `<b class="nd">${tot ? vacio : nota}</b>`}<p>${frase}</p></div>`;
    const cards = `<div class="kpiM">${tarjeta('MTBF', tot?.mtbf, `${fm(tot?.mtbf ?? null)} h`, `Sin fallas ${per}`, fraseMtbf)}${tarjeta('MTTR', tot?.mttr, `${fm(tot?.mttr ?? null)} h`, `Sin reparaciones ${per}`, 'Horas desde que sale de la línea hasta que queda listo')}${tarjeta('Preventivo a tiempo', tot?.preventivoATiempo, `${fx(tot?.preventivoATiempo ?? null)} %`, `Sin preventivos ${per}`, 'Preventivos hechos dentro de su fecha', colCump(tot?.preventivoATiempo ?? null))}</div>`;
    const fila = (lab: string, x: KpiFila, sel = false) => `<tr><td class="f" title="${esc(lab)}"${sel ? ' style="color:var(--dat)"' : ''}>${esc(lab.replace(/^CERO-\d+/, (m) => m + conM(m)))}</td><td class="r">${fx(x.horasMarcha)}</td><td class="r">${fx(x.fallas)}</td><td class="r">${fm(x.mtbf)}</td><td class="r">${fm(x.mttr)}</td><td class="r" style="${colCump(x.preventivoATiempo)}">${x.preventivoATiempo == null ? '—' : fx(x.preventivoATiempo) + '%'}</td></tr>`;
    const tabla = (tit: string, filas: string) => `<div class="lista" style="padding:4px 8px"><table class="tabla fijo"><colgroup><col style="width:32%"><col><col><col><col><col></colgroup><thead><tr><th>${tit}</th><th class="r" title="Horas de marcha">Marcha h</th><th class="r">Fallas</th><th class="r">MTBF</th><th class="r">MTTR</th><th class="r" title="Preventivos a tiempo">A tiempo</th></tr></thead><tbody>${filas}</tbody></table></div>`;
    const vacia = `<tr><td colspan="6">${esc(nota)}</td></tr>`;
    const lin = datos?.porLinea.length ? datos.porLinea.map((x) => fila(x.etiqueta, x)).join('') : vacia;
    let cer = vacia;
    if (datos) {
      const { elegido, peores } = filasPorCero(datos, E.sel);
      cer = (elegido ? fila(elegido.etiqueta, elegido, true) : '') + peores.map((x) => fila(x.etiqueta, x)).join('') || vacia;
    }
    const modos: [ModoFia, string][] = [['mes', 'Mes'], ['ciclo', 'Ciclo']];
    const meses = E.modo === 'ciclo' ? '' : E.mesesRango.map((i) => `<button class="btn ${i === E.kmes ? 'pri' : ''}" data-kmes="${i}" style="padding:4px 9px;font-size:11px">${MESES[i]}</button>`).join('');
    const enCurso = E.modo !== 'ciclo' && E.mesCorte >= 0 && E.kmes === E.mesCorte && !R.mesCerrado ? 'Mes en curso' : '';
    const ini = enCiclo && c?.vertexInicio ? c.vertexInicio : null;
    const dias = ini ? Math.round((Date.parse(R.corte) - Date.parse(ini)) / 86_400_000) : 0;
    // El corte de un mes cerrado es la medianoche del día siguiente: se muestra el último día incluido
    const rango = ini ? `<span><b style="color:var(--dat)">${esc(E.sel)}</b> · del ${formatearFecha(ini)} al ${formatearFecha(new Date(Date.parse(R.corte) - 1).toISOString())} · ${fx(dias)} ${dias === 1 ? 'día' : 'días'}</span>` : '';
    const tablas = `<div class="fiaDos">${tabla('Por línea', lin)}${tabla('Por CERO', cer)}</div>`;
    const cuerpo = !enCiclo ? `${cards}\n    ${tablas}`
      : ini ? `${cards}\n    <div class="sec">La planta en esas mismas fechas</div>${tablas}`
        : `<div class="kpiM"><div class="k" style="grid-column:1/-1;text-align:center"><b class="nd">${nota}</b></div></div>`;
    return `<section class="fia"><div class="sec">Fiabilidad del mantenimiento</div>
    <div class="row" style="margin:6px 0">${modos.map(([m, n]) => `<button class="btn ${E.modo === m ? 'pri' : ''}" data-kmodo="${m}" style="padding:4px 9px;font-size:11px">${n}</button>`).join('')}<span class="sepv"></span>${meses}${rango}<span style="color:var(--mute);font-size:11px;margin-left:8px">${enCurso}</span></div>
    ${cuerpo}</section>`;
  }

  function ordenesMant(): string {
    const cols: [OrdenMant['columna'], string][] = [['ABIERTA', '#FF8A4C'], ['EN BANCO', '#A98BFF'], ['ESPERANDO REPUESTO', '#F6B83C'], ['CERRADA', '#5FE29A']];
    const num = (o: OrdenMant) => String(o.numeroSap ?? o.intervencion_num);
    const porFecha = (a: OrdenMant, b: OrdenMant) => (Date.parse(fechaOrden(b) ?? '') || 0) - (Date.parse(fechaOrden(a) ?? '') || 0);
    const tarjeta = (o: OrdenMant, col: string) => {
      const fo = fechaOrden(o);
      const t1 = `${num(o)} · ${TIPOS[o.tipo] ?? o.tipo}`, t2 = `${o.cero}${conM(o.cero)}`;
      const det = `${t1} · ${t2} · ${fo ? formatearFecha(fo) : '—'} · ${o.lugar ?? '—'} · ${o.horas == null ? '—' : fx(o.horas, 1) + ' h'}`;
      return `<div class="ord" style="border-left-color:${col}" title="${esc(det)}"><small title="${esc(t1)}">${esc(t1)}</small><b class="mono" title="${esc(t2)}">${esc(t2)}</b></div>`;
    };
    // Una franja por estado, de arriba abajo; a la izquierda el nombre y su número, a la derecha las tarjetas de a 5 por renglón
    let h = `<div class="ordFilas scr" tabindex="0" role="region" aria-label="Órdenes">`;
    cols.forEach(([n, col]) => {
      const todas = R.ordenes.filter((o) => o.columna === n);
      const en = todas.filter((o) => o.enPeriodo).sort(porFecha), fuera = todas.filter((o) => !o.enPeriodo).sort(porFecha);
      h += `<div class="ordFila"><div class="ordCab" style="color:${col}"><b>${n}</b><span>${todas.length}</span></div><div class="ordTar">`;
      if (!todas.length) h += `<p class="nota">Ninguna</p>`;
      en.slice(0, 200).forEach((o) => { h += tarjeta(o, col); });
      fuera.slice(0, 200).forEach((o) => { h += tarjeta(o, col); });
      h += '</div></div>';
    });
    return h + `</div>`;
  }

  function repuestosMant(): string {
    const filas = R.repuestos.length
      ? R.repuestos.slice(0, 500).map((r) => `<tr><td>${esc(r.codigo)}</td><td class="f">${esc(r.nombre)}</td><td class="f">${esc(r.tipoComponente ?? '—')}</td><td class="r">${fx(r.usadosMes)}</td><td class="r" style="color:${r.vecesSinExistencia ? 'var(--warn)' : 'inherit'}">${fx(r.vecesSinExistencia)}</td></tr>`).join('')
      : `<tr><td colspan="5">—</td></tr>`;
    return `<div class="lista scr" style="padding:0 8px"><table class="tabla"><thead><tr><th>Código</th><th>Repuesto</th><th>Tipo de componente</th><th class="r">Usados (mes)</th><th class="r">Veces sin existencia</th></tr></thead><tbody>${filas}</tbody></table></div>`;
  }

  /** Contenedor derecho de las subpestañas distintas de «SAP y horas» */
  function derecho(): string {
    const hueco = E.conConsola ? `<div class="mtConsolaHost" id="mtConsola"></div>` : '';
    return hueco + (E.sub === 'ordenes' ? ordenesMant() : repuestosMant());
  }

  function vistaMant(): string {
    const ciclo = E.sub !== 'ordenes' && E.sub !== 'rep';
    const titMapa = `Desgaste · ${dibujados} CEROS${sinDibujar > 0 ? ` (${sinDibujar} sin dibujar)` : ''}${alCorte}`;
    const eligeUno = `<p class="nota">Elige un CERO en el mapa</p>`;
    let h = '';
    if (R.mesCerrado) h += `<div class="mes on">Mes cerrado</div>`;
    const der = ciclo
      ? (c
        ? `<span class="mt">${esc(c.cero)}${conM(c.cero)} · SAP vs VERTEX</span><div class="der"><div class="derArr">${reloj(c)}${tresDatos(c)}</div><div class="tendBajo"><div class="sec">Tendencia por mes</div>${tendencia()}</div></div>`
        : `<span class="mt">SAP vs VERTEX</span>${E.cargando ? '<p class="nota">Cargando…</p>' : eligeUno}`)
      : `<div class="der">${derecho()}</div>`;
    h += `<div class="grid2${ciclo ? ' ciclo' : ''}"><div class="marco mapaMarco"><span class="mt">${titMapa}</span><div class="mapaScr">${mapa()}</div></div>
    <div class="marco derMarco">${der}</div></div>`;
    return ciclo ? h + mantKpi() : h;
  }

  return { vistaMant };
}
