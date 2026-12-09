import { useEffect, useRef, useState } from 'react';
import type { SeriesRespuesta } from '../../contracts/series';
import type { BackendState } from '../dashboard/useBackend';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import type { DashEstado } from './dashEstado';
import { DVAR, dDM, fx } from './dashComun';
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

function Trazo({ s, rango, det, w, h }: { s: SeriesRespuesta; rango: { desde: string; hasta: string }; det: boolean; w: number; h: number }) {
  const def = DVAR.find((x) => x.id === s.variable)!;
  const top = 16, bot = h - 22, V = Math.max(200, w - 46);
  const t0 = new Date(inicioDiaUtc(rango.desde)).getTime(), t1 = new Date(finExclusivoUtc(rango.hasta)).getTime(), span = Math.max(1, t1 - t0);
  const W = det ? Math.min(24000, Math.max(V, Math.ceil(span / (s.paso_min * 60_000)) * (PX_DETALLE[s.paso_min] ?? 4))) : V;
  const X = (t: number) => ((t - t0) / span) * W;
  const pts = s.puntos.map((p) => ({ t: new Date(p.t).getTime(), v: p.v })).filter((p) => Number.isFinite(p.v));
  const ref = s.nominal ?? (s.variable === 'rssi' ? s.umbral_min : s.umbral_max);
  const vals = [...pts.map((p) => p.v), ...(ref !== null ? [ref] : []), ...(s.umbral_max !== null ? [s.umbral_max] : []), ...(s.umbral_min !== null ? [s.umbral_min] : [])];
  let lo = vals.length ? Math.min(...vals) : 0, hi = vals.length ? Math.max(...vals) : 1;
  const pd = (hi - lo) * 0.1 || 1;
  lo -= pd; hi += pd;
  const T = ticks(lo, hi, Math.max(3, Math.min(6, Math.round((bot - top) / 45))));
  const dec = T.st < 0.1 ? 2 : T.st < 1 ? 1 : 0;
  const Y = (v: number) => top + ((hi - v) / (hi - lo)) * (bot - top);
  const gap = s.paso_min * 60_000 * 2.5;
  let path = '';
  pts.forEach((p, i) => { path += i === 0 || p.t - pts[i - 1].t > gap ? `M${f1(X(p.t))} ${f1(Y(p.v))}l.1 0` : `L${f1(X(p.t))} ${f1(Y(p.v))}`; });
  // Episodios: puntos seguidos más allá de la línea de referencia (≥ para corriente…, ≤ para RSSI); un punto rojo en el pico
  const fuera = (v: number) => (ref === null ? false : s.variable === 'rssi' ? v <= ref : v >= ref);
  const epis: { t: number; v: number }[] = [];
  let cur: { t: number; v: number } | null = null;
  pts.forEach((p, i) => {
    if (!fuera(p.v)) { cur = null; return; }
    const seguido = i > 0 && p.t - pts[i - 1].t <= s.paso_min * 60_000 * 1.5;
    if (cur && seguido) { if (s.variable === 'rssi' ? p.v < cur.v : p.v > cur.v) { cur.t = p.t; cur.v = p.v; } } else { cur = { t: p.t, v: p.v }; epis.push(cur); }
  });
  let lx = -999;
  const rotulos = det ? [...epis].sort((a, b) => (s.variable === 'rssi' ? a.v - b.v : b.v - a.v)).slice(0, 50).sort((a, b) => a.t - b.t).filter((e) => { if (X(e.t) - lx < 100) return false; lx = X(e.t); return true; }) : [];
  const dias: { x: number; txt: string }[] = [];
  const pxDia = (86_400_000 / span) * W, cada = Math.max(1, Math.ceil((det ? 64 : 48) / pxDia));
  for (let t = t0 + 86_400_000, k = 1; t < t1; t += 86_400_000, k++) if (k % cada === 0) dias.push({ x: X(t), txt: dDM(t) });
  const rdec = ref !== null && ref % 1 ? (Math.abs(ref) < 2 ? 2 : 1) : 0;
  return (
    <>
      <svg width="46" height={h} className={styles.dbya}>
        <text x="4" y="10" className={styles.dbu}>{def.u}</text>
        {T.out.map((t) => (ref !== null && Math.abs(t - ref) < T.st * 0.4 ? null : <text key={t} x="40" y={f1(Y(t) + 3.5)} textAnchor="end">{fx(t, dec)}</text>))}
        {ref !== null && <><rect x="2" y={f1(Y(ref) - 7)} width="41" height="14" rx="2" className={styles.dbnr} /><text x="40" y={f1(Y(ref) + 3.5)} textAnchor="end" className={styles.dbnt}>{fx(ref, rdec)}</text></>}
      </svg>
      <div className={styles.dbsc} data-scroll="">
        <svg width={W} height={h} className={styles.dbplot} data-detalle={det ? 'si' : undefined} role="img" aria-label={`Tendencia de ${s.nombre} de ${s.cero}`}>
          {T.out.map((t) => <path key={t} d={`M0 ${f1(Y(t))}H${W}`} className={styles.dbgl} />)}
          <path d={`M0 ${bot}H${W}`} className={styles.dbax} />
          {s.eventos.map((e, i) => {
            const a = new Date(e.instante).getTime(), b = e.fin ? new Date(e.fin).getTime() : a;
            const x = X(Math.min(Math.max(a, t0), t1)), wd = Math.max(1, X(Math.min(Math.max(b, t0), t1)) - x);
            const col = e.tipo === 'REARME' ? '#5FE29A' : e.tipo === 'ALARMA' ? '#F6B83C' : '#FF5468';
            return <rect key={i} x={f1(x)} y={top} width={f1(wd)} height={bot - top} fill={col} fillOpacity=".17" data-evento={e.tipo}><title>{`${e.tipo} · ${dDM(a)} ${horaColombia(e.instante)}`}</title></rect>;
          })}
          {dias.map((x) => <text key={x.txt} x={f1(x.x)} y={h - 6} textAnchor="middle" className={styles.dbdx}>{x.txt}</text>)}
          {ref !== null && <path d={`M0 ${f1(Y(ref))}H${W}`} className={styles.dbnom} />}
          {s.umbral_max !== null && s.umbral_max !== ref && <path d={`M0 ${f1(Y(s.umbral_max))}H${W}`} className={styles.dbnom} strokeOpacity=".5" />}
          {s.umbral_min !== null && s.umbral_min !== ref && <path d={`M0 ${f1(Y(s.umbral_min))}H${W}`} className={styles.dbnom} strokeOpacity=".5" />}
          {path && <path d={path} className={styles.dbln} />}
          {epis.map((e) => <circle key={e.t} cx={f1(X(e.t))} cy={f1(Y(e.v))} r="3.4" className={styles.dbepi}><title>{`${fx(e.v, dec)} ${def.u} · ${dDM(e.t)} ${horaColombia(new Date(e.t))}`}</title></circle>)}
          {rotulos.map((e) => <text key={`r${e.t}`} x={f1(X(e.t))} y={f1(Math.max(top + 9, Y(e.v) - 8))} textAnchor="middle" className={styles.dbep}>{`${fx(e.v, dec)} ${def.u} · ${dDM(e.t)} ${horaColombia(new Date(e.t))}`}</text>)}
        </svg>
      </div>
    </>
  );
}

export function DashTendencia({ cero, estado, d, rango }: { cero: string | null; estado: BackendState<SeriesRespuesta>; d: DashEstado; rango: { desde: string; hasta: string } }) {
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
  const tomaAct = s ? s.toma ?? s.tomas[0]?.numero ?? null : null;
  const tl = s && s.tomas.length ? `T${tomaAct ?? s.tomas[0].numero} · ${s.tomas.find((t) => t.numero === tomaAct)?.inversor_serie ?? ''}` : '';
  const nota = !cero ? '' : s ? s.aviso ?? (s.puntos.length ? '' : `Sin lecturas de ${def.n.toLowerCase()} para ${s.cero} en el período.`) : '';
  const nominal = s?.nominal ?? null;
  useEffect(() => {
    const sc = caja.current?.querySelector<HTMLElement>('[data-scroll]');
    if (sc) sc.scrollLeft = det ? sc.scrollWidth : 0;
  }, [det, s]);
  const nEp = s ? s.eventos.filter((e) => e.tipo !== 'REARME').length : 0;
  return (
    <div className={`${styles.pl} ${styles.dbcard} ${styles.dbtrc}`}>
      <div className={styles.dbh}>
        <b><span className={styles.dbtit}>Tendencia — {def.n}</span>{tl && <small> · {tl}</small>}</b>
        {s && s.tomas.length > 1 && d.variable !== 'rssi' && (
          <div className={styles.seg} role="group" aria-label="Toma">
            {s.tomas.map((t) => (
              <button key={t.numero} type="button" className={tomaAct === t.numero ? styles.on : ''} title={`Inversor ${t.inversor_serie}`} onClick={() => d.setToma(t.numero)}>
                T{t.numero}{t.funcion ? ` · ${t.funcion.toLowerCase()}` : ''}
              </button>
            ))}
          </div>
        )}
        <div className={styles.seg} role="group" aria-label="Modo de la tendencia">
          {([['resumen', 'Resumen'], ['detalle', 'Detalle']] as const).map(([k, n]) => (
            <button key={k} type="button" className={d.modo === k ? styles.on : ''} aria-pressed={d.modo === k} title={k === 'detalle' ? `Escala fija, con desplazamiento; últimos ${DIAS_DETALLE} días del período` : 'Todo el período en el ancho de la tarjeta'} onClick={() => d.setModo(k)}>{n}</button>
          ))}
        </div>
      </div>
      <div className={styles.dbtr} ref={caja}>
        {!cero ? <><svg width="46" height={dim.h} className={styles.dbya}><text x="4" y="10" className={styles.dbu}>{def.u}</text></svg><div className={styles.dbav}><span>Elige un CERO en el árbol</span></div></>
          : s ? <Trazo s={s} rango={rango} det={det} w={dim.w} h={dim.h - (det ? 9 : 0)} />
          : estado.status === 'error' ? <div className={styles.err} role="alert">{estado.message}{estado.reintentar && <BotonReintentar onClick={estado.reintentar} />}</div>
          : <p className={styles.nota}>Cargando…</p>}
        {nota && <div className={styles.dbnota}>{nota}</div>}
      </div>
      <div className={styles.dbtley}>
        {s ? (
          <>
            <span><i className={styles.ln} style={{ background: 'var(--dat)' }} />{s.agregacion === 'min' ? 'Mínimo' : 'Máximo'}</span>
            {nominal !== null && <span><i className={`${styles.ln} ${styles.dash}`} />Nominal {fx(nominal, nominal % 1 ? 1 : 0)} {def.u}</span>}
            {nEp > 0 && <span><i className={styles.pt} />{nEp} evento{nEp > 1 ? 's' : ''}</span>}
            {det && <span>Detalle: {rango.desde.split('-').reverse().join('/')} → {rango.hasta.split('-').reverse().join('/')} · {s.paso_min} min por punto</span>}
          </>
        ) : <><span><i className={styles.ln} style={{ background: 'var(--dat)' }} />Máximo</span><span><i className={`${styles.ln} ${styles.dash}`} />Nominal</span></>}
      </div>
    </div>
  );
}
