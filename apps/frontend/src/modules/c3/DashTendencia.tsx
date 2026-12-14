import { useEffect, useMemo, useRef, useState } from 'react';
import type { ResumenRespuesta, SeriesRespuesta } from '../../contracts/series';
import type { BackendState } from '../dashboard/useBackend';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import type { DashEstado } from './dashEstado';
import { DVAR, dDM, dDMA, fx } from './dashComun';
import { finExclusivoUtc, horaColombia, inicioDiaUtc } from './dash.service';
import styles from './dash.module.css';

function ticks(lo: number, hi: number, n: number) {
  const st0 = (hi - lo) / n, p = Math.pow(10, Math.floor(Math.log10(st0))), st = [1, 2, 2.5, 5, 10].map((k) => k * p).find((k) => k >= st0 - 1e-12) ?? st0;
  const out: number[] = [];
  for (let x = Math.ceil(lo / st) * st; x <= hi + 1e-9; x += st) out.push(+x.toFixed(6));
  return { st, out };
}
const f1 = (n: number) => Math.round(n * 10) / 10;

/** Píxeles por punto en Detalle según el paso que devuelve el backend (5 min → 2 px, 15 min → 3 px, 1 h o más → 4 px) */
export const PX_DETALLE: Record<number, number> = { 5: 2, 15: 3, 60: 4, 240: 4 };
/** Detalle pide solo los últimos 14 días del período: hasta ahí el backend devuelve puntos de 5 o 15 min */
export const DIAS_DETALLE = 14;

type Bloque = ResumenRespuesta['bloques'][number];
const DIA = 86_400_000;

/** Puntos válidos, línea de referencia y episodios (puntos seguidos más allá de la línea; un punto rojo en su pico) */
function calcular(s: SeriesRespuesta) {
  const rssi = s.variable === 'rssi';
  const pts = s.puntos.map((p) => ({ t: new Date(p.t).getTime(), v: p.v })).filter((p) => Number.isFinite(p.v));
  const ref = s.nominal ?? (rssi ? s.umbral_min : s.umbral_max);
  const fuera = (v: number) => (ref === null ? false : rssi ? v <= ref : v >= ref);
  const epis: { i: number; v: number }[] = [];
  let cur: { i: number; v: number } | null = null;
  pts.forEach((p, i) => {
    if (!fuera(p.v)) { cur = null; return; }
    const seguido = i > 0 && p.t - pts[i - 1].t <= s.paso_min * 60_000 * 1.5;
    if (cur && seguido) { if (rssi ? p.v < cur.v : p.v > cur.v) { cur.i = i; cur.v = p.v; } } else { cur = { i, v: p.v }; epis.push(cur); }
  });
  return { pts, ref, epis };
}

function Trazo({ s, rango, det, w, h, bloques }: { s: SeriesRespuesta; rango: { desde: string; hasta: string }; det: boolean; w: number; h: number; bloques: Bloque[] }) {
  const def = DVAR.find((x) => x.id === s.variable)!;
  const nodo = s.variable === 'rssi';
  const top = 16, bot = h - 22, V = Math.max(200, w - 46);
  const t0 = new Date(inicioDiaUtc(rango.desde)).getTime(), t1 = new Date(finExclusivoUtc(rango.hasta)).getTime(), span = Math.max(1, t1 - t0);
  const W = det ? Math.min(24000, Math.max(V, Math.ceil(span / (s.paso_min * 60_000)) * (PX_DETALLE[s.paso_min] ?? 4))) : V;
  const { pts, ref, epis } = calcular(s);
  // Detalle: eje en tiempo real. Resumen: eje comprimido a las horas con lectura (cada punto el mismo ancho)
  const X = (t: number) => ((t - t0) / span) * W;
  const px = pts.map((p, i) => (det ? X(p.t) : ((i + 0.5) / pts.length) * W));
  const vals = [...pts.map((p) => p.v), ...(ref !== null ? [ref] : [])];
  let lo = vals.length ? Math.min(...vals) : 0, hi = vals.length ? Math.max(...vals) : 1;
  const pd = (hi - lo) * 0.1 || 1;
  lo -= pd; hi += pd;
  const T = ticks(lo, hi, Math.max(3, Math.min(6, Math.round((bot - top) / 45))));
  const dec = T.st < 0.1 ? 2 : T.st < 1 ? 1 : 0;
  const Y = (v: number) => top + ((hi - v) / (hi - lo)) * (bot - top);
  const gap = s.paso_min * 60_000 * 2.5;
  let path = '';
  pts.forEach((p, i) => { const br = i === 0 || (det && p.t - pts[i - 1].t > gap); path += br ? `M${f1(px[i])} ${f1(Y(p.v))}l.1 0` : `L${f1(px[i])} ${f1(Y(p.v))}`; });
  let lx = -999;
  const rotulos = det ? [...epis].sort((a, b) => (nodo ? a.v - b.v : b.v - a.v)).slice(0, 50).sort((a, b) => px[a.i] - px[b.i]).filter((e) => { if (px[e.i] - lx < 100) return false; lx = px[e.i]; return true; }) : [];
  const rdec = ref !== null && ref % 1 ? (Math.abs(ref) < 2 ? 2 : 1) : 0;
  const eti = (t: number) => `${dDM(t)} ${horaColombia(new Date(t))}`;
  // Resumen: una marca por cambio de día, separadas al menos 48 px
  const marcas: { x: number; txt: string }[] = [];
  if (!det) {
    let last = -99, dia: string | null = null;
    pts.forEach((p, i) => {
      const dk = dDM(p.t);
      if (dk === dia) return;
      dia = dk;
      if (px[i] - last < 48 || px[i] > W - 16) return;
      last = px[i];
      marcas.push({ x: px[i], txt: dk });
    });
  }
  // Detalle: líneas verticales de día y etiqueta cada tantos días para que quepan
  const dias: { x: number; txt: string | null }[] = [];
  if (det) {
    const pxDia = (DIA / span) * W, cada = Math.max(1, Math.ceil(64 / pxDia));
    for (let t = t0 + DIA, k = 0; t < t1; t += DIA, k++) if (pxDia >= 6 || k % cada === 0) dias.push({ x: X(t), txt: k % cada === 0 ? dDM(t) : null });
  }
  const bandas = det ? bloques.map((x, i) => ({ x, i, a: Math.max(new Date(x.inicio).getTime(), t0), b: Math.min(new Date(x.fin).getTime(), t1) })).filter((q) => q.b > q.a) : [];
  return (
    <>
      <svg width="46" height={h} className={styles.dbya}>
        <text x="4" y="10" className={styles.dbu}>{def.u}</text>
        {T.out.map((t) => (ref !== null && Math.abs(t - ref) < T.st * 0.4 ? null : <text key={t} x="40" y={f1(Y(t) + 3.5)} textAnchor="end">{fx(t, dec)}</text>))}
        {ref !== null && <><rect x="2" y={f1(Y(ref) - 7)} width="41" height="14" rx="2" className={styles.dbnr} /><text x="40" y={f1(Y(ref) + 3.5)} textAnchor="end" className={styles.dbnt}>{fx(ref, rdec)}</text></>}
      </svg>
      <div className={styles.dbsc} data-scroll="">
        <svg width={W} height={h} className={styles.dbplot} data-detalle={det ? 'si' : undefined} role="img" aria-label={`Tendencia de ${s.nombre} de ${s.cero}`}>
          {det && <defs><pattern id="dbhatchT" width="10" height="10" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><line x1="0" y1="0" x2="0" y2="10" stroke="#3A4A50" strokeWidth="2" /></pattern></defs>}
          {T.out.map((t) => <path key={t} d={`M0 ${f1(Y(t))}H${W}`} className={styles.dbgl} />)}
          <path d={`M0 ${bot}H${W}`} className={styles.dbax} />
          {bandas.map(({ x, i, a, b }) => {
            const x0 = X(a), wd = Math.max(1, X(b) - x0);
            if (x.estado === 'EVENTO') return <rect key={i} x={f1(x0)} y={top} width={f1(wd)} height={bot - top} fill="rgba(255,84,104,.17)"><title>Evento</title></rect>;
            if (x.estado === 'MANTENIMIENTO') {
              return (
                <g key={i}>
                  <rect x={f1(x0)} y={top} width={f1(wd)} height={bot - top} fill="rgba(255,138,76,.14)"><title>Mantenimiento</title></rect>
                  <path d={`M${f1(x0)} ${bot}h${f1(wd)}`} stroke="#FF8A4C" strokeWidth="3" />
                  {wd >= 14 && <text transform={`translate(${f1(x0 + wd / 2 + 3)} ${bot - 6}) rotate(-90)`} className={styles.dbmt}>Mantenimiento</text>}
                </g>
              );
            }
            if (x.estado === 'APAGADO' && !nodo) return <path key={i} d={`M${f1(x0)} ${bot - 2}h${f1(wd)}`} className={styles.dbapg} />;
            return null;
          })}
          {dias.map((q, k) => <path key={`l${k}`} d={`M${f1(q.x)} ${top}V${bot + 4}`} className={styles.dbgl} />)}
          {dias.map((q) => q.txt && <text key={`d${q.txt}`} x={f1(q.x + 3)} y={h - 6} className={styles.dbdx}>{q.txt}</text>)}
          {marcas.map((q) => <g key={q.txt}><path d={`M${f1(q.x)} ${bot}v4`} className={styles.dbax} /><text x={f1(Math.max(16, q.x))} y={h - 6} textAnchor="middle" className={styles.dbdx}>{q.txt}</text></g>)}
          {ref !== null && <path d={`M0 ${f1(Y(ref))}H${W}`} className={styles.dbnom} />}
          {path && <path d={path} className={styles.dbln} />}
          {epis.map((e) => <circle key={e.i} cx={f1(px[e.i])} cy={f1(Y(e.v))} r="3.4" className={styles.dbepi}><title>{`${fx(e.v, dec)} ${def.u} · ${dDMA(pts[e.i].t)} ${horaColombia(new Date(pts[e.i].t))}`}</title></circle>)}
          {rotulos.map((e) => <text key={`r${e.i}`} x={f1(px[e.i])} y={f1(Math.max(top + 9, Y(e.v) - 8))} textAnchor="middle" className={styles.dbep}>{`${fx(e.v, dec)} ${def.u} · ${eti(pts[e.i].t)}`}</text>)}
        </svg>
      </div>
    </>
  );
}

export function DashTendencia({ cero, estado, d, rango, bloques = [] }: { cero: string | null; estado: BackendState<SeriesRespuesta>; d: DashEstado; rango: { desde: string; hasta: string }; bloques?: Bloque[] }) {
  const caja = useRef<HTMLDivElement>(null);
  const [dim, setDim] = useState({ w: 600, h: 150 });
  useEffect(() => {
    const medir = () => { const e = caja.current; if (e && e.clientWidth > 0) setDim({ w: e.clientWidth, h: Math.max(110, e.clientHeight) }); };
    medir();
    window.addEventListener('resize', medir);
    return () => window.removeEventListener('resize', medir);
  }, []);
  const det = d.modo === 'detalle';
  const def = DVAR.find((x) => x.id === d.variable)!;
  const s = estado.status === 'data' ? estado.data : null;
  const tomaAct = s ? s.inversor_num ?? s.inversores[0]?.inversor_num ?? null : null;
  const nodoNum = s?.inversores.find((t) => t.caja_num !== null)?.caja_num ?? null;
  const tl = !s ? '' : d.variable === 'rssi' ? (nodoNum !== null ? `nodo ${nodoNum}` : 'sin nodo') : tomaAct === null ? 'sin toma' : `T${s.inversores.find((t) => t.inversor_num === tomaAct)?.posicion_en_caja ?? tomaAct} · GA500 ${s.inversores.find((t) => t.inversor_num === tomaAct)?.inversor_serie ?? ''}`;
  const nota = !cero ? '' : s ? s.aviso ?? (s.puntos.length ? '' : `Sin lecturas de ${def.n.toLowerCase()} para ${s.cero} en el período.`) : '';
  const calc = useMemo(() => (s ? calcular(s) : null), [s]);
  const ref = calc?.ref ?? null;
  const rdec = ref !== null && ref % 1 ? (Math.abs(ref) < 2 ? 2 : 1) : 0;
  const nodo = d.variable === 'rssi';
  useEffect(() => {
    const sc = caja.current?.querySelector<HTMLElement>('[data-scroll]');
    if (sc) sc.scrollLeft = det ? sc.scrollWidth : 0;
  }, [det, s]);
  const nEp = calc?.epis.length ?? 0;
  const intTxt = s ? (s.paso_min < 60 ? `${s.paso_min} min` : s.paso_min < 1440 ? `${Math.round(s.paso_min / 60)} h` : '1 día') : '';
  return (
    <div className={`${styles.pl} ${styles.dbcard}`}>
      <div className={styles.dbh}>
        <b><span className={styles.dbtit}>Tendencia — {def.n}</span>{tl && <small> · {tl}</small>}</b>
        {s && s.inversores.length > 1 && d.variable !== 'rssi' && (
          <div className={styles.seg} role="group" aria-label="Toma">
            {s.inversores.map((t) => (
              <button key={t.inversor_num} type="button" className={tomaAct === t.inversor_num ? styles.on : ''} title={`Inversor ${t.inversor_serie}`} onClick={() => d.setToma(t.inversor_num)}>
                T{t.posicion_en_caja}{t.funcion ? ` · ${t.funcion.toLowerCase()}` : ''}
              </button>
            ))}
          </div>
        )}
        <div className={styles.seg} role="group" aria-label="Modo de la tendencia">
          {([['resumen', 'Resumen'], ['detalle', 'Detalle']] as const).map(([k, n]) => (
            <button key={k} type="button" className={d.modo === k ? styles.on : ''} aria-pressed={d.modo === k} onClick={() => d.setModo(k)}>{n}</button>
          ))}
        </div>
      </div>
      <div className={styles.dbtr} ref={caja}>
        {!cero ? (
          <>
            <svg width="46" height={dim.h} className={styles.dbya}><text x="4" y="10" className={styles.dbu}>{def.u}</text></svg>
            <div className={styles.dbsc}>
              <svg width={Math.max(200, dim.w - 46)} height={dim.h} className={styles.dbplot}>
                {[0, 1, 2, 3, 4].map((k) => <path key={k} d={`M0 ${f1(16 + (k * (dim.h - 22 - 16)) / 4)}H${Math.max(200, dim.w - 46)}`} className={styles.dbgl} />)}
                <path d={`M0 ${dim.h - 22}H${Math.max(200, dim.w - 46)}`} className={styles.dbax} />
              </svg>
            </div>
            <div className={styles.dbav}><span>Elige un CERO en el árbol</span></div>
          </>)
          : s ? <Trazo s={s} rango={rango} det={det} w={dim.w} h={dim.h - (det ? 9 : 0)} bloques={bloques} />
          : estado.status === 'error' ? <div className={styles.err} role="alert">{estado.message}{estado.reintentar && <BotonReintentar onClick={estado.reintentar} />}</div>
          : <p className={styles.nota}>Cargando…</p>}
        {nota && <div className={styles.dbnota}>{nota}</div>}
      </div>
      <div className={styles.dbtley}>
        {s ? (
          <>
            <span title={`${intTxt} por punto${nodo ? '' : ', solo con el motor encendido'}`}><i className={styles.ln} style={{ background: 'var(--dat)' }} />{s.agregacion === 'min' ? 'Mínimo' : 'Máximo'}</span>
            <span title={nodo ? 'Señal débil (Red y nodos)' : 'UmbralesInversor'}><i className={`${styles.ln} ${styles.dash}`} />{nodo ? 'Señal débil' : 'Nominal'} {fx(ref, rdec)}{ref !== null ? ` ${def.u}` : ''}</span>
            {nEp > 0 && <span><i className={styles.pt} />{nEp} episodio{nEp > 1 ? 's' : ''}</span>}
          </>
        ) : <><span><i className={styles.ln} style={{ background: 'var(--dat)' }} />Máximo</span><span><i className={`${styles.ln} ${styles.dash}`} />Nominal</span></>}
      </div>
    </div>
  );
}
