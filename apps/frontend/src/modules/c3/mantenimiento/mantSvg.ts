/*
 * Reproducción fiel de la pestaña «04 · MANTENIMIENTO» del boceto C3 (boceto_C3_trabajo.html, líneas 1617–1709):
 * colCiclo, colSap, vistaMant, mantKpi, ordenesMant y repuestosMant. Devuelven las mismas cadenas HTML/SVG del boceto.
 * Solo cambian los datos: salen del contrato (src/contracts/mantenimiento.ts); lo que falta es «—».
 * Todo bucle de dibujo tiene tope (grupos fijos, MAX_POR_GRUPO, 60 marcas del reloj).
 */
import type { CicloCero, KpiFila, OrdenMant, RespuestaKpi, RespuestaMantenimiento, RespuestaTendencia } from '../../../contracts/mantenimiento';
import { conM, marcaM } from '../motores';
import { formatearDiaMes, formatearFecha, formatearFechaHora } from '../../../shared/hora/horaColombia';
import { COLOR_GRUPO, GRUPOS, MAX_POR_GRUPO, MESES, POR_RENGLON, claveMes, duracionMin, fechaOrden, filasPorCero, frac, ordenesDeCero } from './datosMant';
import type { MetricaTend, ModoFia } from './datosMant';

const TIPOS: Record<string, string> = { PREVENTIVO: 'Preventivo', CORRECTIVO: 'Correctivo', INSPECCION: 'Inspección' };

export const SUBS_MANT: [string, string][] = [['ciclo', 'SAP y horas'], ['ordenes', 'Tablero'], ['rep', 'Repuestos']];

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
  /** Tipo de falla elegido (null = todas) y los tipos que conoce la última respuesta */
  causa: string | null;
  causas: RespuestaKpi['causas'];
  tmet: MetricaTend;
  /** Orden elegida para el recorrido (null = la última del CERO) */
  ordenSel: number | null;
  vOrd: 'tab' | 'sap';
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

  function mapa(): string {
    // 12 CEROS por renglón; si un grupo tiene más, sigue en los renglones siguientes bajo el mismo rótulo
    const renglones = grupos.map(([, cs]) => Math.max(1, Math.ceil(cs.length / POR_RENGLON)));
    const total = renglones.reduce((a, n) => a + n, 0);
    const ancho = 66 + (POR_RENGLON - 1) * 57 + 27 + 10;
    let m = `<svg class="sheet" viewBox="0 0 ${ancho} ${total * 50 + 10}" role="img" aria-label="Mapa de desgaste">`;
    let fila = 0;
    grupos.forEach(([n, cs, col], gi) => {
      m += `<text x="4" y="${30 + fila * 50 + 5}" font-family="Consolas,monospace" font-weight="700" font-size="13" fill="${col}">${n}</text>`;
      cs.forEach((x, j) => {
        const y = 30 + (fila + Math.floor(j / POR_RENGLON)) * 50;
        const cx = 66 + (j % POR_RENGLON) * 57, fd = fCal(x), fhh = frac(x.horasCiclo, x.cadaHoras), sel = x.cero === E.sel;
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
    let r = `<svg class="sheet" viewBox="0 0 440 330" role="img" aria-label="Ciclo de ${esc(k.cero)}">`;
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
    r += `<text x="160" y="142" text-anchor="middle" font-family="Consolas,monospace" font-size="30" font-weight="700" fill="#F6B83C">${hCal(k) == null ? '—' : fx(hCal(k)) + ' h'}</text><text x="160" y="160" text-anchor="middle" class="lbl">DE ${k.cadaDias == null ? '—' : fx(k.cadaDias * 24) + ' h'} · CALENDARIO SAP</text>
    <text x="160" y="190" text-anchor="middle" font-family="Consolas,monospace" font-size="15" fill="${colCiclo(fH)}">${k.horasCiclo == null ? '—' : fx(k.horasCiclo)} / ${k.cadaHoras == null ? '—' : fx(k.cadaHoras)} h</text><text x="160" y="206" text-anchor="middle" class="lbl">HORAS REALES DE MARCHA</text>
    <g class="ver" data-eq="${esc(k.cero)}" tabindex="0" role="link" aria-label="Ver equipo ${esc(k.cero)}"><rect x="110" y="214" width="100" height="22" fill="transparent"/><text x="160" y="229" text-anchor="middle" font-size="11" style="fill:var(--dat)">Ver equipo →</text></g>`;
    r += `<g font-size="11"><rect x="300" y="40" width="10" height="10" fill="#F6B83C"/><text x="314" y="49" fill="#DCE6E2">Horas calendario SAP</text><rect x="300" y="62" width="10" height="10" fill="#5FE29A"/><text x="314" y="71" fill="#DCE6E2">Horas reales VERTEX</text><text x="300" y="90" fill="#86999A" font-size="10">Rojo: tiempo cumplido</text></g></svg>`;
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

  function hitos(): string {
    const lista = ordenesDeCero(R.ordenes, E.sel);
    if (!lista.length) return `<section class="hitos"><div class="sec">Recorrido de la orden</div><p class="nota">Sin órdenes</p></section>`;
    const o = lista.find((x) => x.intervencion_num === E.ordenSel) ?? lista[0];
    const h = o.hitos;
    const tipo = (t: string) => TIPOS[t] ?? t;
    const opts = lista.map((x) => {
      const fo = fechaOrden(x);
      return `<option value="${x.intervencion_num}"${x === o ? ' selected' : ''}>${esc(tipo(x.tipo))} · ${esc(fo ? formatearFecha(fo) : 'sin fecha')} · ${esc(x.columna.toLowerCase())}${x.numeroSap ? ` · SAP ${esc(x.numeroSap)}` : ''}</option>`;
    }).join('');
    const fecha = (v: string | null): [string, boolean] => (v ? [formatearFechaHora(v), false] : ['Sin registrar', true]);
    const dur = (m: number | null, cero = false): [string, boolean] => (m == null ? ['Sin registrar', true] : cero && m === 0 ? ['Sin espera', false] : [duracionMin(m), false]);
    const est: [string, [string, boolean]][] = [['Retiro', fecha(h.retiradoEn)], ['Llega al banco', fecha(h.llegadaLugarEn)], ['Espera repuesto', dur(h.esperaRepuestoMin, true)], ['Trabajo', dur(h.trabajoMin)], ['Regreso', fecha(h.regresoEn)]];
    return `<section class="hitos"><div class="sec">Recorrido de la orden</div>
    <div class="row"><select class="sl" data-sel="orden" aria-label="Orden del CERO">${opts}</select><span class="nota" style="margin:0">Banco: ${esc(h.lugar ?? '—')} · Prioridad: ${esc(h.prioridad ?? '—')}</span></div>
    <ol class="ruta">${est.map(([n, [v, off]]) => `<li${off ? ' class="off"' : ''}><i></i><small>${n}</small><b>${esc(v)}</b></li>`).join('')}</ol></section>`;
  }

  function tendencia(): string {
    const T = E.tend;
    const d = T && T !== 'cargando' && T !== 'error' ? T : null;
    const boton = ([k, n]: [MetricaTend, string]) => `<button class="btn ${E.tmet === k ? 'pri' : ''}" data-tmet="${k}" style="padding:4px 9px;font-size:11px">${n}</button>`;
    const ctl = `<div class="row" style="margin:6px 0">${([['mtbf', 'MTBF'], ['mttr', 'MTTR'], ['preventivoATiempo', 'A tiempo']] as [MetricaTend, string][]).map(boton).join('')}</div>`;
    if (!d) return `${ctl}<p class="nota">${T === 'cargando' ? 'Cargando…' : T === 'error' ? 'No se pudo consultar la tendencia' : '—'}</p>`;
    const pct = E.tmet === 'preventivoATiempo';
    const vals = MESES.map((_, i) => d.meses.find((m) => m.mes === claveMes(i, E.anio))?.[E.tmet] ?? null);
    const tope = pct ? 100 : Math.max(1, ...vals.map((v) => v ?? 0));
    let s = `<svg class="tend" viewBox="0 0 420 150" role="img" aria-label="Tendencia por mes">`;
    vals.forEach((v, i) => {
      const x = 10 + i * 66, alto = v == null ? 0 : Math.max(0, Math.min(1, v / tope)) * 80, on = i === E.kmes;
      if (v != null) s += `<rect x="${x + 11}" y="${118 - alto}" width="34" height="${alto.toFixed(1)}" style="fill:${on ? 'var(--dat)' : 'var(--mute)'};opacity:${on ? 1 : 0.5}"><title>${MESES[i]}: ${pct ? fx(v) + ' %' : fx(v, 1) + ' h'}</title></rect><text x="${x + 28}" y="${112 - alto}" text-anchor="middle" font-size="11" font-family="Consolas,monospace" style="fill:var(--ink)">${pct ? fx(v) + '%' : fx(v, 1)}</text>`;
      s += `<text x="${x + 28}" y="136" text-anchor="middle" font-size="11" style="fill:${on ? 'var(--dat)' : 'var(--mute)'}"${on ? ' font-weight="700"' : ''}>${MESES[i]}</text>`;
    });
    return `${ctl}${s}<line x1="6" y1="118" x2="414" y2="118" style="stroke:var(--ln2)"/></svg>`;
  }

  function mantKpi(): string {
    const k = E.kpi;
    const datos = k && k !== 'cargando' && k !== 'error' ? k : null;
    const enCiclo = E.modo === 'ciclo';
    const per = E.modo === 'mes' ? 'en el mes' : E.modo === 'tri' ? 'en el trimestre' : 'en el ciclo';
    const nota = k === 'cargando' ? 'Cargando…' : k === 'error' ? 'No se pudo consultar la fiabilidad' : enCiclo ? (c ? 'Sin mediciones del CERO' : 'Elige un CERO en el mapa para ver su ciclo') : '—';
    const fm = (v: number | null) => (v == null ? '—' : fx(v, 1));
    const colCump = (v: number | null) => (v == null ? '' : `color:${v < 80 ? 'var(--warn)' : 'var(--ok)'}`);
    // Ciclo: las tarjetas son del CERO elegido (su fila); Mes y Trimestre, de la planta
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
    const modos: [ModoFia, string][] = [['mes', 'Mes'], ['tri', 'Trimestre'], ['ciclo', 'Ciclo']];
    const meses = E.modo === 'ciclo' ? '' : MESES.map((m, i) => `<button class="btn ${i === E.kmes ? 'pri' : ''}" data-kmes="${i}"${E.mesCorte >= 0 && i > E.mesCorte ? ' disabled' : ''} style="padding:4px 9px;font-size:11px">${m}</button>`).join('');
    const causas = E.causas.length || E.causa ? E.causas : [];
    const cant = (n: number) => (enCiclo ? '' : ` (${fx(n)})`); // las cantidades son de la planta, no del CERO
    const totalF = causas.reduce((a, x) => a + x.fallas, 0);
    const opCausa = `<option value=""${E.causa ? '' : ' selected'}>Todas las fallas${causas.length ? cant(totalF) : ''}</option>${causas.map((x) => `<option value="${esc(x.codigo)}"${x.codigo === E.causa ? ' selected' : ''}>${esc(x.nombre)}${cant(x.fallas)}</option>`).join('')}${E.causa && !causas.some((x) => x.codigo === E.causa) ? `<option value="${esc(E.causa)}" selected>${esc(E.causa)}</option>` : ''}`;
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
    <div class="row" style="margin:6px 0">${modos.map(([m, n]) => `<button class="btn ${E.modo === m ? 'pri' : ''}" data-kmodo="${m}" style="padding:4px 9px;font-size:11px">${n}</button>`).join('')}<span class="sepv"></span>${meses}${rango}<span style="color:var(--mute);font-size:11px;margin-left:8px">${enCurso}</span><select class="sl" data-sel="causa" aria-label="Tipo de falla" style="margin-left:auto">${opCausa}</select></div>
    ${cuerpo}
    <div class="sec">Tendencia por mes</div>${tendencia()}</section>`;
  }

  function ordenesMant(): string {
    const cols: [OrdenMant['columna'], string][] = [['ABIERTA', '#FF8A4C'], ['EN BANCO', '#A98BFF'], ['ESPERANDO REPUESTO', '#F6B83C'], ['CERRADA', '#5FE29A']];
    const num = (o: OrdenMant) => String(o.numeroSap ?? o.intervencion_num);
    const porFecha = (a: OrdenMant, b: OrdenMant) => (Date.parse(fechaOrden(b) ?? '') || 0) - (Date.parse(fechaOrden(a) ?? '') || 0);
    const tarjeta = (o: OrdenMant, col: string) => {
      const fo = fechaOrden(o);
      return `<div class="ord" style="border-left-color:${col}"><small>${esc(num(o))} · ${esc(TIPOS[o.tipo] ?? o.tipo)}</small><b class="mono">${esc(o.cero)}${conM(o.cero)}</b><div class="ordm">${esc(fo ? formatearFecha(fo) : '—')} · ${esc(o.lugar ?? '—')} · ${o.horas == null ? '—' : fx(o.horas, 1) + ' h'}</div></div>`;
    };
    if (E.vOrd === 'sap') {
      const filas = R.ordenes.filter((o) => o.sap).sort((a, b) => Date.parse(a.sap!.fechaSap) - Date.parse(b.sap!.fechaSap)).slice(0, 500).map((o) => {
        const s = o.sap!, d = s.diferenciaDias;
        const dif = d == null ? '—' : d === 0 ? 'Mismo día' : d > 0 ? `SAP ${fx(d)} ${d === 1 ? 'día' : 'días'} antes` : `SAP ${fx(-d)} ${d === -1 ? 'día' : 'días'} después`;
        return `<tr><td>${esc(num(o))}</td><td>${esc(o.cero)}${conM(o.cero)}</td><td>${esc(formatearFecha(s.fechaSap))}</td><td class="r">${s.horasEseDia == null ? '—' : fx(s.horasEseDia, 1) + ' h' + (s.proyectada ? ' estimadas' : '')}</td><td>${esc(s.fechaHoras ? formatearFecha(s.fechaHoras) : '—')}</td><td class="f">${dif}</td></tr>`;
      }).join('');
      return (filas
        ? `<div class="lista scr" style="padding:0 8px"><table class="tabla"><thead><tr><th>Orden</th><th>CERO</th><th>Fecha SAP</th><th class="r">Horas reales ese día</th><th>Fecha por horas</th><th>Diferencia</th></tr></thead><tbody>${filas}</tbody></table></div>`
        : `<p class="nota">Aún no hay órdenes de SAP. Carga el Excel.</p>`);
    }
    let h = `<div class="ordCols">`;
    cols.forEach(([n, col]) => {
      const todas = R.ordenes.filter((o) => o.columna === n);
      const en = todas.filter((o) => o.enPeriodo).sort(porFecha), fuera = todas.filter((o) => !o.enPeriodo).sort(porFecha);
      h += `<div><div class="sec" style="margin-top:0;color:${col}">${n}<span class="cnt">${todas.length}</span></div><div class="scr" tabindex="0" role="region" aria-label="${n}">`;
      if (!todas.length) h += `<p class="nota">Ninguna</p>`;
      en.slice(0, 200).forEach((o) => { h += tarjeta(o, col); });
      if (fuera.length) h += `<div class="sepa">Otras fechas</div>` + fuera.slice(0, 200).map((o) => tarjeta(o, col)).join('');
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

  /** Recuadro único de la franja: horas calendario al corte del CERO elegido (SAP y VERTEX); sin CERO, `sap` y `vertex` van null */
  function cajasFranja(): { t: string; sap: string | null; vertex: string | null } {
    return {
      t: 'Horas calendario al corte',
      sap: c ? `${c && hCal(c) != null ? fx(hCal(c)) : '—'} h SAP` : null,
      vertex: c ? `${c.horasCiclo == null ? '—' : fx(c.horasCiclo)} h VERTEX` : null,
    };
  }

  function vistaMant(): string {
    if (E.sub === 'ordenes') return ordenesMant();
    if (E.sub === 'rep') return repuestosMant();
    const titMapa = `Desgaste · ${dibujados} CEROS${sinDibujar > 0 ? ` (${sinDibujar} sin dibujar)` : ''}${alCorte}`;
    const eligeUno = `<p class="nota">Elige un CERO en el mapa</p>`;
    let h = '';
    if (R.mesCerrado) h += `<div class="mes on">Mes cerrado</div>`;
    const der = c
      ? `<span class="mt">${esc(c.cero)}${conM(c.cero)} · SAP y horas</span>${reloj(c)}${tresDatos(c)}`
      : `<span class="mt">SAP y horas</span>${E.cargando ? '<p class="nota">Cargando…</p>' : eligeUno}`;
    h += `<div class="grid2"><div class="marco" style="padding:12px 10px 4px"><span class="mt">${titMapa}</span>${mapa()}</div>
    <div class="marco" style="padding:12px">${der}</div></div>`;
    return h + (c ? hitos() : `<section class="hitos">${eligeUno}</section>`) + mantKpi();
  }

  return { vistaMant, cajasFranja };
}
