/*
 * Reproducción fiel de la pestaña «06 · ENERGÍA Y COSTOS» del boceto C3 (boceto_C3_trabajo.html, líneas 1860–1995):
 * candado, enFan, vistaEnergia, precios (+ preciosCalidadPlano), medidoresEnergia, informeCostosPlano y costoOportunidad.
 * Mismas cadenas HTML/SVG; solo cambian los datos (contrato src/contracts/energia.ts). Lo que falta es «—».
 * Las 3 cajas y las subpestañas van a la franja (las dibuja EnergiaC3 por portal): aquí se devuelven aparte del cuerpo.
 * Menú «Agregar equipos» (enPanel): CEROS de flujo.ceros o de R.equipos; tramos y otros solo si R.equipos los trae.
 * Todo bucle de dibujo tiene tope (6 líneas, MAX_VENT ventiladores, MAX_SERIES, MAX_SEGS).
 */
import type { EnergiaCero, LoteOpcion, PrecioProducto, RespuestaEnergiaC3 } from '../../../contracts/energia';
import { OFFSET_COLOMBIA_MS } from '../../../shared/hora/horaColombia';
import {
  LCOLV, MAX_SEGS, MAX_SERIES, MESES_CORTOS, cerosDeLinea, diaMes, etiquetaMes, filaInforme, filaOport, lineasDe, mesesMedidores, nombreMes, posMes, suma,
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
  /** Menú «Agregar equipos» desplegado */
  menu?: boolean;
}

/** Caja informativa de la franja */
export interface CajaEnergia { t: string; b: string; i?: string; color?: string }

type TipoEq = 'CERO' | 'TRAMO' | 'OTRO';
interface ItemEq { id: string; n: string; linea: number | null; kwh: number | null }
/** Campo opcional del contrato (lo añade el backend): se lee sin depender de que el tipo ya exista */
interface EquipoResp { tipo: TipoEq; codigo: string; nombre: string; linea: number | null; kwh: number | null }
const TIPOS_EQ: [TipoEq, string][] = [['CERO', 'CEROS'], ['TRAMO', 'Tramos de correa'], ['OTRO', 'Otros equipos']];
const VACIO: ReadonlySet<string> = new Set();

const TIP_PEND = 'Pendiente: sin ruta en el backend';
const btnPend = (txt: string, cls = 'btn', extra = ''): string => `<button type="button" class="${cls}" disabled title="${TIP_PEND}" ${extra}>${txt}</button>`;

export function candado(): string {
  return '<div class="marco" style="padding:30px;text-align:center;color:var(--mute)">🔒 Tu rol no ve pesos. Los hechos —kWh, horas, m²— están en las otras vistas. Los pesos solo con el permiso VER_COSTOS.</div>';
}

export function enFan(x: number, y: number, on: boolean, col: string): string {
  const hoja = (a: number) => `<path d="M0 0C-2.5 -3 -2 -8 0 -9C2 -8 2.5 -3 0 0Z" fill="${col}" transform="rotate(${a})"/>`;
  return `<circle cx="${x}" cy="${y}" r="11" fill="#0F1C22" stroke="${col}" stroke-width="1.2" opacity=".9"/><g transform="translate(${x} ${y})"><g class="fan${on ? ' on' : ''}">${hoja(0)}${hoja(120)}${hoja(240)}<circle r="2" fill="#0A1013" stroke="${col}"/></g></g>`;
}

export function crearEnergia(R: RespuestaEnergiaC3, E: EstadoEnergia) {
  const LS = lineasDe(R);
  const mesTxt = nombreMes(R.desde);

  /** Texto del período: mes → «Diciembre 2026»; lote → «Lote … · producto formato» */
  function periodo() {
    const lote = R.modo === 'lote' ? R.lotes.find((l) => l.loteId === R.loteId) ?? E.lotes.find((l) => l.loteId === R.loteId) ?? null : null;
    const tit = lote ? `Lote ${lote.codigo} · ${lote.producto} ${lote.formato}` : mesTxt;
    return { tit, desde: diaMes(R.desde), hasta: diaMes(R.hasta) };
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
    const de = equipos.filter((q) => q.tipo === tipo).slice(0, 400).map((q): ItemEq => ({ id: q.codigo, n: q.nombre || q.codigo, linea: q.linea ?? null, kwh: q.kwh ?? null }));
    if (tipo === 'CERO' && !de.length) return R.flujo.ceros.slice(0, 400).map((c): ItemEq => ({ id: c.cero, n: c.cero, linea: c.linea, kwh: c.kwh }));
    return de;
  };
  const ITEMS = new Map<TipoEq, ItemEq[]>(TIPOS_EQ.map(([k]) => [k, itemsDe(k)]));
  const enOn = (k: TipoEq, id?: string): boolean => !off.has('t:' + k) && (id == null || !off.has(`${k}:${id}`));
  /** kWh de una línea con lo marcado (enLinea); sin nada desmarcado, el valor de la respuesta */
  const kLinea = (L: { linea: number; kwh: number | null }): number | null =>
    off.size === 0 ? L.kwh : suma(TIPOS_EQ.flatMap(([k]) => (ITEMS.get(k) ?? []).filter((x) => x.linea === L.linea && enOn(k, x.id)).map((x) => x.kwh)));
  /** kWh de una línea con TODOS los equipos (marcados o no): base del % y del grosor del cable (boceto: pc = k / totAll) */
  const kLineaTodos = (L: { linea: number; kwh: number | null }): number | null =>
    off.size === 0 ? L.kwh : suma(TIPOS_EQ.flatMap(([k]) => (ITEMS.get(k) ?? []).filter((x) => x.linea === L.linea).map((x) => x.kwh)));

  /* Menú «Agregar equipos» dentro del marco del dibujo; respeta la línea elegida */
  function panelEquipos(lsel: number | null): string {
    let tot = 0;
    const abiertos = E.abiertos ?? VACIO;
    const filas = TIPOS_EQ.map(([k, nom]) => {
      const its = (ITEMS.get(k) ?? []).filter((x) => !lsel || x.linea === lsel), on = enOn(k), ab = abiertos.has(k);
      const kT = suma(its.filter((x) => enOn(k, x.id)).map((x) => x.kwh));
      if (on && kT != null) tot += kT;
      return `<div class="entipo"><label><input type="checkbox" data-etipo="${k}" ${on ? 'checked' : ''}> ${esc(nom)} <small>${its.length}</small></label><b>${kT == null ? '—' : fk(kT) + ' kWh'}</b><button type="button" class="enx" data-eopen="${k}" aria-label="Ver uno por uno" title="Ver uno por uno" aria-expanded="${ab}">${ab ? '▾' : '▸'}</button></div>` +
        (ab ? `<div class="enits">${its.map((x) => `<label class="${on ? '' : 'off'}"><input type="checkbox" data-eeq="${k}:${esc(x.id)}" ${enOn(k, x.id) ? 'checked' : ''} ${on ? '' : 'disabled'}> ${esc(x.n)}<b>${x.kwh == null ? '—' : fk(x.kwh)}</b></label>`).join('')}</div>` : '');
    }).join('');
    const sop = '<div class="entipo" title="Aún no hay soportes en el modelo de datos"><label style="opacity:.45;cursor:default"><input type="checkbox" disabled title="Aún no hay soportes en el modelo de datos"> Soportes <small>0</small></label><b>sin dato</b></div>';
    const abierto = !!E.menu;
    return `<div class="enmenu${abierto ? ' on' : ''}"><button type="button" class="btn" data-emenu="1" aria-expanded="${abierto}">Agregar equipos ${abierto ? '▴' : '▾'}</button>${abierto ? `<div class="enpanel">${filas}${sop}<div class="entot"><span>Total marcado</span><b>${fk(tot)} kWh</b></div></div>` : ''}</div>`;
  }

  function cuerpoFlujo(): { cajas: CajaEnergia[]; html: string } {
    const P = periodo(), lsel = E.linea, c0 = E.cero;
    const hasta = P.hasta + (enCurso() ? ' (hoy)' : '');
    const ls = lsel ? LS.filter((l) => l.linea === lsel) : LS;
    const W = 1500, RH = 78.5, H = LS.length * RH + 60;
    const kL = LS.map(kLinea);
    const totAll = suma(LS.map(kLineaTodos));
    /* Correa de tramos (boceto): hasta TR_MAX por línea, ordenados por código */
    const TR_MAX = Math.min(40, Math.max(20, ...LS.map((l) => (ITEMS.get('TRAMO') ?? []).filter((x) => x.linea === l.linea).length)));
    const trX = (t: number) => 820 + (t - 1) * ((W - 40 - 820) / TR_MAX);
    const tw = (W - 40 - 820) / TR_MAX - 6;
    /* Grosor por equipos marcados (no por kWh: los tramos no tienen kWh): CERO 1, TRAMO y OTRO 0,25; base = todos los equipos de las líneas con algún CERO */
    const pesoEq = (k: TipoEq): number => (k === 'CERO' ? 1 : 1 / 3);
    const conCero = new Set<number>([...(ITEMS.get('CERO') ?? []).map((x) => x.linea), ...R.flujo.ceros.map((c) => c.linea)].filter((x): x is number => x != null));
    const pesoLinea = (n: number, soloMarcados: boolean): number =>
      TIPOS_EQ.reduce((a, [k]) => a + (ITEMS.get(k) ?? []).filter((x) => x.linea === n && (!soloMarcados || enOn(k, x.id))).length * pesoEq(k), 0);
    const pesoTotal = LS.filter((l) => conCero.has(l.linea)).reduce((a, l) => a + pesoLinea(l.linea, false), 0);
    const tot = off.size === 0 ? (lsel ? suma(ls.map((l) => l.kwh)) : (R.flujo.totalKwh ?? totAll)) : suma(ls.map(kLinea));
    let s = `<svg class="sheet" viewBox="0 0 ${W} ${H}" role="img" data-fit="energia" aria-label="Flujo de energía">`;
    const my = H / 2 - 20;
    s += `<rect x="20" y="${my - 35}" width="140" height="70" class="hb"/><text x="90" y="${my - 7}" text-anchor="middle" font-size="12" fill="#DCE6E2">Red del operador</text><text x="90" y="${my + 11}" text-anchor="middle" class="lblm">13,2 kV</text>`;
    s += `<path d="M160 ${my}H230" stroke="#FF8A4C" stroke-width="10" class="powl"/>`;
    s += `<rect x="230" y="${my - 50}" width="170" height="100" class="hb" style="stroke:#F2C94C"/><text x="315" y="${my - 22}" text-anchor="middle" font-size="12.5" fill="#DCE6E2">Consumo de equipos</text><text x="315" y="${my + 2}" text-anchor="middle" font-family="Consolas,monospace" font-size="17" fill="#F2C94C">${fk(tot)} kWh</text><text x="315" y="${my + 20}" text-anchor="middle" class="lblm">desde ${esc(P.desde)} hasta ${esc(hasta)}</text><text x="315" y="${my + 36}" text-anchor="middle" class="lblm">${lsel ? 'Línea ' + lsel + ' · ' : ''}equipos marcados</text>`;
    LS.forEach((L, i) => {
      const n = L.linea, y = 30 + i * RH, cy = y + 22, k = kL[i], a = k != null && k > 0;
      const enUso = (!R.soloLinea || R.soloLinea === n) && (!lsel || lsel === n);
      const col = a ? LCOLV[n] : '#3D4E54', pc = off.size === 0 ? L.pct : (k != null && totAll != null && totAll > 0 ? (k / totAll) * 100 : null);
      const pm = conCero.has(n) ? pesoLinea(n, true) : 0, cable = pm > 0, pw = pesoTotal > 0 ? (pm / pesoTotal) * 100 : 0, wd = 3.1 + pw * 0.072;
      const kT = kLineaTodos(L), op = (kT != null && kT > 0 && k != null ? 0.4 + 0.6 * Math.min(1, k / kT) : 0.4).toFixed(2);
      const p = `M400 ${my}C460 ${my} 460 ${cy} 520 ${cy}`;
      s += `<g opacity="${enUso ? 1 : 0.3}" data-fila="${n}"><path d="${p}" stroke="#7A4A2A" stroke-width="${wd.toFixed(1)}" fill="none" opacity="0.4"/>${cable ? `<path d="${p}" class="powl" style="stroke-width:${wd.toFixed(1)};opacity:${op}"/>` : ''}`;
      s += `<rect x="520" y="${y + 4}" width="190" height="36" class="hb" ${lsel === n ? 'style="stroke:#2BE0F0;stroke-width:2.5"' : ''}/><text x="532" y="${y + 27}" font-family="Consolas,monospace" font-weight="700" font-size="14" fill="${col}">L${n}</text><text x="698" y="${y + 27}" text-anchor="end" font-family="Consolas,monospace" font-size="12" fill="#DCE6E2">${k != null ? fk(k) + ' kWh' : '—'}</text>`;
      s += `<text x="724" y="${y + 28}" font-family="Consolas,monospace" font-size="16" font-weight="700" fill="${a ? '#F2C94C' : '#506468'}">${pc != null ? fx(pc, 1) + ' %' : '—'}</text>`;
      s += `<path d="M800 ${cy + 26}H820" stroke="${a ? '#F2C94C' : '#3A4A50'}" stroke-width="3" opacity="${a ? 0.85 : 0.6}"/>`;
      if (a) s += `<text x="${(800 + W - 20) / 2}" y="${cy - 8}" text-anchor="middle" font-family="Consolas,monospace" font-size="24" font-weight="700" fill="#F2C94C" opacity=".13" pointer-events="none">${fk(k)} kWh · L${n}</text>`;
      if (enOn('TRAMO') && (conCero.has(n) || cerosDeLinea(R, n).length > 0)) {
        (ITEMS.get('TRAMO') ?? []).filter((x) => x.linea === n).sort((u, v) => u.id.localeCompare(v.id)).slice(0, TR_MAX).forEach((x, t) => {
          const on = enOn('TRAMO', x.id);
          const tip = x.kwh == null ? `${x.id} · tramo · sin lecturas (su inversor aún no se captura)` : `${x.id} · tramo · ${fk(x.kwh)} kWh`;
          s += `<g class="ene-tr" data-tramo="${esc(x.id)}" style="cursor:help"><title>${esc(tip)}</title><rect x="${trX(t + 1).toFixed(1)}" y="${cy + 16}" width="${tw.toFixed(1)}" height="20" fill="transparent"/><rect x="${trX(t + 1).toFixed(1)}" y="${cy + 21}" width="${tw.toFixed(1)}" height="10" rx="2" fill="${on ? 'rgba(242,201,76,.18)' : 'none'}" stroke="${on ? '#F2C94C' : '#3D4E54'}" stroke-width="1"/></g>`;
        });
      }
      cerosDeLinea(R, n).forEach((c: EnergiaCero, j: number) => {
        const x = 839 + j * 64, kc = c.kwh, gira = L.activa && c.enMarcha, fc = kc != null && kc > 0 ? '#F2C94C' : '#35505A', marcado = enOn('CERO', c.cero);
        const tip = `${c.cero} · ${fk(kc)} kWh\ndesde ${P.desde} hasta ${hasta}${gira ? '\nahora: en marcha' : '\nahora: detenido'}`;
        s += `<g class="ene-ven" data-cero="${esc(c.cero)}" data-linea="${n}" role="button" tabindex="0" aria-label="${esc(c.cero)}" style="cursor:pointer" opacity="${marcado ? 1 : 0.25}"><title>${esc(tip)}</title>${enFan(x, cy, gira && marcado, fc)}${c0 && c0 === c.cero ? `<circle cx="${x}" cy="${cy}" r="15" fill="none" stroke="#2BE0F0" stroke-width="2.5"/>` : ''}</g>`;
      });
      s += '</g>';
    });
    s += `<text x="800" y="${H - 8}" class="lbl">CADA VENTILADOR ES UN CERO · LA CORREA DE ABAJO SON LOS TRAMOS · PASA EL MOUSE PARA VER SU KWH Y EL PERIODO</text></svg>`;
    const sel = E.modo === 'lote'
      ? `<select class="sel" data-enlote="1" aria-label="Lote o producto">${E.lotes.slice(0, 200).map((l) => `<option value="${l.loteId}" ${l.loteId === E.loteSel ? 'selected' : ''}>${esc(l.codigo)} · ${esc(l.producto)} ${esc(l.formato)} · ${l.hasta ? 'terminó ' + diaMes(l.hasta) : 'en curso'}</option>`).join('')}</select>`
      : `<select class="sel" aria-label="Mes" disabled><option>${esc(P.tit)}</option></select>`;
    const conConsumo = ls.filter((l) => { const k = kLinea(l); return k != null && k > 0; }).length;
    const cajas: CajaEnergia[] = [
      { t: 'Consumo de equipos', b: fk(tot), i: `kWh · ${lsel ? 'Línea ' + lsel : 'todas las líneas'} · ${P.desde}–${hasta}` },
      { t: 'Líneas que consumen', b: String(conConsumo), i: `de ${ls.length}` },
      { t: 'Valor del kWh vigente', b: R.verCostos ? peso(R.tarifaVigente) : '🔒' },
    ];
    const html = `<div class="enbar"><span class="enseg" title="${E.modo === 'lote' ? 'Solo los equipos de la línea del lote, desde que empezó hasta hoy o hasta que terminó.' : 'Cuánto gastó cada equipo en el mes, aunque la línea haya tenido varios lotes.'}"><button type="button" class="${E.modo !== 'lote' ? 'on' : ''}" data-enmodo="mes">Por mes</button><button type="button" class="${E.modo === 'lote' ? 'on' : ''}" data-enmodo="lote">Por lote / producto</button></span>${sel}</div>
    <div class="engrid"><div class="marco" style="padding:10px;margin:0">${panelEquipos(lsel)}${s}<div class="enpie">Flujo de energía · ${esc(P.tit)} · red → consumo de equipos → línea → equipos</div></div></div>`;
    return { cajas, html };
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
    <p class="nota">Cobertura = kWh de los inversores de los CEROS ÷ kWh del contador. Las líneas apagadas por programa también consumen (correas, hornos): por eso la cobertura es baja.</p>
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

  function armar(): { cajas: CajaEnergia[]; cuerpo: string } {
    const carga = E.cargando ? '<p class="nota">Cargando…</p>' : '';
    if (E.sub === 'precios') return { cajas: [], cuerpo: carga + (R.verCostos ? precios() : candado()) };
    if (E.sub === 'oport') return { cajas: [], cuerpo: carga + (R.verCostos ? oportunidad() : candado()) };
    const r = E.sub === 'medidores' ? medidores() : cuerpoFlujo();
    return { cajas: r.cajas, cuerpo: carga + r.html };
  }

  return armar();
}
