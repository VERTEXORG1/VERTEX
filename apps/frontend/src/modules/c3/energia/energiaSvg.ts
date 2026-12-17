/*
 * Reproducción fiel de la pestaña «06 · ENERGÍA Y COSTOS» del boceto C3 (boceto_C3_trabajo.html, líneas 1860–1995):
 * candado, enFan, vistaEnergia, precios (+ preciosCalidadPlano), medidoresEnergia, informeCostosPlano y costoOportunidad.
 * Mismas cadenas HTML/SVG; solo cambian los datos (contrato src/contracts/energia.ts). Lo que falta es «—».
 * Las 3 cajas y las subpestañas van a la franja (las dibuja EnergiaC3 por portal): aquí se devuelven aparte del cuerpo.
 * Menú «Agregar equipos» (enPanel): CEROS de flujo.ceros o de R.equipos; tramos y otros solo si R.equipos los trae.
 * Todo bucle de dibujo tiene tope (6 líneas, MAX_VENT ventiladores, MAX_SERIES, MAX_SEGS).
 */
import type { EnergiaCero, LoteOpcion, PrecioProducto, RespuestaEnergiaC3 } from '../../../contracts/energia';
import { conM } from '../motores';
import { OFFSET_COLOMBIA_MS } from '../../../shared/hora/horaColombia';
import {
  LCOLV, MAX_SEGS, MAX_SERIES, MESES_CORTOS, cerosDeLinea, diaCol, diaMes, etiquetaMes, filaInforme, filaOport, lineasDe, mesDePeriodo, mesesMedidores, nombreMes, posMes, suma,
} from './datosEnergia';

const esc = (s: unknown): string => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c] as string);
const fx = (n: number | null | undefined, d = 0): string => (n == null || Number.isNaN(Number(n)) ? '—' : Number(n).toLocaleString('es-CO', { minimumFractionDigits: d, maximumFractionDigits: d }));
const fk = (n: number | null | undefined): string => fx(n, 1);
const peso = (n: number | null | undefined): string => (n == null ? '—' : `$ ${fx(n)}`);

export interface EstadoEnergia {
  sub: string;
  modo: 'mes' | 'lote';
  /** Lote elegido en «Por lote» (ya resuelto) */
  loteSel: number | null;
  /** Lotes para el selector (los de la última respuesta) */
  lotes: LoteOpcion[];
  /** Selección global: línea y CERO */
  linea: number | null;
  cero: string | null;
  cargando?: boolean;
  /** Equipos desmarcados en el menú «Agregar equipos»: 't:TIPO' (tipo entero) o 'TIPO:codigo' */
  off?: ReadonlySet<string>;
  /** Tipos con la lista abierta (▾) */
  abiertos?: ReadonlySet<string>;
  /** Alto de cada fila del flujo (viewBox); por defecto 124 */
  rh?: number;
}

/** Caja informativa de la franja */
export interface CajaEnergia { t: string; b: string; i?: string; color?: string }

type TipoEq = 'CERO' | 'TRAMO' | 'OTRO';
interface ItemEq { id: string; n: string; linea: number | null; kwh: number | null; h: number | null; por: { linea: number; kwh: number | null; horas: number | null }[] }
/** Campo opcional del contrato (lo añade el backend): se lee sin depender de que el tipo ya exista */
interface EquipoResp { tipo: TipoEq; codigo: string; nombre: string; linea: number | null; kwh: number | null; horas?: number | null; porLinea?: ItemEq['por'] }
const TIPOS_EQ: [TipoEq, string, string, string][] = [['CERO', 'CEROS', 'CERO', 'CEROS'], ['TRAMO', 'Tramos de correa', 'tramo', 'tramos'], ['OTRO', 'Otros equipos', 'otro', 'otros']];
const VACIO: ReadonlySet<string> = new Set();

const TIP_PEND = 'Pendiente: sin ruta en el backend';
const btnPend = (txt: string, cls = 'btn', extra = ''): string => `<button type="button" class="${cls}" disabled title="${TIP_PEND}" ${extra}>${txt}</button>`;

export function candado(): string {
  return '<div class="marco" style="padding:30px;text-align:center;color:var(--mute)">🔒 Tu rol no ve pesos. Los hechos —kWh, horas, m²— están en las otras vistas. Los pesos solo con el permiso VER_COSTOS.</div>';
}

export function enFan(x: number, y: number, on: boolean, col: string, k = 1): string {
  const hoja = (a: number) => `<path d="M0 0C-2.5 -3 -2 -8 0 -9C2 -8 2.5 -3 0 0Z" fill="${col}" transform="rotate(${a})"/>`;
  return `<circle cx="${x}" cy="${y}" r="${(11 * k).toFixed(1)}" fill="#0F1C22" stroke="${col}" stroke-width="1.2" opacity=".9"/><g transform="translate(${x} ${y})${k === 1 ? '' : ` scale(${k.toFixed(3)})`}"><g class="fan${on ? ' on' : ''}">${hoja(0)}${hoja(120)}${hoja(240)}<circle r="2" fill="#0A1013" stroke="${col}"/></g></g>`;
}

export function crearEnergia(R: RespuestaEnergiaC3, E: EstadoEnergia) {
  const LS = lineasDe(R);
  // Mes completo (día 1 al último día, o hasta hoy en el mes en curso) → «Diciembre 2026»; rango parcial → «01/12 a 15/12»: los textos no nombran un mes que no se muestra entero
  const tv = Date.parse(R.desde), th = Date.parse(R.hasta);
  const mp = Number.isNaN(tv) || Number.isNaN(th) ? null : mesDePeriodo(R, diaCol(Date.now()));
  const completo = !mp || mp.ym != null || (diaCol(tv).slice(8) === '01' && diaCol(th - 60_000) === diaCol(Date.UTC(Number(diaCol(tv).slice(0, 4)), Number(diaCol(tv).slice(5, 7)), 1) - 1));
  const mesTxt = mp && !completo ? mp.texto : nombreMes(R.desde);

  /** Fechas del período (dd/mm) */
  function periodo() {
    /* Último día incluido: R.hasta es exclusivo → −1 min; en curso: desde + horasPeriodo − 1 min */
    const t0 = Date.parse(R.desde), hp = R.flujo.horasPeriodo, fin = enCurso() && hp != null && !Number.isNaN(t0) ? t0 + hp * 3600_000 : Date.parse(R.hasta);
    return { desde: diaMes(R.desde), hasta: Number.isNaN(fin) ? '—' : diaMes(new Date(fin - 60_000).toISOString()) };
  }

  /* ¿El período sigue en curso? Lote sin fecha de fin, o mes de Colombia igual al actual */
  function enCurso(): boolean {
    if (R.modo === 'lote') {
      const lote = R.lotes.find((l) => l.loteId === R.loteId) ?? E.lotes.find((l) => l.loteId === R.loteId) ?? null;
      return !!lote && !lote.hasta;
    }
    const t = Date.parse(R.desde);
    if (Number.isNaN(t)) return false;
    const mes = (ms: number) => new Date(ms - OFFSET_COLOMBIA_MS).toISOString().slice(0, 7);
    return mes(t) === mes(Date.now());
  }

  /* Equipos por tipo (enPanel / CAT_EN del boceto): CEROS de R.equipos o de flujo.ceros; el resto solo si R.equipos lo trae */
  const off = E.off ?? VACIO;
  const equipos = (R as RespuestaEnergiaC3 & { equipos?: EquipoResp[] }).equipos ?? [];
  const itemsDe = (tipo: TipoEq): ItemEq[] => {
    const de = equipos.filter((q) => q.tipo === tipo).slice(0, 400).map((q): ItemEq => ({ id: q.codigo, n: (q.nombre || q.codigo) + (tipo === 'CERO' ? conM(q.codigo) : ''), linea: q.linea ?? null, kwh: q.kwh ?? null, h: q.horas ?? null, por: q.porLinea ?? [] }));
    if (tipo === 'CERO' && !de.length) return R.flujo.ceros.slice(0, 400).map((c): ItemEq => ({ id: c.cero, n: c.cero + conM(c.cero), linea: c.linea, kwh: c.kwh, h: c.horas, por: [] }));
    return de;
  };
  const ITEMS = new Map<TipoEq, ItemEq[]>(TIPOS_EQ.map(([k]) => [k, itemsDe(k)]));
  const enOn = (k: TipoEq, id?: string): boolean => !off.has('t:' + k) && (id == null || !off.has(`${k}:${id}`));
  /* Aporte de un equipo a la línea n: porLinea[n] si trae porLinea; si no, su kwh/horas cuando x.linea === n */
  const hayEq = equipos.length > 0;
  const pl = (x: ItemEq, n: number) => x.por.find((p) => p.linea === n);
  const enLin = (x: ItemEq, n: number): boolean => (x.por.length ? !!pl(x, n) : x.linea === n);
  const ap = (x: ItemEq, n: number): number | null => (x.por.length ? pl(x, n)?.kwh ?? null : x.linea === n ? x.kwh : null);
  const hr = (x: ItemEq, n: number): number | null => (x.por.length ? pl(x, n)?.horas ?? null : x.linea === n ? x.h : null);
  const todosEq = (): [TipoEq, ItemEq][] => TIPOS_EQ.flatMap(([k]) => (ITEMS.get(k) ?? []).map((x): [TipoEq, ItemEq] => [k, x]));
  /** kWh de una línea = CEROS + tramos + otros marcados; sin `equipos` en la respuesta y nada desmarcado, el valor de la línea */
  const kLinea = (L: { linea: number; kwh: number | null }): number | null =>
    !hayEq && off.size === 0 ? L.kwh : suma(todosEq().filter(([k, x]) => enOn(k, x.id)).map(([, x]) => ap(x, L.linea)));
  /** kWh de una línea con TODOS los equipos (marcados o no): base del % y del grosor del cable (boceto: pc = k / totAll) */
  const kLineaTodos = (L: { linea: number; kwh: number | null }): number | null =>
    !hayEq && off.size === 0 ? L.kwh : suma(todosEq().map(([, x]) => ap(x, L.linea)));

  /* Contenido del menú «Agregar equipos» (lo pinta la franja); respeta la línea elegida */
  function panelEquipos(lsel: number | null): string {
    let tot = 0;
    const kx = (x: ItemEq): number | null => (lsel ? ap(x, lsel) : x.kwh);
    const abiertos = E.abiertos ?? VACIO;
    const filas = TIPOS_EQ.map(([k, nom]) => {
      const its = (ITEMS.get(k) ?? []).filter((x) => !lsel || enLin(x, lsel)), on = enOn(k), ab = abiertos.has(k);
      /* Misma regla por línea que el dibujo: Σ del aporte a cada línea mostrada (sin `equipos`, el kwh del equipo) */
      const kT = suma(its.filter((x) => enOn(k, x.id)).flatMap((x) => (hayEq ? (lsel ? [lsel] : [1, 2, 3, 4, 5, 6]).map((n) => ap(x, n)) : [x.kwh])));
      if (on && kT != null) tot += kT;
      return `<div class="entipo"><label><input type="checkbox" data-etipo="${k}" ${on ? 'checked' : ''}> ${esc(nom)} <small>${its.length}</small></label><b>${kT == null ? '—' : fk(kT) + ' kWh'}</b><button type="button" class="enx" data-eopen="${k}" aria-label="Ver uno por uno" title="Ver uno por uno" aria-expanded="${ab}">${ab ? '▾' : '▸'}</button></div>` +
        (ab ? `<div class="enits">${its.length > 1 ? `<label class="todos${on ? '' : ' off'}"><input type="checkbox" data-etodos="${its.map((x) => `${k}:${esc(x.id)}`).join('|')}" ${its.every((x) => enOn(k, x.id)) ? 'checked' : ''} ${on ? '' : 'disabled'}> Todos<b>${its.filter((x) => enOn(k, x.id)).length} de ${its.length}</b></label>` : ''}${its.map((x) => `<label class="${on ? '' : 'off'}"><input type="checkbox" data-eeq="${k}:${esc(x.id)}" ${enOn(k, x.id) ? 'checked' : ''} ${on ? '' : 'disabled'}> ${esc(x.n)}<b>${kx(x) == null ? '—' : fk(kx(x))}</b></label>`).join('')}</div>` : '');
    }).join('');
    const sop = '<div class="entipo" title="Aún no hay soportes en el modelo de datos"><label style="opacity:.45;cursor:default"><input type="checkbox" disabled title="Aún no hay soportes en el modelo de datos"> Soportes <small>0</small></label><b>sin dato</b></div>';
    return `${filas}${sop}<div class="entot"><span>Total marcado</span><b>${fk(tot)} kWh</b></div>`;
  }

  function cuerpoFlujo(): { cajas: CajaEnergia[]; html: string; panelEq: string } {
    const P = periodo(), lsel = E.linea, c0 = E.cero, linSel = lsel ?? R.soloLinea ?? null, hP = R.flujo.horasPeriodo ?? null;
    const hasta = P.hasta + (enCurso() ? ' (último dato)' : '');
    const ls = linSel ? LS.filter((l) => l.linea === linSel) : LS;
    const xh = (kwh: number | null, h: number | null): string => (kwh != null && kwh > 0 && h != null && h > 0 ? fk(kwh / h) : '—');
    /* Tamaño que cabe en `ancho` px: monoespaciada ≈ 0,6 em por letra, proporcional ≈ 0,52 em */
    const fit = (t: string, max: number, ancho: number, mono = false): string => Math.min(max, ancho / (t.length * (mono ? 0.6 : 0.52))).toFixed(1);
    const MONO = 'font-family:var(--m)';
    const W = 1500, RH = E.rh ?? 124, H = LS.length * RH + 14;
    const kL = LS.map(kLinea);
    const totAll = suma(LS.map(kLineaTodos));
    /* Correa de tramos (boceto): hasta TR_MAX por línea, ordenados por código; ocupa x 948–1492 */
    const TR_MAX = Math.min(40, Math.max(20, ...LS.map((l) => (ITEMS.get('TRAMO') ?? []).filter((x) => x.linea === l.linea).length)));
    const paso = (1492 - 948) / TR_MAX, tw = paso - 5.2;
    const trX = (t: number) => 948 + (t - 1) * paso;
    /* Grosor por equipos marcados (no por kWh: los tramos no tienen kWh): CERO 1, TRAMO y OTRO 0,25; base = todos los equipos de las líneas con algún CERO */
    const pesoEq = (k: TipoEq): number => (k === 'CERO' ? 1 : 1 / 3);
    const conCero = new Set<number>([...(ITEMS.get('CERO') ?? []).map((x) => x.linea), ...R.flujo.ceros.map((c) => c.linea)].filter((x): x is number => x != null));
    const pesoLinea = (n: number, soloMarcados: boolean): number =>
      TIPOS_EQ.reduce((a, [k]) => a + (ITEMS.get(k) ?? []).filter((x) => x.linea === n && (!soloMarcados || enOn(k, x.id))).length * pesoEq(k), 0);
    const tot = suma(ls.map(kLinea));
    const dias = hP != null ? (Math.abs(hP / 24 - Math.round(hP / 24)) < 0.05 ? String(Math.round(hP / 24)) : fx(hP / 24, 1)) : null;
    let s = `<svg class="sheet" viewBox="0 0 ${W} ${H}" role="img" data-fit="energia" aria-label="Flujo de energía">`;
    const my = H / 2;
    const G = '#8FA6A3';
    const l3 = `${linSel ? 'Línea ' + linSel : 'Todas'}${dias ? ' · total en ' + dias + ' días' : ''}`, l4 = `desde ${P.desde} hasta ${hasta}`;
    s += `<path d="M205 ${my}H245" stroke="#FF8A4C" class="powl" style="stroke-width:6;stroke-dasharray:8 7"/>`;
    s += `<rect x="15" y="${my - 58}" width="190" height="116" class="hb"/><text x="110" y="${my - 32}" text-anchor="middle" font-size="17" fill="#DCE6E2">Consumo total</text><text x="110" y="${my - 2}" text-anchor="middle" style="${MONO}" font-size="${fit(fk(tot) + ' kWh', 23, 170, true)}" fill="#F2C94C">${fk(tot)} kWh</text><text x="110" y="${my + 23}" text-anchor="middle" font-size="${fit(l3, 13.5, 172)}" fill="${G}">${esc(l3)}</text><text x="110" y="${my + 43}" text-anchor="middle" font-size="${fit(l4, 13.5, 172)}" fill="${G}">${esc(l4)}</text>`;
    s += `<rect x="245" y="${my - 84}" width="250" height="168" class="hb" style="stroke:#F2C94C"/><text x="370" y="${my - 56}" text-anchor="middle" font-size="18" fill="#DCE6E2">Consumo de equipos</text>`;
    if (linSel) {
      /* Por tipo con equipos marcados en la línea: cuántos consumieron y su total; debajo, kWh por hora encendido */
      const filas = TIPOS_EQ.map(([k, , sg, pl2]) => ({ k, sg, pl2, its: (ITEMS.get(k) ?? []).filter((x) => enLin(x, linSel) && enOn(k, x.id)) })).filter((f) => f.its.length > 0);
      const tres = filas.length >= 3, sp = tres ? 44 : 54, y0 = my - (tres ? 28 : 17);
      filas.forEach((f, q) => {
        const y = y0 + q * sp, kt = suma(f.its.map((x) => ap(x, linSel))), nc = f.its.filter((x) => (ap(x, linSel) ?? 0) > 0).length;
        const con = f.its.filter((x) => ap(x, linSel) != null && (hr(x, linSel) ?? 0) > 0), hs = suma(con.map((x) => hr(x, linSel))), kh = suma(con.map((x) => ap(x, linSel)));
        const vt = kt != null && kt > 0 ? fk(kt) + ' kWh' : '—';
        s += `<text x="260" y="${y}" font-size="16.5" fill="#DCE6E2">${nc} ${nc === 1 ? f.sg : f.pl2}</text><text x="481" y="${y}" text-anchor="end" style="${MONO}" font-size="${fit(vt, 18, 130, true)}" fill="${kt != null && kt > 0 ? '#F2C94C' : '#506468'}">${vt}</text>`;
        if (hs != null && hs > 0 && kh != null) s += `<text x="481" y="${y + 19}" text-anchor="end" font-size="13.5" fill="${G}"><title>Promedio por equipo mientras está encendido</title>cada uno: ${fk(kh / hs)} kWh por hora</text>`;
      });
    } else {
      LS.forEach((L, i) => {
        const k = kL[i], y = my - 30 + i * 19, v = k != null && k > 0 ? fk(k) + ' kWh' : 'sin consumo';
        s += `<text x="260" y="${y}" font-size="14.5" fill="#DCE6E2">Línea ${L.linea}</text><text x="481" y="${y}" text-anchor="end" style="${MONO}" font-size="14.5" fill="${k != null && k > 0 ? '#F2C94C' : '#506468'}">${v}</text>`;
      });
    }
    LS.forEach((L, i) => {
      const n = L.linea, cy = 7 + RH * i + RH / 2 - 8, k = kL[i], a = k != null && k > 0;
      const enUso = (!R.soloLinea || R.soloLinea === n) && (!lsel || lsel === n);
      const col = a ? LCOLV[n] : '#3D4E54', pc = k != null && totAll != null && totAll > 0 ? (k / totAll) * 100 : null;
      const pm = conCero.has(n) ? pesoLinea(n, true) : 0, cable = pm > 0, pl = pesoLinea(n, false), wd = 3.1 + 1.8 * (pl > 0 ? pm / pl : 0); // 14/12: grosor por lo marcado de la propia línea; no engorda al ver una sola línea o un lote
      const kT = kLineaTodos(L), op = (kT != null && kT > 0 && k != null ? 0.4 + 0.6 * Math.min(1, k / kT) : 0.4).toFixed(2);
      const p = `M495 ${my}C555 ${my} 545 ${cy} 605 ${cy}`;
      s += `<g opacity="${enUso ? 1 : 0.3}" data-fila="${n}"><path d="${p}" stroke="#7A4A2A" stroke-width="${wd.toFixed(1)}" fill="none" opacity="0.4"/>${cable ? `<path d="${p}" class="powl" style="stroke-width:${wd.toFixed(1)};opacity:${op}"/>` : ''}`;
      /* Caja de la línea: clic = elegir la línea (total); la flecha ▾ abre la lista de lotes (EnergiaC3 atiende [data-lflecha]) */
      const lotL = E.modo === 'lote' && E.loteSel != null ? (E.lotes.find((l) => l.loteId === E.loteSel) ?? R.lotes.find((l) => l.loteId === E.loteSel)) : undefined;
      const delLote = lotL != null && lotL.linea === n;
      // Sin lote elegido (opción A, 14/12): se nombra el lote que corría al empezar el período, pero las cifras siguen siendo del mes
      const delMesL = delLote ? [] : E.lotes.filter((l) => l.linea === n).sort((a, b) => (a.desde ?? '').localeCompare(b.desde ?? ''));
      const primero = delMesL[0];
      const nomFull = delLote ? `${lotL.codigo} · ${lotL.producto} ${lotL.formato}` : primero ? `${primero.codigo} · ${primero.producto} ${primero.formato}${delMesL.length > 1 ? ` · y ${delMesL.length - 1} más` : ''}` : 'Sin lotes';
      const fs = Math.max(12, Math.min(17, 190 / (nomFull.length * 0.55))), maxCh = Math.floor(190 / (fs * 0.55));
      const nomVer = nomFull.length > maxCh ? nomFull.slice(0, Math.max(1, maxCh - 1)) + '…' : nomFull;
      const cual = k !== kT ? 'promedio de lo marcado' : delLote ? 'promedio del lote' : 'promedio de la línea';
      const xv = xh(k, hP);
      const marca = xv === '—' ? '—' : `${xv} kWh ${cual}`;
      const tit = delLote ? nomFull : primero ? `Todos (${completo ? 'mes completo' : mesTxt}) · lotes: ${delMesL.map((l) => `${l.codigo} · ${l.producto} ${l.formato}`).join(' | ')}` : `Todos (${completo ? 'mes completo' : mesTxt})`;
      s += `<g data-lcaja="${n}" role="button" tabindex="0" aria-label="Línea ${n}: ${esc(delLote ? nomFull : 'Todos')}" style="cursor:pointer"><title>${esc(tit)}</title><rect x="605" y="${cy - 31}" width="235" height="62" class="hb" ${lsel === n ? 'style="stroke:#2BE0F0;stroke-width:3"' : ''}/><text x="617" y="${cy - 12}" style="${MONO}" font-weight="700" font-size="14" fill="${col}">L${n}</text><text class="enMarca" x="645" y="${cy - 12}" font-size="${fit(marca, 11.5, 188)}" fill="#B4C7C3">${esc(marca)}</text><text class="enNomL" x="617" y="${cy + 17}" font-size="${fs.toFixed(1)}" font-weight="600" fill="#F0F6F4">${esc(nomVer)}</text><g data-lflecha="${n}" role="button" tabindex="0" aria-haspopup="true" aria-label="Línea ${n}: abrir lista de lotes" style="cursor:pointer"><title>Lotes de la línea ${n}</title><rect x="808" y="${cy - 2}" width="30" height="31" fill="transparent"/><text class="enFl" x="823" y="${cy + 19}" text-anchor="middle" font-size="17" fill="#2BE0F0">▾</text></g></g>`;
      s += `<text x="852" y="${cy + 8}" style="${MONO}" font-size="21" font-weight="700" fill="${a ? '#F2C94C' : '#506468'}">${pc != null ? fx(pc, 1) + ' %' : '—'}</text>`;
      if (enOn('TRAMO') && (conCero.has(n) || cerosDeLinea(R, n).length > 0)) {
        (ITEMS.get('TRAMO') ?? []).filter((x) => enLin(x, n)).sort((u, v) => u.id.localeCompare(v.id)).slice(0, TR_MAX).forEach((x, t) => {
          const on = enOn('TRAMO', x.id);
          const kt = ap(x, n), xt = xh(kt, hr(x, n)), tip = (kt == null ? `${x.id} · tramo · sin lecturas (su inversor aún no se captura)` : `${x.id} · tramo · ${fk(kt)} kWh`) + (xt === '—' ? '' : `\n${xt} kWh por hora encendido`);
          s += `<g class="ene-tr" data-tramo="${esc(x.id)}" style="cursor:help"><title>${esc(tip)}</title><rect x="${trX(t + 1).toFixed(1)}" y="${cy + 17}" width="${tw.toFixed(1)}" height="26" fill="transparent"/><rect x="${trX(t + 1).toFixed(1)}" y="${cy + 23}" width="${tw.toFixed(1)}" height="14" rx="3" fill="${on ? 'rgba(242,201,76,.18)' : 'none'}" stroke="${on ? '#F2C94C' : '#3D4E54'}" stroke-width="1"/></g>`;
        });
      }
      cerosDeLinea(R, n).forEach((c: EnergiaCero, j: number) => {
        const x = 970 + j * 55, y = cy - 8, kc = c.kwh, gira = L.activa && c.enMarcha, fc = kc != null && kc > 0 ? '#F2C94C' : '#35505A', marcado = enOn('CERO', c.cero);
        const tip = `${c.cero}${conM(c.cero)} · ${fk(kc)} kWh${xh(kc, c.horas) === '—' ? '' : '\n' + xh(kc, c.horas) + ' kWh por hora encendido'}\ndesde ${P.desde} hasta ${hasta}${gira ? '\nahora: en marcha' : '\nahora: detenido'}`;
        s += `<g class="ene-ven" data-cero="${esc(c.cero)}" data-linea="${n}" role="button" tabindex="0" aria-label="${esc(c.cero)}" style="cursor:pointer" opacity="${marcado ? 1 : 0.25}"><title>${esc(tip)}</title>${enFan(x, y, gira && marcado, fc, 17 / 11)}${conM(c.cero) ? `<text x="${x}" y="${y + 30}" text-anchor="middle" font-size="9" fill="#2BE0F0">${conM(c.cero).trim()}</text>` : ''}${c0 && c0 === c.cero ? `<circle cx="${x}" cy="${y}" r="22" fill="none" stroke="#2BE0F0" stroke-width="2.5"/>` : ''}</g>`;
      });
      s += '</g>';
    });
    s += '</svg>';
    const html = `<div class="engrid"><div class="marco" style="padding:6px 4px;margin:0">${s}</div></div>`;
    return { cajas: [], html, panelEq: panelEquipos(linSel) };
  }

  /* Precio por producto × formato × calidad (preciosCalidadPlano) con los PreciosProducto reales */
  function preciosCalidadPlano(): string {
    const orden: Record<string, number> = { PRIMERA: 0, SEGUNDA: 1 };
    const grupos = new Map<string, PrecioProducto[]>();
    R.precios.productos.slice(0, 300).forEach((p) => {
      const k = `${p.producto}\u0000${p.formato}`;
      grupos.set(k, [...(grupos.get(k) ?? []), p]);
    });
    const fil: string[] = [];
    Array.from(grupos.values()).slice(0, 60).forEach((g) => {
      g.sort((a, b) => (orden[a.calidad] ?? 9) - (orden[b.calidad] ?? 9)).slice(0, 8).forEach((p, i, arr) => {
        const b = p.copM2;
        fil.push(`<tr>${i === 0 ? `<td class="f" rowspan="${arr.length}"><b>${esc(p.producto)}</b> ${esc(p.formato)}</td>` : ''}<td>${esc(p.calidad)}${p.esEstimado ? ' · estimado' : ''}</td><td class="r">${b == null ? '<input class="inp" type="number" value="" placeholder="sin precio · por definir" style="width:150px" disabled>' : `<input class="inp" type="number" value="${b}" disabled>`}</td><td class="r" style="color:var(--mute)">${b == null ? '—' : fx(Math.round(b * 1.19))}</td><td><input class="inp" type="date" value="${esc(p.desde)}" disabled></td><td><input class="inp" type="date" value="${esc(p.hasta ?? '')}" disabled></td></tr>`);
      });
    });
    const cuerpo = fil.length ? fil.join('') : '<tr><td class="f" colspan="6" style="color:var(--mute)">Sin precios por producto registrados en la base</td></tr>';
    return `<section class="plano"><div class="plt"><span>Precio por producto × formato × calidad · sin IVA · IVA 19 %</span><span>PreciosProducto · IVA_PCT</span></div>
  <table class="tabla pr"><thead><tr><th>Producto · formato</th><th>Calidad</th><th class="r">$/m² sin IVA</th><th class="r">Con IVA 19 %</th><th>Vigente desde</th><th>hasta</th></tr></thead><tbody>${cuerpo}</tbody></table>
  <div class="row" style="margin-top:8px">${btnPend('Guardar vigencias', 'btn pri')}<span class="nota" style="margin:0">Editables cuando exista la ruta de escritura; el IVA (19 %) es un parámetro, no un precio.</span></div></section>`;
  }

  function precios(): string {
    const W = 1500, x0 = 230, x1 = W - 30, d = (m: number) => x0 + (m / 6) * (x1 - x0);
    const tarifas = R.precios.tarifas.slice(0, MAX_SEGS);
    const vig = tarifas[0] ?? null;
    const lsel = E.linea ?? LS.find((l) => l.activa)?.linea ?? 1;
    const op = filaOport(R, lsel);
    // Series: kWh y, por producto y formato, la calidad PRIMERA (o la primera que haya)
    type Seg = [number, number, string, boolean];
    const series: [string, Seg[]][] = [['Valor del kWh (COP)', tarifas.map((t): Seg => [posMes(t.desde, 0), posMes(t.hasta, 6), `${t.copKwh == null ? '—' : fx(t.copKwh)} · ${t.esEstimado ? 'estimado' : t.fuente ?? 'confirmado'}`, t.esEstimado])]];
    const porProd = new Map<string, PrecioProducto[]>();
    R.precios.productos.slice(0, 300).forEach((p) => { const k = `${p.producto} ${p.formato}`; porProd.set(k, [...(porProd.get(k) ?? []), p]); });
    Array.from(porProd.entries()).slice(0, MAX_SERIES - 1).forEach(([k, ps]) => {
      const cal = ps.some((p) => p.calidad === 'PRIMERA') ? 'PRIMERA' : ps[0].calidad;
      series.push([`m² venta · ${k}`, ps.filter((p) => p.calidad === cal).slice(0, MAX_SEGS).map((p): Seg => [posMes(p.desde, 0), posMes(p.hasta, 6), `${p.copM2 == null ? '—' : fx(p.copM2)} · ${p.esEstimado ? 'estimado' : 'lista'}`, p.esEstimado])]);
    });
    const hay = series.some(([, sg]) => sg.length);
    let s = `<svg class="sheet" viewBox="0 0 ${W} ${series.length * 46 + 40}" role="img" aria-label="Precios con vigencia">`;
    MESES_CORTOS.forEach((m, i) => { s += `<text x="${d(i) + 4}" y="16" class="lblm">${m}</text><path d="M${d(i)} 22V${series.length * 46 + 26}" stroke="#1F3038"/>`; });
    series.forEach(([n, segs], i) => {
      const y = 30 + i * 46;
      s += `<text x="10" y="${y + 20}" font-size="12" fill="#DCE6E2">${esc(n)}</text>`;
      segs.forEach(([a, b, t, e], k) => { s += `<path d="M${d(a)} ${y + 24 - k * 8}H${d(b)}" stroke="${e ? '#F6B83C' : '#5FE29A'}" stroke-width="3" ${e ? 'stroke-dasharray="8 5"' : ''}/><circle cx="${d(a)}" cy="${y + 24 - k * 8}" r="4" fill="#0A1013" stroke="#DCE6E2"/><text x="${d(a) + 8}" y="${y + 16 - k * 8}" class="lblm" fill="#DCE6E2">${esc(t)}</text>`; });
    });
    s += '</svg>';
    const lis = tarifas.length
      ? tarifas.map((t) => `<li><span>kWh · ${peso(t.copKwh)} · ${esc(t.desde)} → ${esc(t.hasta ?? '—')}</span><span class="v">${t.esEstimado ? 'estimado' : esc(t.fuente ?? 'confirmado')}</span></li>`).join('')
      : '<li><span>Sin tarifas registradas en la base</span><span></span></li>';
    return `<div><div class="pl"><div class="plt"><span>Precios editables con vigencia</span><span>PreciosProducto · TarifasEnergia</span></div>
      <div class="frm"><label>Precio de venta por m²</label><div class="row"><span>$</span><input class="inp" type="number" value="${op?.copM2 ?? ''}" style="width:130px;text-align:right" disabled></div>
      <label>Vigente desde · hasta</label><div class="row"><span style="visibility:hidden">$</span><input class="inp" type="date" value="" style="width:130px" disabled><input class="inp" type="date" value="" style="width:130px" disabled></div>
      <label>Valor del kWh</label><div class="row"><span>$</span><input class="inp" type="number" value="${vig?.copKwh ?? R.tarifaVigente ?? ''}" style="width:130px;text-align:right" disabled></div>
      <label>Vigente desde · hasta</label><div class="row"><span style="visibility:hidden">$</span><input class="inp" type="date" value="${esc(vig?.desde ?? '')}" style="width:130px" disabled><input class="inp" type="date" value="${esc(vig?.hasta ?? '')}" style="width:130px" disabled></div></div>
      <div class="row" style="margin-top:10px">${btnPend('Guardar vigencia', 'btn pri')}<span class="nota" style="margin:0">Nunca se borra: cada cambio abre una vigencia nueva y se aplica hacia atrás cuando llega el dato.</span></div>
      <div class="tt">Vigencias registradas</div><ul class="pk">${lis}</ul></div></div>
    ${preciosCalidadPlano()}${hay ? `<div class="marco" style="padding:10px;margin-top:16px"><span class="mt">Precios con vigencia · estimado punteado, confirmado sólido</span>${s}</div>` : ''}`;
  }

  function medidores(): { cajas: CajaEnergia[]; html: string } {
    const ms = R.medidores.slice(0, 64), meses = mesesMedidores(ms);
    const ult = meses[meses.length - 1] ?? null;
    const lec = (m: (typeof ms)[number], mes: string) => m.lecturas.find((l) => l.mes === mes)?.kwh ?? null;
    const cerosKwh = (n: number | null) => suma(R.flujo.ceros.filter((c) => n == null || c.linea === n).map((c) => c.kwh));
    const planta = ms.find((m) => m.ambito === 'PLANTA') ?? null;
    const kPlanta = planta && ult ? lec(planta, ult) : null;
    const cob = (c: number | null, base: number | null) => (R.modo === 'mes' && c != null && base != null && base > 0 ? `${fx((c / base) * 100, 1)} %` : '—');
    const nLin = ms.filter((m) => m.ambito === 'LINEA').length, nPl = ms.filter((m) => m.ambito === 'PLANTA').length;
    const fila = (m: (typeof ms)[number]) => {
      const c = m.ambito === 'PLANTA' ? cerosKwh(null) : m.linea != null ? cerosKwh(m.linea) : null;
      return `<tr><td>${esc(m.codigo)}</td><td class="f">${esc(m.nombre)}</td><td>${esc(m.ambito)}</td>${meses.map((mes) => `<td class="r">${fx(lec(m, mes))}</td>`).join('')}<td class="r">${fx(c)}</td><td class="r">${ult ? cob(c, lec(m, ult)) : '—'}</td></tr>`;
    };
    const cuerpo = ms.length ? ms.map(fila).join('') : `<tr><td class="f" colspan="${4 + meses.length}" style="color:var(--mute)">Sin contadores registrados en la base</td></tr>`;
    const cajas: CajaEnergia[] = [
      { t: 'Contadores', b: ms.length ? String(ms.length) : '—', i: ms.length ? `${nLin} de línea + ${nPl} de planta` : 'sin registros' },
      { t: `Planta · ${ult ? etiquetaMes(ult).toLowerCase() : '—'}`, b: fx(kPlanta), i: 'kWh del contador' },
      { t: 'Cobertura de los CEROS', b: cob(cerosKwh(null), kPlanta), i: 'de la planta' },
    ];
    const html = `<section class="plano plin">
    <div class="plt"><span>Contadores y lecturas mensuales (kWh)</span><span>MedidoresEnergia · LecturasMedidorEnergia</span></div>
    <div class="lista" style="padding:4px 8px;overflow:auto"><table class="tabla"><thead><tr><th>Código</th><th>Nombre</th><th>Ámbito</th>${meses.map((m) => `<th class="r">${esc(etiquetaMes(m))}</th>`).join('')}<th class="r">CEROS (${ult ? esc(etiquetaMes(ult)).toLowerCase() + '.' : '—'})</th><th class="r">Cobertura</th></tr></thead><tbody>${cuerpo}</tbody></table></div>
    <p class="nota">Cada mes suma las lecturas semanales del contador; la semana que cruza de mes se reparte por días. Cobertura = kWh de los inversores de los CEROS ÷ kWh del contador. Las líneas apagadas por programa también consumen (correas, hornos): por eso la cobertura es baja.</p>
    <div class="row" style="margin-top:8px">${btnPend('+ Lectura del mes')}${btnPend('Contadores → Tablas')}<span class="nota" style="margin:0">Alta y edición de contadores en Administración › Tablas › Energía.</span></div></section>`;
    return { cajas, html };
  }

  function informe(): string {
    const sp = '<span style="color:var(--dim)">sin precio</span>';
    const fil = LS.map((L) => ({ L, f: filaInforme(R, L.linea) }));
    return `<section class="plano"><div class="plt"><span>Informe mensual de costos · ${esc(mesTxt)}</span><span>ResumenMensual* · TarifasEnergia · CostosUnitarios · PreciosRepuesto</span></div>
    <div class="lista" style="padding:4px 8px;overflow:auto"><table class="tabla"><thead><tr><th>Línea</th><th class="r">kWh</th><th class="r">Energía ($)</th><th class="r">Horas técnico</th><th class="r">Mano de obra ($)</th><th class="r">Repuestos (und)</th><th class="r">Repuestos ($)</th><th class="r">Costo de oportunidad ($)</th></tr></thead><tbody>
    ${fil.map(({ L, f }) => `<tr><td style="color:${L.activa ? LCOLV[L.linea] : 'var(--mute)'}">L${L.linea}</td><td class="r">${fk(f?.kwh)}</td><td class="r">${peso(f?.energiaCop)}</td><td class="r">${fx(f?.horasTecnico)}</td><td class="r">${f?.manoObraCop == null ? sp : peso(f.manoObraCop)}</td><td class="r">${fx(f?.repuestosUnd)}</td><td class="r">${f?.repuestosCop == null ? sp : peso(f.repuestosCop)}</td><td class="r">${peso(f?.oportunidadCop)}</td></tr>`).join('')}</tbody></table></div>
    <div class="row" style="margin-top:8px"><span class="nota" style="margin:0">Mano de obra y repuestos quedan «sin precio» hasta llenar CostosUnitarios y PreciosRepuesto (vacías a propósito).</span>${btnPend('Exportar PDF', 'btn', 'style="margin-left:auto"')}</div></section>`;
  }

  function oportunidad(): string {
    const filas = LS.map((L) => ({ L, f: filaOport(R, L.linea) }));
    const cops = filas.map(({ f }) => f?.cop ?? 0);
    const tot = suma(filas.map(({ f }) => f?.cop)), mx = Math.max(0, ...cops);
    let h = '<div class="cap" style="border-color:var(--dat);background:rgba(43,224,240,.06);margin:0 0 12px;white-space:nowrap;overflow:hidden"><p style="overflow:hidden;text-overflow:ellipsis"><b style="color:var(--dat)">Cómo se calcula:</b> min parados × piezas/min × m²/pieza = m² no producidos × precio de venta vigente ($/m²) = $</p></div>';
    h += '<div class="lista" style="padding:4px 8px"><table class="tabla tlin"><thead><tr><th>Línea</th><th>Lote · producto</th><th class="r">Min parados</th><th class="r">× piezas/min</th><th class="r">× m²/pieza (formato)</th><th class="r">= m² no producidos</th><th class="r">× precio de venta vigente</th><th class="r">= costo de oportunidad</th></tr></thead><tbody>' +
      filas.map(({ L, f }) => (L.activa ? `<tr><td style="color:${LCOLV[L.linea]}">L${L.linea}</td><td class="f">${f?.lote ? esc(f.lote) : '—'}</td><td class="r">${fx(f?.minParados)}</td><td class="r">${fx(f?.piezasMin, 1)}</td><td class="r">${f?.areaM2 == null ? '—' : `${fx(f.areaM2, 3)}${f.formato ? ` (${esc(f.formato)})` : ''}`}</td><td class="r">${f?.m2Perdidos == null ? '—' : `${fx(f.m2Perdidos)} m²`}</td><td class="r">${f?.copM2 == null ? '—' : `$ ${fx(f.copM2)}/m²`}</td><td class="r" style="color:var(--err)">${peso(f?.cop)}</td></tr>`
        : `<tr><td style="color:#5B6B70">L${L.linea}</td><td class="f" colspan="7" style="color:var(--mute)">Apagada por programa</td></tr>`)).join('') +
      `<tr><td></td><td class="f"><b>Total ${esc(mesTxt)}</b></td><td class="r">${fx(suma(filas.map(({ f }) => f?.minParados)))}</td><td colspan="2"></td><td class="r">${(() => { const m2 = suma(filas.map(({ f }) => f?.m2Perdidos)); return m2 == null ? '—' : `${fx(m2)} m²`; })()}</td><td></td><td class="r" style="color:var(--err)"><b>${peso(tot)}</b></td></tr></tbody></table></div>`;
    h += `<div class="marco" style="padding:10px;margin-top:16px"><span class="mt">${esc(mesTxt)} · por línea (estimado)</span><svg class="sheet" viewBox="0 0 1500 ${filas.length * 46 + 10}" role="img" aria-label="Costo de oportunidad por línea">`;
    filas.forEach(({ L, f }, i) => {
      const y = 10 + i * 46;
      h += `<text x="10" y="${y + 22}" font-family="Consolas,monospace" font-size="16" font-weight="700" fill="${L.activa ? LCOLV[L.linea] : '#3D4E54'}">L${L.linea}</text>`;
      if (!L.activa) { h += `<text x="80" y="${y + 21}" class="lbl">APAGADA POR PROGRAMA</text>`; return; }
      if (f?.cop == null || !(mx > 0)) { h += `<text x="80" y="${y + 21}" class="lblm">—</text>`; return; }
      const w = (f.cop / mx) * 760;
      h += `<text x="80" y="${y + 21}" class="lblm">${fx(f.minParados)} min × ${fx(f.piezasMin, 1)} × ${fx(f.areaM2, 3)} = ${fx(f.m2Perdidos)} m² × $ ${fx(f.copM2)}</text><rect x="520" y="${y + 6}" width="${w.toFixed(1)}" height="22" fill="rgba(255,84,104,.25)" stroke="#FF5468"/><text x="${(528 + w).toFixed(1)}" y="${y + 22}" font-family="Consolas,monospace" font-size="12" fill="#DCE6E2">${peso(f.cop)}</text>`;
    });
    return h + '</svg></div>' + informe();
  }

  function armar(): { cajas: CajaEnergia[]; cuerpo: string; panelEq?: string } {
    const carga = E.cargando ? '<p class="nota">Cargando…</p>' : '';
    if (E.sub === 'precios') return { cajas: [], cuerpo: carga + (R.verCostos ? precios() : candado()) };
    if (E.sub === 'oport') return { cajas: [], cuerpo: carga + (R.verCostos ? oportunidad() : candado()) };
    const r = E.sub === 'medidores' ? { ...medidores(), panelEq: undefined } : cuerpoFlujo();
    return { cajas: r.cajas, cuerpo: carga + r.html, panelEq: r.panelEq };
  }

  return armar();
}
