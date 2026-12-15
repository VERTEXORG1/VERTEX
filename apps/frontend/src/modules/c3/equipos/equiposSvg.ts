// @ts-nocheck
/*
 * Reproducción fiel de la pestaña Equipos del boceto C3 (boceto_C3_trabajo.html, bloque «02 · EQUIPOS — Narrador»,
 * líneas ~1382–1500): SUBS_EQ, HILO_EQ, hilo, donaEq, cicloCard, vidaSVG, compsDe, tarjetaEq, panelResumen, datosEq,
 * tarjetaEqCaja y vistaEquipos. El dibujo interactivo del CERO (escena, piezas PZ) es el de Planta: se reutiliza el de
 * plantaSvg.ts. Solo cambian los datos: salen de DatosPlanta + el período (datosEquipos.ts); lo que la API no da es «—».
 * Código portado casi literal: sin comprobación de tipos a propósito, para poder compararlo línea a línea con el boceto.
 */
import type { DatosPlanta } from '../planta/datosPlanta';
import { crearPlanta } from '../planta/plantaSvg';
import type { ExtraEquipo } from './datosEquipos';
import { diasDesde, fechaCorta, fechaHoraCorta, modeloMotor, motorDe, num } from './datosEquipos';

export const SUBS_EQ = [['resumen', 'Resumen'], ['componentes', 'Componentes'], ['motores', 'Motores y sondas'], ['toma', 'Toma, rol y lugar']];
const NOM_COMP = { MOTOR_BOMBA: 'Motor de la bomba', REDUCTOR_2K: 'Reductor 2K', CUERPO_BOMBA: 'Cuerpo de bomba', MOTOR_AGITADOR: 'Motor del agitador (aspas)' };
const HILO_EQ = ['Toma 220 V', 'Inversor', 'Motor', 'Reductor', 'Bomba', 'Sonda → ESP32'];

export interface EstadoEq {
  /** CERO elegido en el árbol */
  eq: string | null;
  sub: string;
  /** clave de la pieza abierta (ficha de pieza) o null */
  pieza: string | null;
}

export function crearEquipos(D: DatosPlanta, S: EstadoEq, X: ExtraEquipo) {
  const { CEROS, CAJA } = D;
  const P = crearPlanta(D, { caja: null, linea: null, fuera: null, guia: -1, ficha: null, sel: { cero: S.eq }, flash: false });
  const { escena, PZ, anillo, arco, lsGet } = P;
  const F = X.ficha, SG = F?.senales, MT = F?.mantenimiento;
  const pad = (n, l = 3) => String(n).padStart(l, '0');
  const fx = (n, d = 0) => (n == null || Number.isNaN(Number(n)) ? '—' : Number(n).toLocaleString('es-CO', { minimumFractionDigits: d, maximumFractionDigits: d }));
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  /* nombre del motor (datos del equipo y leyenda de las gráficas): corto tal cual, largo «Motor n» */
  const nomMotor = (u, i) => { const t = String(u.motor || ''); return t.length > 12 ? `Motor ${i + 1}` : t.charAt(0).toUpperCase() + t.slice(1).toLowerCase(); };
  const colCiclo = (f) => (f >= 1 ? '#FF5468' : '#5FE29A');
  const colSap = (f) => (f >= 1 ? '#FF5468' : '#F6B83C');

  function hilo(pasos, fijo, ajusta) {
    /* cada pieza queda rellena HOLD s y se desvanece; el ciclo dura pasos × HOLD (los @keyframes están en equipos.css) */
    const HOLD = 5, n = pasos.length, T = n * HOLD, k = 'vxe-hglow' + n;
    return `<div class="hilo${ajusta ? ' ajusta' : ''}" aria-label="Recorrido">${pasos.map((h, i) => `${i ? '<i></i>' : ''}<span style="--T:${T}s;--d:${i * HOLD}s;--kf:${k}" title="${h}">${h}</span>`).join('')}${ajusta ? '' : '<em>RECORRIDO</em>'}</div>`;
  }
  /* horas en marcha del período (Momento.horasEnMarcha) frente al total de horas del período */
  function donaEq(c) {
    const h = X.horas, tot = X.totalHoras;
    const ok = Number.isFinite(h) && Number.isFinite(tot) && tot > 0;
    const hv = ok ? Math.min(h, tot) : 0;
    const segs = ok ? [[hv, '#5BE37D'], [Math.max(0, tot - hv), '#5A6B74']] : [[1, '#2B4A59']];
    const total = ok ? tot : 1;
    donaEq.h = ok ? hv : NaN;
    let a = -Math.PI / 2, s = '<svg viewBox="0 0 150 150" width="124" height="124" style="flex:none">';
    segs.forEach(([v, col]) => { if (v <= 0) return; const b = a + v / total * Math.PI * 2 - .001; s += `<path d="${arco(75, 75, 55, a, b)}" stroke="${col}" stroke-width="16" fill="none"/>`; a = b; });
    return s + `<text x="75" y="76" text-anchor="middle" fill="#DCE7EA" font-size="24" font-weight="600" font-family="Consolas,monospace">${fx(donaEq.h, 1)}</text><text x="75" y="94" text-anchor="middle" fill="#86A0AB" font-size="11" font-weight="600" letter-spacing="1.5">VERTEX</text></svg>`;
  }
  function cicloCard(c) {
    const hC = num(MT?.horasDesdeMant), planH = num(MT?.plan?.horasPlan), dPlan = num(MT?.plan?.diasPlan), dC = diasDesde(MT?.ultimaOrden?.fecha);
    const fr = Number.isFinite(hC / planH) ? hC / planH : 0, fd = Number.isFinite(dC / dPlan) ? dC / dPlan : 0;
    return `<div class="pl eqdona"><div class="plt"><span>Horas calendario SAP vs VERTEX</span><span>PlanesMantenimiento</span></div><svg viewBox="0 0 150 150" width="124" height="124" style="flex:none">${anillo(75, 75, 64, 9, fd, colSap(fd))}${anillo(75, 75, 47, 14, fr, colCiclo(fr))}<text x="75" y="76" text-anchor="middle" fill="#DCE7EA" font-size="22" font-weight="600" font-family="Consolas,monospace">${fx(hC)} h</text><text x="75" y="94" text-anchor="middle" fill="#86A0AB" font-size="11" font-weight="600" letter-spacing="1.5">VERTEX</text></svg>
    <div class="eqley"><span><i style="background:#F6B83C"></i>SAP ${fx(dC * 24)} h</span></div></div>`;
  }
  function vidaSVG(c) {
    const W = 1200, x0 = 150, dw = (W - x0 - 10) / 30;
    let s = `<svg viewBox="0 0 ${W} 200" class="sheet">`;
    ['Lugar / toma', 'Rol', 'Marcha (h/día)', 'Avisos', 'Mantenimiento'].forEach((t, i) => { s += `<text x="8" y="${34 + i * 34}" fill="#86A0AB" font-size="10.5">${t}</text><line x1="${x0}" x2="${W - 10}" y1="${40 + i * 34}" y2="${40 + i * 34}" stroke="#1E3440"/>`; });
    for (let d = 0; d <= 30; d += 5) s += `<text x="${x0 + d * dw}" y="196" fill="#5B737E" font-size="9" text-anchor="middle" font-family="Consolas,monospace">${d === 30 ? 'hoy' : '−' + (30 - d) + ' d'}</text>`;
    /* lugar vigente y marcha diaria (serie de la ficha); rol, avisos: sin dato «—» */
    const lv = F?.lugar.vigente;
    const txt = c.caja ? c.caja + ' · T' + (c.tomas.length ? c.tomas.join('+T') : '—') : (lv?.lugar || c.lugar);
    s += `<rect x="${x0}" y="22" width="${30 * dw}" height="14" rx="2" fill="#6A86C8" opacity=".7"/><text x="${x0 + 4}" y="33" fill="#0B161C" font-size="9" font-weight="700">${esc(txt)} · vigente</text>`;
    const dias = {}; (F?.serie || []).forEach((p) => { const t = new Date(p.t).getTime(); if (!Number.isFinite(t) || !Number.isFinite(Number(p.segMarcha))) return; const d = 29 - Math.floor((Date.now() - t) / 86400000); if (d < 0 || d > 29) return; dias[d] = (dias[d] || 0) + Number(p.segMarcha) / 3600; });
    const dk = Object.keys(dias);
    if (dk.length) dk.forEach((d) => { const h = Math.min(24, dias[d]), bh = Math.max(1, 24 * h / 24); s += `<rect x="${x0 + Number(d) * dw + 1}" y="${96 - bh * 0.9 + 14}" width="${dw - 2}" height="${bh * 0.9}" fill="#5BE37D" opacity=".8"/>`; });
    else s += `<text x="${x0 + 4}" y="${90 + 11}" fill="#5B737E" font-size="9">—</text>`;
    s += `<text x="${x0 + 4}" y="${56 + 11}" fill="#5B737E" font-size="9">${esc(c.rol ? String(c.rol).toUpperCase() : '—')}</text><text x="${x0 + 4}" y="${124 + 11}" fill="#5B737E" font-size="9">—</text>`;
    const uo = MT?.ultimaOrden; s += `<text x="${x0 + 4}" y="${158 + 11}" fill="#5B737E" font-size="9">${uo ? esc(uo.codigo + ' · ' + fechaCorta(uo.fecha) + (uo.tipo ? ' · ' + uo.tipo : '')) : '—'}</text>`;
    return s + '</svg>';
  }
  function compsDe(c) {
    /* tipo, nombre, serie, desde: de componentes[] de la ficha por tipo; sin dato «—» */
    const L = [['MOTOR_BOMBA', 'Motor de la bomba'], ['REDUCTOR_2K', 'Reductor 2K'], ['CUERPO_BOMBA', 'Cuerpo de bomba']];
    if (c.doble) L[1] = ['MOTOR_AGITADOR', 'Motor del agitador (aspas)'];
    return L.map(([k, n]) => { const x = (F?.componentes || []).find((y) => y.tipo === k); return [k, n, x?.serie || '—', x ? fechaCorta(x.desde) : '—', x]; });
  }
  function tarjetaEq(c) {
    const sub = S.pieza ? 'pieza' : S.sub;
    if (sub === 'pieza') {
      const p0 = PZ[S.pieza] || PZ.tanque, mo = S.pieza === 'motorImp' ? motorDe(F, 'imp') : S.pieza === 'motorAspa' ? motorDe(F, 'aspa') : null;
      const p = mo !== null || S.pieza === 'motorImp' || S.pieza === 'motorAspa' ? { ...p0, f: [['Marca / modelo', modeloMotor(mo)], ['Placa', (mo?.placa || '—') + (mo?.placaVerificada === true ? ' · verificada' : '')]] } : p0, cp = p.comp ? compsDe(c).find((x) => x[0] === p.comp) || [p.comp, p.n, '—', '—', null] : null;
      return `<div class="plt"><span>Pieza · ${esc(p.n)}</span><span>Componentes · EquipoComponenteHistorial</span></div><p style="margin:0 0 8px;color:var(--mute)">${esc(p.s)}</p>
      <div class="g2"><dl class="kv">${p.f.map(([k, v]) => `<dt>${esc(k)}</dt><dd>${v === null ? `<span class="ed" contenteditable="true" data-edk="${esc(S.pieza + '.' + k)}">${esc(lsGet('vx.c3.' + S.pieza + '.' + k) || '— (editable)')}</span>` : esc(String(v).replace('<num>', pad(c.num)))}</dd>`).join('')}</dl>
      <div>${cp ? `<dl class="kv"><dt>Serie</dt><dd>${cp[2]}</dd><dt>Montada en</dt><dd>${c.code}</dd><dt>Desde</dt><dd>${cp[3]}</dd><dt>Horas con este equipo</dt><dd>${fx(cp[4]?.horas)}</dd><dt>Última orden</dt><dd>—</dd></dl><div class="tt">Dónde estuvo esta pieza</div><ul class="pk"><li><span>${c.code}</span><span class="v">desde ${cp[3]}</span></li></ul>` : '<p class="nota">Pieza no serializada: se cuenta como repuesto (cantidades, sin precios aquí).</p>'}</div></div>
      <div class="row" style="margin-top:10px"><button class="btn" data-pzcerrar="1">← Volver a la subpestaña</button></div>`;
    }
    if (sub === 'componentes') return `<div class="plt"><span>Componentes serializados</span><span>EquipoComponenteHistorial</span></div><table class="tabla"><thead><tr><th>Tipo</th><th>Serie</th><th>Desde</th><th class="r">Horas</th></tr></thead><tbody>${(F?.componentes?.length ? F.componentes.map((x) => `<tr><td class="f"><b>${esc(NOM_COMP[x.tipo] || x.tipo)}</b><br><small style="color:var(--mute);font-family:var(--m)">${esc(x.tipo)}</small></td><td>${esc(x.serie || '—')}</td><td>${fechaCorta(x.desde)}</td><td class="r">${fx(x.horas, 0)}</td></tr>`) : ['<tr><td class="f">—</td><td>—</td><td>—</td><td class="r">—</td></tr>']).join('')}</tbody></table>
    <div class="tt">No serializados (repuestos)</div><div style="color:var(--mute);font-size:12px">Impeller · rodamientos · sellos · eje · campana · pin elástico · araña · válvulas Sauder · manguera · codos de retorno</div>
    <section class="plano"><div class="plt"><span>Postdata · filtro + sensor de volumen</span><span>Equipos.tiene_postdata · Componentes (POSTDATA)</span></div><div class="row"><span class="chip">postdata: ${F?.cero.tienePostdata == null ? '—' : F.cero.tienePostdata ? 'sí' : 'no'}</span><span class="nota" style="margin:0">Su PLC puede cambiar la frecuencia (origen PLC_POSTDATA).</span><button class="btn" data-pz="postdata">Ver pieza «Postdata»</button></div></section>`;
    if (sub === 'motores') {
      const tm = (t) => (c.caja && CAJA[c.caja] ? CAJA[c.caja].tomas[t - 1] : null);
      const ms = F?.motores || [];
      const col = ms.length ? ms.map((m, i) => ({ fn: m.funcion, toma: m.toma ? m.toma.cajaCodigo + ' · T' + m.toma.toma : 'sin toma', inv: m.toma?.inversor ? [m.toma.inversor.modelo, m.toma.inversor.serie].filter(Boolean).join(' · ') || '—' : '—', son: m.sonda?.codigo || (i ? '— (una sonda por CERO)' : '—'), mod: modeloMotor(m), placa: m.placa || '—', ver: m.placaVerificada === true, red: '—' }))
        : (c.doble ? [['IMPELLER', 1], ['ASPAS', 2]] : [['BOMBA', c.tomas[0] || 1]]).map(([fn, t]) => { const x = tm(t); return { fn, toma: c.caja ? c.caja + ' · T' + t : 'sin toma', inv: x ? x.inv.serie : '—', son: c.doble && fn === 'ASPAS' ? '— (una sonda por CERO)' : '—', mod: '—', placa: '—', ver: false, red: '—' }; });
      col.forEach((m, i) => { m.red = c.doble ? (i ? 'caja del aspa' : 'no') : (/ASPA|AGITA/i.test(m.fn) ? '—' : 'sí · 2K'); if (!ms.length) m.red = '—'; });
      const fila = (n, k) => `<tr><td class="f" style="color:var(--mute)">${n}</td>${col.map((m) => `<td>${esc(m[k])}</td>`).join('')}</tr>`;
      const filaRed = col.some((m) => m.red !== '—') ? fila('Reductor', 'red') : '';
      return `<div class="plt"><span>Motores y sondas</span><span>Motores · FuncionesMotor · AsignacionSondaCero</span></div><table class="tabla tnw"><thead><tr><th></th>${col.map((m) => `<th>${esc(m.fn)}</th>`).join('')}</tr></thead><tbody>${fila('Toma', 'toma')}${fila('Inversor', 'inv')}${fila('Sonda', 'son')}${fila('Motor', 'mod')}<tr><td class="f" style="color:var(--mute)">Placa</td>${col.map((m) => `<td>${esc(m.placa)}${m.ver ? ' <span class="chip ok">verificada</span>' : ''}</td>`).join('')}</tr>${filaRed}</tbody></table>
      <p class="nota">Perfil ${c.doble ? 'CERO_DOBLE (A): 2 motores, 1 sonda, 2 tomas' : 'CERO_SIMPLE (B): 1 motor, 1 sonda, 1 toma'} (PerfilesEquipo, editable).</p>`;
    }
    if (sub === 'toma') {
      const lv = F?.lugar.vigente;
      const lugar = lv ? [lv.sistema ? (/^\d+$/.test(lv.sistema) ? 'Línea ' + lv.sistema : lv.sistema) : null, lv.cajaCodigo, lv.lugar].filter(Boolean).join(' · ') || '—' : (c.linea ? 'Línea ' + c.linea + ' · ' + c.caja : 'Fuera de línea · ' + c.lugar);
      const tm0 = F?.motores.find((m) => m.toma)?.toma;
      const tomaTxt = tm0 ? tm0.cajaCodigo + ' · T' + tm0.toma : (c.caja ? c.caja + ' · T' + (c.tomas.length ? c.tomas.join(' + T') : '—') : 'sin toma');
      const rol = (F?.cero.rol || c.rol || '—').toUpperCase();
      const fila = (a, r, d, h, v) => `<tr><td>${esc(a)}${v ? ' <span class="chip ok">vigente</span>' : ''}</td><td>${esc(r)}</td><td>${d}</td><td>${h}</td></tr>`;
      const hl = (F?.lugar.historial || []).map((x) => fila(x.lugar || '—', !x.hasta ? rol : '—', fechaCorta(x.desde), x.hasta ? fechaCorta(x.hasta) : 'hoy', !x.hasta));
      const ht = (F?.tomaHistorial || []).map((x) => fila(x.cajaCodigo + ' · T' + x.toma, !x.hasta ? rol : '—', fechaCorta(x.desde), x.hasta ? fechaCorta(x.hasta) : 'hoy', !x.hasta));
      const filas = [...hl, ...ht].join('') || '<tr><td>—</td><td>—</td><td>—</td><td>—</td></tr>';
      const B = F?.baliza;
      return `<div class="plt"><span>Toma, rol y lugar</span><span>TomaInversorHistorial · EquipoRolHistorial · UbicacionesActivo</span></div>
      <dl class="kv" style="margin-bottom:12px"><dt>Lugar vigente</dt><dd>Cúcuta · ${esc(lugar)}</dd><dt>Toma</dt><dd>${esc(tomaTxt)}</dd><dt>Rol</dt><dd>${esc(rol)}</dd><dt>Fuente del dato</dt><dd><span class="chip ${c.fuente === 'TOMA' ? 'c' : 'v'}">${c.fuente}</span></dd></dl>
      <div class="tt">Historial</div><table class="tabla tnw"><thead><tr><th>Lugar / toma</th><th>Rol</th><th>Desde</th><th>Hasta</th></tr></thead><tbody>${filas}</tbody></table>
      <section class="plano"><div class="plt"><span>Baliza y postura</span><span>Balizas · AsignacionBalizaEquipo · EventosPostura</span></div><dl class="kv"><dt>Baliza (MAC)</dt><dd>${esc(B?.mac || '—')}</dd><dt>Pila</dt><dd>${B && B.pila != null ? fx(B.pila, 0) + ' %' : '—'} <code class="col">Balizas.pila_pct</code></dd><dt>Última vez vista</dt><dd>${B?.ultimaVez ? fechaCorta(B.ultimaVez) : '—'} <code class="col">ultima_lectura_en</code></dd><dt>Postura</dt><dd>— <code class="col">EventosPostura</code></dd><dt>Regla</dt><dd>acostado + sin conexión ≥ 30 min (POSTURA_MANT_MIN) = mantenimiento</dd></dl></section>`;
    }
    return panelResumen(c);
  }
  function panelResumen(c) {
    /* señales del período de la ficha; la mini-serie sale de serie[]; Bus DC e índice de anomalía solo el valor (o «—») */
    const ult = (k) => { const v = SG?.[k]; return typeof v === 'number' ? v : NaN; };
    const sp = [['Frecuencia de salida', 'Hz', 'frecuenciaHz', ult('frecuenciaHz'), 1, '#2BE0F0', null, ''], ['Corriente', 'A', 'corrienteA', ult('corrienteA'), 1, '#FF8A4C', null, ''], ['Temperatura del motor (sonda)', '°C', 'temperaturaC', ult('temperaturaC'), 1, '#F6B83C', 70, 'umbral 70 °C'], ['Bus DC', 'V', null, ult('busDcV'), 0, '#A98BFF', null, ''], ['Potencia', 'kW', 'potenciaKw', ult('potenciaKw'), 2, '#5FE29A', null, Number.isFinite(ult('energiaKwh')) ? 'energía ' + fx(ult('energiaKwh'), 1) + ' kWh' : ''], ['Índice de anomalía (estimado)', '×1000', null, NaN, 0, '#86999A', 400, '']];
    /* una línea por motor si la ficha trae seriesMotor con 2 o más; si no, la serie de siempre. Null no es cero. */
    const SM = (F?.seriesMotor || []).length >= 2 ? F.seriesMotor : null;
    const COL_M2 = '#A98BFF'; // segundo motor: mismo color en todas las gráficas
    const conj = SM ? SM.map((m) => m.puntos || []) : [F?.serie || []];
    const lin = (k, col, um) => {
      const ls = k ? conj.map((ps) => ps.filter((p) => p[k] != null).map((p) => [new Date(p.t).getTime(), Number(p[k])]).filter(([t, v]) => Number.isFinite(t) && p_ok(v))).map((pts, i) => ({ pts, i })).filter((l) => l.pts.length >= 2) : [];
      if (!ls.length) return '<svg viewBox="0 0 200 44" width="100%" height="44" preserveAspectRatio="none" style="flex:1"><line x1="0" x2="200" y1="22" y2="22" stroke="#2B4A59" stroke-dasharray="3 4"/></svg>';
      /* escala común de tiempo y de valores para todos los motores (incluye el umbral) */
      const ts = ls.flatMap((l) => l.pts.map((q) => q[0])), vs = ls.flatMap((l) => l.pts.map((q) => q[1]));
      const t0 = Math.min(...ts), t1 = Math.max(...ts) || t0 + 1, mn = Math.min(...vs, um ?? Infinity), mx = Math.max(...vs, um ?? -Infinity), r = mx - mn || 1;
      const yy = (v) => (40 - (v - mn) / r * 36).toFixed(1);
      const pl = ls.map((l) => `<polyline fill="none" stroke="${l.i ? COL_M2 : col}" stroke-width="1.5" vector-effect="non-scaling-stroke" points="${l.pts.map(([t, v]) => ((t - t0) / ((t1 - t0) || 1) * 200).toFixed(1) + ',' + yy(v)).join(' ')}"/>`).join('');
      return `<svg viewBox="0 0 200 44" width="100%" height="44" preserveAspectRatio="none" style="flex:1">${um != null ? `<line x1="0" x2="200" y1="${yy(um)}" y2="${yy(um)}" stroke="#F6B83C" stroke-dasharray="4 3" vector-effect="non-scaling-stroke" opacity=".7"/>` : ''}${pl}</svg>`;
    };
    /* leyenda de las líneas: solo con dos o más motores, una vez en la cabecera */
    const leyM = SM ? `<span class="eqleym" style="margin-left:10px;display:inline-flex;gap:10px">${SM.map((m, i) => `<span><svg width="18" height="8" viewBox="0 0 18 8"><line x1="0" x2="18" y1="4" y2="4" stroke="${i ? COL_M2 : '#2BE0F0'}" stroke-width="1.5"/></svg> ${esc(nomMotor(m, i))}</span>`).join(' ')}</span>` : '';
    /* promedio en marcha de cada motor en el período (ponderado por segundos de marcha), en el color de su línea */
    const promM = (ps, k) => { let s = 0, w = 0; for (const p of ps) if (p[k] != null && p_ok(Number(p[k]))) { const g = Number(p.segMarcha) || 1; s += Number(p[k]) * g; w += g; } return w ? s / w : NaN; };
    const valor = (v) => (SM && v[2] ? SM.map((m, i) => `<span class="eqvalm" style="color:${i ? COL_M2 : v[5]}">${esc(nomMotor(m, i))} ${fx(promM(m.puntos || [], v[2]), v[4])}</span>`).join(' · ') : fx(v[3], v[4]));
    function p_ok(v) { return Number.isFinite(v); }
    return `<div class="g2"><div class="pl eqdona"><div class="plt"><span>Horas en marcha · período</span><span>Momento · horasEnMarcha</span></div>${donaEq(c)}<div class="eqley"><span><i style="background:#5BE37D"></i>VERTEX ${fx(donaEq.h, 1)} h</span></div></div>${cicloCard(c)}</div>
      <div class="pl eqsen"><div class="plt"><span>Temperatura del motor (°C) · período</span><span>con sus señales vecinas${leyM}</span></div><div class="mini">${sp.map((v) => `<div><b>${v[0]} · ${v[1]}</b>${lin(v[2], v[5], v[6])}<small${SM ? ' style="white-space:normal"' : ''}>${valor(v)}${v[7] ? ' · ' + v[7] : ''}</small></div>`).join('')}</div></div>`;
  }
  function datosEq(c) {
    /* última lectura de cada motor (nunca el promedio de los dos) */
    const U = F?.ultimas || [], una = U.length === 1 ? U[0] : null;
    const pot = U.map((u) => num(u.potenciaKw)).filter((v) => Number.isFinite(v)), tem = U.map((u) => num(u.temperaturaC)).filter((v) => Number.isFinite(v));
    const ha = (u) => (u.enMarcha ? `${fx(u.frecuenciaHz, 1)} Hz · ${fx(u.corrienteA, 1)} A` : 'parado');
    const nom = (u, i) => esc(nomMotor(u, i));
    return [...(U.length > 1 ? U.map((u, i) => [nom(u, i), ha(u)]) : [['Frecuencia', una ? ha(una) : '—']]), ['Potencia', `${pot.length ? fx(pot.reduce((a, b) => a + b, 0), 2) : '—'} kW`], ['Temperatura', `${tem.length ? fx(Math.max(...tem), 1) : '—'} °C`], ['Horas / ciclo', `${fx(MT?.horasDesdeMant)} / ${fx(MT?.plan?.horasPlan)} h`], ['Días / SAP', `${fx(diasDesde(MT?.ultimaOrden?.fecha))} / ${fx(MT?.plan?.diasPlan)} d`]];
  }
  function tarjetaEqCaja(c) {
    return !S.pieza && S.sub === 'resumen' ? panelResumen(c) : `<div class="pl">${tarjetaEq(c)}</div>`;
  }
  function encabezado() {
    const c = CEROS[S.eq];
    if (!c) return '<div class="plHd"><h2>Equipos</h2><span class="ruta">Elige un CERO en el árbol</span></div>';
    return `<div class="plHd"><h2>${esc(c.code)}</h2>${hilo(HILO_EQ, 4, true)}<div class="subs">${SUBS_EQ.map(([k, n]) => `<span class="subc ${!S.pieza && S.sub === k ? 'on' : ''}" data-eqsub="${k}" role="button" tabindex="0" title="${n}">${n}</span>`).join('')}</div></div>`;
  }
  function vistaEquipos() {
    const c = CEROS[S.eq];
    if (!c) return '<div class="marco eqvacio"><p class="nota" style="margin:0">Elige un CERO en el árbol.</p></div>';
    let h = '';
    if (c.revisar) h += `<div class="cap" style="margin:0 0 10px"><b>REVISAR</b><p>Revisar antes de usar: cambió un componente y nadie ha confirmado la prueba (Equipos.revisar_antes_uso).</p><button class="btn pri" disabled title="Pendiente: sin ruta en el backend">Confirmar revisión</button></div>`;
    const fit = S.pieza || S.sub !== 'resumen';   /* fuera de Resumen la pantalla no se desplaza */
    h += `<div class="eqgrid${fit ? ' fit' : ''}"><div class="eqizq"><div class="marco" style="padding:8px 6px 4px;position:relative"><span class="mt">Despiece · ${esc(c.code)} · ${c.doble ? 'CERO_DOBLE (A · doble motorización)' : 'CERO_SIMPLE (B · motor único + reductor 2K)'}</span>
      ${escena({ cj: c.caja, c: c.doble ? null : c, lupa: !c.doble, lab: false, datos: datosEq(c), datosTit: F?.ultimas?.[0]?.instante ? `LECTURA ${fechaHoraCorta(F.ultimas[0].instante)}` : 'SIN LECTURAS', maxh: '' })}
      <div class="eqclic">Clic en una pieza para ver su serie y su historia.</div></div></div>
    <div class="eqder">
      <div id="eqcard">${tarjetaEqCaja(c)}</div>
    </div></div>`;
    if (S.sub === 'resumen') h += `<div class="pl"><div class="plt"><span>Vida del equipo · últimos 30 días</span><span>EstadoTramos · CambiosEstado · IntervencionesMantenimiento</span></div>${vidaSVG(c)}</div>`;
    return h;
  }

  return { encabezado, vistaEquipos, montarEscenas: P.montarEscenas, iniciarAnim: P.iniciarAnim, detenerAnim: P.detenerAnim };
}
