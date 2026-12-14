/*
 * Reproducción fiel de la pestaña «04 · MANTENIMIENTO» del boceto C3 (boceto_C3_trabajo.html, líneas 1617–1709):
 * colCiclo, colSap, vistaMant, mantKpi, ordenesMant y repuestosMant. Devuelven las mismas cadenas HTML/SVG del boceto.
 * Solo cambian los datos: salen del contrato (src/contracts/mantenimiento.ts); lo que falta es «—».
 * Todo bucle de dibujo tiene tope (grupos fijos, MAX_POR_GRUPO, 60 marcas del reloj).
 */
import type { CicloCero, KpiFila, OrdenMant, RespuestaKpi, RespuestaMantenimiento } from '../../../contracts/mantenimiento';
import { formatearDiaMes, formatearFechaHora } from '../../../shared/hora/horaColombia';
import { COLOR_GRUPO, GRUPOS, MAX_POR_GRUPO, MESES, POR_RENGLON, duracionMin, filasPorCero, frac, ultimaOrden } from './datosMant';

export const SUBS_MANT: [string, string][] = [['ciclo', 'Ciclo: SAP y horas'], ['ordenes', 'Órdenes'], ['rep', 'Repuestos']];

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
  kpi: RespuestaKpi | 'cargando' | 'error' | null;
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
  const alCorte = (() => { const s = formatearFechaHora(R.corte); return s === '—' ? '' : ` · al ${s.slice(0, 5)} ${s.slice(11)}`; })();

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
        m += `<g class="tm" data-mant="${esc(x.cero)}"><circle cx="${cx}" cy="${y}" r="27" fill="#000" fill-opacity="0"/>${pend}<g class="tmv">${anillo(cx, y, 18, 4, fd, colSap(fd))}${anillo(cx, y, 12, 3, fhh, colCiclo(fhh))}<text x="${cx}" y="${y + 3.5}" text-anchor="middle" font-family="Consolas,monospace" font-size="9" fill="${sel ? '#2BE0F0' : '#DCE6E2'}">${numCero(x)}</text>${sel ? `<circle cx="${cx}" cy="${y}" r="24" fill="none" stroke="#2BE0F0" stroke-width="1.5"/>` : ''}</g><title>${esc(x.cero)} · SAP ${fx(hCal(x))} de ${x.cadaDias == null ? '—' : fx(x.cadaDias * 24)} h calendario · VERTEX ${fh(x.horasCiclo)} de ${fh(x.cadaHoras)} reales${(x.pendientes ?? 0) > 0 ? ` · ${x.pendientes} pendientes` : ''}</title></g>`;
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
      const an = Math.min(1, fD) * Math.PI * 2 - Math.PI / 2;
      r += `<path d="M160 160L${(160 + 118 * Math.cos(an)).toFixed(1)} ${(160 + 118 * Math.sin(an)).toFixed(1)}" stroke="#DCE6E2" stroke-width="2"/>`;
    }
    r += `<circle cx="160" cy="160" r="5" fill="#DCE6E2"/>`;
    r += `<text x="160" y="142" text-anchor="middle" font-family="Consolas,monospace" font-size="30" font-weight="700" fill="#F6B83C">${hCal(k) == null ? '—' : fx(hCal(k)) + ' h'}</text><text x="160" y="160" text-anchor="middle" class="lbl">DE ${k.cadaDias == null ? '—' : fx(k.cadaDias * 24) + ' h'} · CALENDARIO SAP</text>
    <text x="160" y="190" text-anchor="middle" font-family="Consolas,monospace" font-size="15" fill="${colCiclo(fH)}">${k.horasCiclo == null ? '—' : fx(k.horasCiclo)} / ${k.cadaHoras == null ? '—' : fx(k.cadaHoras)} h</text><text x="160" y="206" text-anchor="middle" class="lbl">HORAS REALES DE MARCHA</text>`;
    r += `<g font-size="11"><rect x="300" y="40" width="10" height="10" fill="#F6B83C"/><text x="314" y="49" fill="#DCE6E2">Horas calendario SAP</text><rect x="300" y="62" width="10" height="10" fill="#5FE29A"/><text x="314" y="71" fill="#DCE6E2">Horas reales VERTEX</text><text x="300" y="90" fill="#86999A" font-size="10">Rojo: tiempo cumplido</text></g></svg>`;
    return r;
  }

  function capsula(k: CicloCero): string {
    const sap = k.fechaSap ? formatearDiaMes(k.fechaSap) : '—', hor = k.fechaHoras ? formatearDiaMes(k.fechaHoras) : '—';
    let concl = '';
    if (k.fechaSap && k.fechaHoras) {
      const antes = Date.parse(k.fechaSap) <= Date.parse(k.fechaHoras);
      concl = `: <b style="color:#F6B83C">${antes ? 'el calendario llega antes que el desgaste' : 'el desgaste llega antes que el calendario'}</b>`;
    }
    return `<div class="cap" style="border-color:#F6B83C;background:rgba(246,184,60,.07)"><p>SAP pide el preventivo el <b style="color:#F6B83C">${sap}</b> (${k.cadaDias == null ? '—' : fx(k.cadaDias * 24)} h calendario). Al ritmo actual (<b>${fx(k.ritmoHorasDia, 1)} h/día</b>) para entonces llevará <b>≈ ${fx(k.horasAlSap)} h</b> de ${fx(k.cadaHoras)} h (≈ ${k.horasAlSap == null ? '—' : fx(k.horasAlSap / 24)} días de marcha continua). Las horas llegarían a ${fx(k.cadaHoras)} h hasta el <b>${hor}</b>${concl}.</p></div>`;
  }

  function hitos(): string {
    const o = ultimaOrden(R.ordenes, E.sel);
    const h = o?.hitos;
    const f = (v: string | null | undefined) => (v ? formatearFechaHora(v) : '—');
    const prio = h?.prioridad ? `<span class="chip ${/ALTA|URGENTE/i.test(h.prioridad) ? 'w' : 'c'}">${esc(h.prioridad)}</span>` : '—';
    const tras = h?.retiradoEn && h?.llegadaLugarEn ? duracionMin(Math.round((Date.parse(h.llegadaLugarEn) - Date.parse(h.retiradoEn)) / 60000)) : '—';
    const fuera = h?.retiradoEn && h?.regresoEn ? duracionMin(Math.round((Date.parse(h.regresoEn) - Date.parse(h.retiradoEn)) / 60000)) : '—';
    return `<section class="plano" data-pend="el boceto sigue siendo uno solo: mostrar el recorrido de cada orden elegida, no solo la última"><div class="lista" style="padding:4px 8px"><table class="tabla"><thead><tr><th>Hito</th><th>Cuándo</th><th>Columna</th></tr></thead><tbody>
    <tr><td>Retiro de la línea</td><td>${f(h?.retiradoEn)}</td><td><code class="col">IntervencionesMantenimiento.retirado_en</code></td></tr>
    <tr><td><b>Llega al banco</b></td><td>${f(h?.llegadaLugarEn)}</td><td><code class="col">IntervencionesMantenimiento.llegada_lugar_en</code> (nueva) · lugar <code class="col">lugar_zona_id</code>${h?.lugar ? ` · ${esc(h.lugar)}` : ''}</td></tr>
    <tr><td>Espera de repuesto</td><td>${duracionMin(h?.esperaRepuestoMin ?? null)}</td><td><code class="col">IntervencionesMantenimiento.espera_repuesto_min</code></td></tr>
    <tr><td>Trabajo</td><td>${duracionMin(h?.trabajoMin ?? null)}</td><td><code class="col">IntervencionesMantenimiento.trabajo_min</code></td></tr>
    <tr><td>Regreso a línea</td><td>${f(h?.regresoEn)}</td><td><code class="col">IntervencionesMantenimiento.regreso_en</code></td></tr>
    <tr><td>Prioridad de la orden</td><td>${prio}</td><td><code class="col">IntervencionesMantenimiento.prioridad</code></td></tr></tbody></table></div>
    <p class="nota">Traslado = llegada − retiro (${tras}). Fuera de servicio = regreso − retiro (${fuera}).</p></section>`;
  }

  function mantKpi(): string {
    const k = E.kpi;
    const datos = k && k !== 'cargando' && k !== 'error' ? k : null;
    const fm = (v: number | null, u: string) => (v == null ? '—' : fx(v, 1) + ' ' + u);
    const colCump = (v: number | null) => (v == null ? '' : `color:${v < 80 ? 'var(--warn)' : 'var(--ok)'}`);
    const fila = (lab: string, x: KpiFila | null) => `<tr><td>${esc(lab)}</td><td class="r">${x ? fh(x.horasMarcha) : '—'}</td><td class="r">${x ? fx(x.fallas) : '—'}</td><td class="r">${x ? fm(x.mtbf, 'h') : '—'}</td><td class="r">${x ? fm(x.mttr, 'h') : '—'}</td><td class="r" style="${x ? colCump(x.preventivoATiempo) : ''}">${x?.preventivoATiempo == null ? '—' : fx(x.preventivoATiempo) + ' %'}</td></tr>`;
    const cab = (t: string) => `<thead><tr><th>${t}</th><th class="r">Horas de marcha</th><th class="r">Fallas</th><th class="r">MTBF</th><th class="r">MTTR</th><th class="r">Preventivo a tiempo</th></tr></thead>`;
    const tot = datos?.planta ?? null;
    const lin = datos?.porLinea.length ? datos.porLinea.map((x) => fila(x.etiqueta, x)).join('') : `<tr><td colspan="6">${k === 'cargando' ? 'Cargando…' : k === 'error' ? 'No se pudo consultar la fiabilidad' : '—'}</td></tr>`;
    let cer = `<tr><td colspan="6">${k === 'cargando' ? 'Cargando…' : '—'}</td></tr>`;
    if (datos) {
      const { elegido, peores } = filasPorCero(datos, E.sel);
      cer = fila(`${E.sel ?? '—'} (elegido)`, elegido) + peores.map((x) => fila(x.etiqueta, x)).join('');
    }
    const estMes = E.mesCorte < 0 ? '—' : E.kmes === E.mesCorte && !R.mesCerrado ? 'Mes en curso' : E.kmes <= E.mesCorte ? 'mes cerrado' : '—';
    return `<section class="plano" data-pend="elegir el rango (mes, trimestre, ciclo); tendencia por mes; filtrar por tipo de falla"><div class="sec">Fiabilidad del mantenimiento · MTBF · MTTR · preventivo a tiempo</div>
    <div class="row" style="margin:6px 0">${MESES.map((m, i) => `<button class="btn ${i === E.kmes ? 'pri' : ''}" data-kmes="${i}"${E.mesCorte >= 0 && i > E.mesCorte ? ' disabled' : ''} style="padding:4px 9px;font-size:11px">${m}</button>`).join('')}<span style="color:var(--mute);font-size:11px;margin-left:8px">${estMes}</span></div>
    <div class="kpiM"><div class="k"><small>MTBF planta</small><b>${tot ? fm(tot.mtbf, 'h') : '—'}</b></div><div class="k"><small>MTTR planta</small><b>${tot ? fm(tot.mttr, 'h') : '—'}</b></div><div class="k"><small>Preventivo a tiempo</small><b style="${colCump(tot?.preventivoATiempo ?? null)}">${tot?.preventivoATiempo == null ? '—' : fx(tot.preventivoATiempo) + ' %'}</b></div></div>
    <div class="grid2"><div class="lista" style="padding:4px 8px"><table class="tabla">${cab('Por línea')}<tbody>${lin}</tbody></table></div>
    <div class="lista" style="padding:4px 8px"><table class="tabla">${cab('Por CERO')}<tbody>${cer}</tbody></table><small style="color:var(--mute)">Elegido en el mapa de desgaste + los 4 de menor MTBF.</small></div></div>
    <div class="cap"><b>Cómo se calcula</b>
      <p><b>MTBF</b> = horas de marcha del periodo (<code class="col">LecturasInversor5min.seg_marcha</code> ÷ 3600) ÷ número de paros reales <code class="col">Paros.estado = CONFIRMADO</code> cuya causa tiene <code class="col">CausasParo.es_falla = 1</code> (los planificados y los DESCARTADOS no cuentan).<br>
      <b>MTTR</b> = promedio de (<code class="col">regreso_en</code> − <code class="col">retirado_en</code>) en las órdenes CORRECTIVO con <code class="col">IntervencionesMantenimiento.estado = CERRADA</code> del periodo; incluye traslado, espera de repuesto y trabajo.<br>
      <b>Preventivo a tiempo</b> = órdenes PREVENTIVO <code class="col">reinicia_ciclo = 1</code> cerradas dentro de <code class="col">PlanesMantenimiento.cada_dias</code> (90 d) + <code class="col">PREVENTIVO_TOLERANCIA_DIAS</code> (7) ÷ preventivos que vencían en el periodo.<br>
      Por CERO = por <code class="col">equipo_id</code>; por línea = suma de los CEROS que estuvieron en ella (<code class="col">UbicacionesActivo</code>) en el periodo; mes = <code class="col">fecha_fin</code> de la orden (o inicio del paro).</p></div></section>`;
  }

  function ordenesMant(): string {
    const cols: [OrdenMant['columna'], string][] = [['ABIERTA', '#FF8A4C'], ['EN BANCO', '#A98BFF'], ['ESPERANDO REPUESTO', '#F6B83C'], ['CERRADA', '#5FE29A']];
    let h = `<div style="display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:14px">`;
    cols.forEach(([n, col]) => {
      h += `<div><div class="sec" style="margin-top:0;color:${col}">${n}</div>`;
      R.ordenes.filter((o) => o.columna === n).slice(0, 200).forEach((o) => {
        h += `<div class="eslabon" style="margin:8px 18px 8px 0;display:block;border-left:3px solid ${col}"><small>${esc(o.numeroSap ?? o.intervencion_num)} · ${esc(o.tipo)}</small><b class="mono">${esc(o.cero)}</b><div style="color:var(--mute);font-size:11px">${esc(o.lugar ?? '—')} · ${o.horas == null ? '—' : fx(o.horas, 1) + ' h'}</div></div>`;
      });
      h += '</div>';
    });
    h += `</div>`;
    if (!R.ordenes.length) h += `<p class="nota">Sin órdenes de mantenimiento minadas</p>`;
    return h + `<p class="nota">Cada orden guarda retiro, llegada al banco, espera de repuesto, trabajo y regreso (IntervencionesMantenimiento) con horas-hombre y repuestos (cantidades). Sin costos de órdenes.</p>`;
  }

  function repuestosMant(): string {
    const filas = R.repuestos.length
      ? R.repuestos.slice(0, 500).map((r) => `<tr><td>${esc(r.codigo)}</td><td class="f">${esc(r.nombre)}</td><td class="f">${esc(r.tipoComponente ?? '—')}</td><td class="r">${fx(r.usadosMes)}</td><td class="r" style="color:${r.vecesSinExistencia ? 'var(--warn)' : 'inherit'}">${fx(r.vecesSinExistencia)}</td></tr>`).join('')
      : `<tr><td colspan="5">—</td></tr>`;
    return `<div class="lista" style="padding:4px 8px"><table class="tabla"><thead><tr><th>Código</th><th>Repuesto</th><th>Tipo de componente</th><th class="r">Usados (mes)</th><th class="r">Veces sin existencia</th></tr></thead><tbody>${filas}</tbody></table></div>`;
  }

  /** Las tres cajas informativas de la franja (título, valor, pie, color del valor) */
  function cajasFranja(): { t: string; b: string; i: string; color?: string }[] {
    const posibles = c?.cadaDias == null ? '—' : fx(c.cadaDias * 24);
    const antes = c?.fechaSap && c?.fechaHoras ? (Date.parse(c.fechaSap) <= Date.parse(c.fechaHoras) ? 'SAP' : 'Horas') : '—';
    return [
      { t: `SAP · horas calendario al corte${alCorte}`, b: c && hCal(c) != null ? `${fx(hCal(c))} h` : '—', i: `de ${posibles} h (${c?.cadaDias ?? '—'} d × 24 h)` },
      { t: `VERTEX · horas reales al corte${alCorte}`, b: c?.horasCiclo == null ? '—' : `${fx(c.horasCiclo)} h`, i: `de marcha, de ${fx(c?.cadaHoras)} h del plan` },
      { t: 'Lo que llegue primero', b: antes, i: antes === 'SAP' ? 'antes de gastar las horas reales' : antes === 'Horas' ? 'antes de que SAP pida el preventivo' : '—', color: '#F6B83C' },
    ];
  }

  function vistaMant(): string {
    if (E.sub === 'ordenes') return ordenesMant();
    if (E.sub === 'rep') return repuestosMant();
    const titMapa = `Mapa de desgaste · ${dibujados} CEROS${sinDibujar > 0 ? ` (${sinDibujar} sin dibujar)` : ''} · aro exterior horas calendario SAP · aro interior horas reales VERTEX${alCorte}`;
    const eligeUno = `<p class="nota">Elige un CERO en el árbol o en el mapa</p>`;
    let h = '';
    if (R.mesCerrado) h += `<div class="mes on">Mes cerrado: las horas salen de ResumenMensualEquipo (seg_marcha del mes).</div>`;
    const der = c
      ? `<span class="mt">${esc(c.cero)} · calendario SAP contra horas reales</span>${reloj(c)}
    ${capsula(c)}
    <div class="row" style="margin-top:10px"><button class="btn pri" data-toast="Aviso: la creación de la orden preventiva (IntervencionesMantenimiento) aún no está disponible">Programar orden SAP</button><button class="btn" data-eq="${esc(c.cero)}">Ver equipo →</button></div>`
      : `<span class="mt">Calendario SAP contra horas reales</span>${E.cargando ? '<p class="nota">Cargando…</p>' : eligeUno}`;
    h += `<div class="grid2"><div class="marco" style="padding:12px 10px 4px"><span class="mt">${titMapa}</span>${mapa()}</div>
    <div class="marco" style="padding:12px">${der}</div></div>`;
    return h + (c ? hitos() : `<section class="plano">${eligeUno}</section>`) + mantKpi();
  }

  return { vistaMant, cajasFranja };
}
