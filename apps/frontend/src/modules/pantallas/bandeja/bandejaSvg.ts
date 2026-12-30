// @ts-nocheck
/*
 * Reproducción fiel de la pestaña Bandeja del boceto C3 (boceto_C3_trabajo.html, «03 · BANDEJA», líneas ~1502–1616):
 * grafCaso, vistaBandeja y paretoBandeja. Devuelven las mismas cadenas HTML/SVG del boceto.
 * Solo cambian los datos: salen del contrato (src/contracts/bandeja.ts) y la serie real del caso; lo que falta es «—».
 * El dibujo de la caja/CERO (escena) es el de Planta (plantaSvg.ts). Código portado casi literal, sin tipos a propósito.
 */
import { crearPlanta } from '../planta/plantaSvg';
import { ETIQUETA_ESTADO, TIPOS, estadoCaso, etiquetaCorta, fechaFrase, filtrarCasos, marcasEscena, nombreCausa } from './datosBandeja';
import { formatearFechaHora } from '../../../shared/hora/horaColombia';
import { conM } from '../motores';

export const SUBS_BJ = [['anom', 'Anomalías']];
/** Añade « 1M» / « 2M» tras cada «CERO-nnn» de un texto (solo lo visible) */
const mm = (t) => String(t ?? '').replace(/CERO-\d+/g, (c) => c + conM(c));
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const fx = (n, d = 0) => (n == null || Number.isNaN(Number(n)) ? '—' : Number(n).toLocaleString('es-CO', { minimumFractionDigits: d, maximumFractionDigits: d }));

const paso = (rango) => { const raw = rango / 4 || 1, p = 10 ** Math.floor(Math.log10(raw)), m = raw / p; return (m <= 1 ? 1 : m <= 2 ? 2 : m <= 5 ? 5 : 10) * p; };

/** Gráfica del caso con la serie real; '' si no hay lecturas (la vista pone «Sin lecturas para este caso»). */
export function grafCaso(b, serie, H = 240) {
  const W = 520, B = H - 40, A = H - 70, x0 = 42, x1 = W - 10;
  let s = `<svg viewBox="0 0 ${W} ${H}" class="sheet" role="img" aria-label="Gráfica del caso">`;
  const tit = (t) => { s += `<text x="0" y="14" font-size="13" letter-spacing="2" fill="#2BE0F0">${esc(String(t).toUpperCase())}</text>`; };
  if (b.grafica === 'componente') {
    tit(`DESDE EL CAMBIO DE COMPONENTE · ${b.cero ? b.cero + conM(b.cero) : '—'}`);
    s += `<rect x="${x0}" y="80" width="${(x1 - x0) * .55}" height="40" fill="#A98BFF" opacity=".35"/><text x="${x0 + 8}" y="105" font-size="12" fill="#DCE6E2">${esc(b.detalle || '—')}</text><rect x="${x0 + (x1 - x0) * .55}" y="80" width="${(x1 - x0) * .45}" height="40" fill="none" stroke="#F6B83C" stroke-dasharray="5 4"/><text x="${x0 + (x1 - x0) * .55 + 8}" y="105" font-size="12" fill="#F6B83C">prueba pendiente</text><text x="${x0}" y="160" font-size="12" fill="#86999A">Antes de ponerlo en marcha: revisar impeller y cuerpo de bomba.</text>`;
    return s + '</svg>';
  }
  const pts = (serie?.puntos || []).filter((p) => p.v != null && Number.isFinite(new Date(p.t).getTime()));
  if (!serie || !pts.length) return '';
  const u = serie.unidad || '';
  const ts = pts.map((p) => new Date(p.t).getTime()), t0 = Math.min(...ts), t1 = Math.max(...ts);
  const xT = (ms) => (t1 === t0 ? (x0 + x1) / 2 : x0 + (ms - t0) / (t1 - t0) * (x1 - x0));
  const vs = pts.map((p) => p.v), um = serie.umbral?.valor;
  let lo = Math.min(0, ...vs), hi = Math.max(...vs, Number.isFinite(um) ? um : -Infinity);
  const st = paso(hi - lo || 1); lo = Math.floor(lo / st) * st; hi = Math.ceil(hi / st) * st; if (hi === lo) hi = lo + st;
  const yV = (v) => B - (v - lo) / (hi - lo) * A;
  tit(serie.titulo || b.cabecera);
  if (!(st > 0) || !Number.isFinite(lo) || !Number.isFinite(hi)) return ''; // guarda: un paso nulo dejaría el bucle sin fin
  for (let v = lo, k = 0; v <= hi + st / 100 && k < 50; v += st, k++) s += `<path d="M${x0} ${yV(v)}H${x1}" stroke="#16242A"/><text x="${x0 - 6}" y="${yV(v) + 3}" text-anchor="end" class="lblm">${fx(v, st < 1 ? 1 : 0)} ${esc(u)}</text>`;
  if (Number.isFinite(um)) s += `<path d="M${x0} ${yV(um)}H${x1}" stroke="#F6B83C" stroke-dasharray="5 4"/><text x="${x1}" y="${yV(um) - 5}" text-anchor="end" font-size="10.5" fill="#F6B83C">${esc(serie.umbral.texto || '')}</text>`;
  if (b.grafica === 'nodo') {
    const w = Math.max(2, (x1 - x0) / pts.length - 4);
    pts.forEach((p, i) => { const ok = p.v > 0, x = xT(ts[i]); s += `<rect x="${x - w / 2}" y="${ok ? 30 : B - 8}" width="${w}" height="${ok ? A : 8}" fill="${ok ? '#2BE0F0' : '#FF5468'}" opacity="${ok ? .55 : 1}"/>`; });
  } else {
    let p = ''; pts.forEach((q, i) => { p += (i ? 'L' : 'M') + xT(ts[i]).toFixed(1) + ' ' + yV(q.v).toFixed(1); });
    s += `<path d="${p}" fill="none" stroke="#2BE0F0" stroke-width="2"/>`;
  }
  if (serie.marca) {
    const m = new Date(serie.marca.t).getTime();
    if (Number.isFinite(m)) {
      const xm = Math.min(x1, Math.max(x0, xT(m))), ym = (() => { let k = 0; ts.forEach((t, i) => { if (Math.abs(t - m) < Math.abs(ts[k] - m)) k = i; }); return yV(vs[k]); })();
      if (b.grafica === 'corte' || b.grafica === 'tension') s += `<rect x="${xm - 8}" y="30" width="16" height="${A}" fill="#FF5468" opacity=".1"/>`;
      s += `<circle cx="${xm}" cy="${ym}" r="5.5" fill="none" stroke="#F6B83C" stroke-width="2" class="halo"/><text x="${xm > (x0 + x1) / 2 ? xm - 8 : xm + 8}" y="${ym - 8}" text-anchor="${xm > (x0 + x1) / 2 ? 'end' : 'start'}" font-size="11" fill="#F6B83C">${esc(serie.marca.texto || '')}</text>`;
    }
  }
  s += `<text x="${x0}" y="${H - 18}" class="lblm">${formatearFechaHora(t0)} → ${formatearFechaHora(t1)}</text>`;
  return s + '</svg>';
}

export function paretoBandeja(pareto, mes = '') {
  const d = (pareto || []).map((x) => [x.causa, x.minutos]);
  if (!d.length) return `<div class="marco" style="padding:40px;text-align:center;color:var(--mute)">Sin paros minados en el período</div>`;
  const mx = Math.max(...d.map((x) => x[1]), 1), tot = d.reduce((a, x) => a + x[1], 0) || 1; let acc = 0;
  let s = `<div class="marco" style="padding:14px"><span class="mt">Pareto de causas · minutos de paro de ${esc(mes || 'el período')}</span><svg class="sheet" viewBox="0 0 1200 ${d.length * 44 + 30}" role="img" aria-label="Pareto">`;
  d.forEach(([n, m], i) => {
    acc += m; const y = 14 + i * 44, w = m / mx * 700;
    s += `<text x="0" y="${y + 20}" font-size="12.5" fill="#DCE6E2">${esc(n)}</text><rect x="260" y="${y + 6}" width="${w}" height="20" fill="${i < 3 ? 'rgba(246,184,60,.35)' : 'rgba(134,153,154,.25)'}" stroke="${i < 3 ? '#F6B83C' : '#506468'}"/>
      <text x="${266 + w}" y="${y + 21}" font-family="Consolas,monospace" font-size="11.5" fill="#DCE6E2">${fx(m)} min</text><text x="1190" y="${y + 21}" text-anchor="end" font-family="Consolas,monospace" font-size="11.5" fill="#86999A">${fx(acc / tot * 100)} % acumulado</text>`;
  });
  return s + '</svg></div>';
}

/**
 * E: { sub, bfil, linea, band (id), causaSel {id: causaId}, serie (SerieCaso | 'cargando' | 'error' | null), ahora, cargando }
 * R: RespuestaBandeja
 */
export function crearBandeja(D, R, E) {
  const P = crearPlanta(D, { caja: null, linea: null, fuera: null, guia: -1, ficha: null, sel: { cero: null }, flash: false });
  const { escena } = P;
  /** Texto del filtro en 0: «No hay paros de CERO-009 en este período» */
  const textoVacio = () => {
    const q = E.bfil === 'paro' ? 'paros' : E.bfil === 'adv' ? 'advertencias' : 'anomalías';
    const de = E.nombreEq ? ` de ${E.nombreEq}` : E.cero ? ` de ${E.cero + conM(E.cero)}` : E.linea ? ` de la línea ${E.linea}` : '';
    return `No hay ${q}${de} en este período`;
  };
  const quien = (b) => (b.cierre?.automatico ? 'Carga automática' : b.cierre?.usuario || '—');
  const formulario = (it) => {
    const f = E.form, bo = E.borrador || {}, dis = E.guardando ? 'disabled' : '';
    const t = { DESCARTAR: 'Descartar caso', REVISION: 'Crear revisión', ASIGNAR: 'Asignar CERO' }[f];
    let campo = '';
    if (f === 'DESCARTAR') campo = `<label for="bjMotivo">Motivo</label><input class="inp" id="bjMotivo" maxlength="400" placeholder="Mínimo 10 caracteres" value="${esc(bo.motivo || '')}">`;
    else if (f === 'REVISION') campo = `<label for="bjNota">Nota (opcional)</label><input class="inp" id="bjNota" maxlength="400" value="${esc(bo.nota || '')}">`;
    else {
      const ceros = (E.ceros || []).filter((z) => z !== it.cero);
      campo = `<label for="bjDestino">CERO destino</label><select class="inp" id="bjDestino"><option value="">Elegir CERO</option>${ceros.map((z) => `<option value="${esc(z)}" ${bo.destino === z ? 'selected' : ''}>${esc(z)}</option>`).join('')}</select>`;
    }
    return `<section class="plano" id="bjForm"><div class="plt"><span>${t}</span></div><div class="frm">${campo}</div><div class="row" style="margin-top:8px"><button type="button" class="btn pri" data-bjg="guardar" ${dis}>Guardar</button><button type="button" class="btn" data-bjg="cancelar" ${dis}>Cancelar</button></div></section>`;
  };
  function vistaBandeja() {
    const items = filtrarCasos(R.casos, E);
    // Los filtros Todos/Advertencias/Paros van en la franja, en la fila de Anomalías/Historial (PantallaBandeja)
    let h = '';
    if (R.cargando) return h + `<div class="marco" style="padding:40px;text-align:center;color:var(--mute)">Cargando…</div>`;
    if (R.error) return h + `<div class="marco" style="padding:40px;text-align:center;color:var(--warn)" role="alert">${esc(R.error)}</div>`;
    if (!items.length) return h + `<div class="marco" style="padding:40px;text-align:center;color:var(--mute)">${esc(textoVacio())}</div>`;
    const it = items.find((b) => b.id === E.band) || items[0];
    // (sin cabecera del caso: la frase de la línea la reemplaza)
    const c = it.cero ? D.CEROS[it.cero] : null;
    const sug = nombreCausa(R.causas, it.causaSugeridaId);
    const elegidaId = E.causaSel[it.id] ?? it.causaId ?? null;
    const elegida = elegidaId != null;
    h += `<div class="bjgrid"><div class="lcol"><div class="lwrap"><div class="lista" id="blist">`;
    items.forEach((b) => {
      const [i2, c2] = TIPOS[b.tipo] || ['▲', '#F6B83C'], [et, ec] = ETIQUETA_ESTADO[estadoCaso(b)];
      const sub2 = `<span class="chip ${ec}" ${!b.resuelto && E.puede ? `data-bjflot="${esc(b.id)}" title="Elegir la causa" style="cursor:pointer"` : ''}>${et}</span> ${esc(mm(b.detalle))}`;
      h += `<div class="li ${b.id === it.id ? 'on' : ''}" data-band="${esc(b.id)}"><span style="color:${c2};font-size:14px">${i2}</span><div><b>${esc(mm(b.titulo))}</b><small>${sub2}</small></div><span class="t">${etiquetaCorta(b.instante, E.ahora)}</span></div>`;
    });
    h += `</div></div></div><div class="caso${E.ampliado ? ' ampliado' : ''}">${it.ceroAsignado ? '<div class="nota">CERO asignado a mano</div>' : ''}`;
    let esc1 = '';
    const cj = it.caja && D.CAJA[it.caja] ? it.caja : null, huerf = it.tipo === 'huerf';
    // La distribución es la de hoy: si el CERO del caso ya no está en esa caja (rotó después), se dibuja la caja
    // con el CERO en el punto que dice el caso (it.punto; sin él, el 1)
    let cajaObj = null;
    if (cj && c && !huerf && !D.CAJA[cj].puntos.some((t) => t.cero === c.code)) {
      const n = Number(it.punto ?? 1);
      cajaObj = { ...D.CAJA[cj], puntos: D.CAJA[cj].puntos.map((t) => (t.t === n ? { ...t, cero: c.code, huerf: false } : t)) };
    }
    if (cj || (c && !huerf)) { try { esc1 = escena({ cj, cajaObj, c: huerf ? null : c, huerf, ...marcasEscena(it), maxh: 'calc(100vh - 250px)' }); } catch { esc1 = ''; } }
    let graf = '';
    if (it.grafica !== 'componente' && E.serie === 'cargando') graf = '<div class="nota" style="padding:20px 0">Cargando…</div>';
    else {
      graf = grafCaso(it, E.serie && typeof E.serie === 'object' ? E.serie : null);
      if (!graf) graf = '<div class="marco" style="padding:30px;text-align:center;color:var(--mute)">Sin lecturas para este caso</div>';
    }
    h += `<div class="casog"><div class="marco" style="padding:4px">${esc1}</div><div class="casod">${graf}</div></div>`;
    const ico_g = '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><path d="M2 2h9l3 3v9H2z" fill="none" stroke="currentColor" stroke-width="1.4"/><path d="M5 2v4h6V2M5 14v-4h6v4" fill="none" stroke="currentColor" stroke-width="1.4"/></svg>';
    const ico_h = '<svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><path d="M3 1.5h7l3 3v10H3z" fill="none" stroke="currentColor" stroke-width="1.4"/><path d="M5.5 8h5M5.5 11h5M9.5 1.5v3h3" fill="none" stroke="currentColor" stroke-width="1.4"/></svg>';
    const dis = E.guardando ? 'disabled' : '';
    // Frase de la ventana flotante: alarma · CERO · línea · fecha en que se dio
    // «Sobretemperatura externa (oH2): CERO-008» / «Corriente alta en MT-056» → solo la alarma
    const nomAl = (b) => String(b.titulo ?? '').replace(/:.*$/, '').replace(/\s+en\s+(CERO|MT)-\S+$/, '').trim();
    const fraseDe = (b) => `${nomAl(b)}${b.cero ? ` en el ${b.cero + conM(b.cero)}` : ''}${b.linea ? ` · línea ${b.linea}` : ''}${b.caja ? ` · ${b.caja}` : ''} · ${fechaFrase(b.instante)}`;
    const frase = `<span class="bjFrase">${esc(fraseDe(it))}</span>`;
    const selector = `<label class="selc ${elegida ? 'elegida' : ''}"><span class="mano">👆</span><select id="selCausa" aria-label="Causa sugerida"><option value="">${esc(sug ?? '—')}</option>${R.causas.filter((x) => !x.ambito || (x.ambito === 'FRECUENCIA' && it.frecuencia) || x.id === elegidaId).map((x) => `<option value="${x.id}" ${elegida && x.id === elegidaId ? 'selected' : ''}>${esc(x.nombre)}</option>`).join('')}<option disabled>──────</option><option value="descartar" class="bjDesc" ${elegidaId === -1 ? 'selected' : ''}>Descartar</option></select></label><button type="button" class="bjIco" data-bjg="anotar" title="Guardar" aria-label="Guardar" ${elegida && !E.guardando ? '' : 'disabled'}>${ico_g}</button>`;
    const hoja = !it.enRevision ? `<button type="button" class="bjIco bjHoja" data-bjg="revision" title="Crear revisión" aria-label="Crear revisión" ${dis}>${ico_h}</button>` : '';
    const asig = !it.cero || it.ceroAsignado ? `<button type="button" class="btn" data-bjg="asignar" ${dis}>Asignar CERO</button>` : '';
    const flot = E.flot && E.flot.id === it.id && E.puede && !it.resuelto;
    /* De la señal al costo · historial: alarmas cerradas, una frase por fila */
    const cerr = filtrarCasos(R.casos, { ...E, sub: 'hist', bfil: null }).sort((a, b) => new Date(b.cierre?.en ?? 0).getTime() - new Date(a.cierre?.en ?? 0).getTime());
    const fila = (b) => {
      const cz = nombreCausa(R.causas, b.causaId);
      const res = b.cierre?.descartado ? 'descartada' : cz ? `por ${cz.charAt(0).toLowerCase() + cz.slice(1)}` : 'en revisión';
      return `<div class="hfila">${esc(`${fraseDe(b)} · ${res} · cerró: ${quien(b)}${b.cierre?.en ? `, ${fechaFrase(b.cierre.en)}` : ''}`)}</div>`;
    };
    // Ampliar: el historial ocupa todo el caso (figura y gráfica se ocultan)
    const icoAmp = E.ampliado
      ? '<svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><path d="M6 1v5H1M10 1v5h5M6 15v-5H1M10 15v-5h5" fill="none" stroke="currentColor" stroke-width="1.4"/></svg>'
      : '<svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true"><path d="M1 6V1h5M15 6V1h-5M1 10v5h5M15 10v5h-5" fill="none" stroke="currentColor" stroke-width="1.4"/></svg>';
    h += `<div class="sec cmp">De la señal al costo · historial<button type="button" class="bjIco bjAmp" data-bjamp="1" title="${E.ampliado ? 'Reducir' : 'Ampliar'}" aria-label="${E.ampliado ? 'Reducir el historial' : 'Ampliar el historial'}">${icoAmp}</button></div><div class="hist1">${cerr.length ? cerr.map(fila).join('') : '<div class="hfila" style="color:var(--mute)">Sin alarmas cerradas en este período</div>'}</div>`;
    // Ventana flotante (clic en «por revisar»): frase, causa, disquete y hoja; no ocupa espacio del contenedor
    if (flot) h += `<div class="bjFlot" role="dialog" aria-label="Elegir la causa" style="left:${E.flot.x}px;top:${E.flot.y}px"><div class="bjFlotT">${frase}<button type="button" class="bjFlotX" data-bjflotx="1" aria-label="Cerrar">✕</button></div><div class="acciones bjLinea">${selector}${asig}${hoja}</div>${E.errGuardar ? `<div class="nota" role="alert" style="color:var(--err)">${esc(E.errGuardar)}</div>` : ''}${E.form ? formulario(it) : ''}</div>`;
    h += `</div></div>`;
    return h;
  }
  return { vistaBandeja };
}
