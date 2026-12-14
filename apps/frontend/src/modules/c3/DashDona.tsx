import { useLayoutEffect, useRef } from 'react';
import type { Estado, ResumenRespuesta } from '../../contracts/series';
import type { DashEstado } from './dashEstado';
import { DCORTO, DEST, DORD, DUNI, dDMA, dDMH, enU, fx } from './dashComun';
import { useSeleccion } from './seleccion';
import styles from './dash.module.css';

type Ciclo = ResumenRespuesta['ciclos'][number];
const f2 = (n: number) => Math.round(n * 100) / 100;
const SIN_HORAS: Record<Estado, number> = { ENCENDIDO: 0, APAGADO: 0, EVENTO: 0, MANTENIMIENTO: 0 };

/** Dona de ciclos entre mantenimientos (SVG puro, medidas del DonutPanel / boceto C3) */
function Dona({ vistos, todos, cero, r, onCiclo }: { vistos: Ciclo[]; todos: Ciclo[]; cero: string | null; r: ResumenRespuesta | null; onCiclo: (i: number) => void }) {
  const n = vistos.length, paso = 360 / Math.max(n, 1), INI = 270, CX = 100, RO = 97, RI = 77, HUECO = 76, RI2 = 64, RO2 = 74, MIN_BASE = 0.3, MIN_EV = 1.2, MIN_MT = 1, UNION = 1.2, GAP = 1, R_MES = 56;
  const MESES = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];
  const f1 = (x: number) => x.toLocaleString('es-CO', { maximumFractionDigits: 1 });
  const pt = (r: number, a: number): [number, number] => { const q = (a * Math.PI) / 180; return [CX + r * Math.sin(q), CX - r * Math.cos(q)]; };
  const sec = (r1: number, r2: number, a0: number, a1: number) => {
    const b = Math.min(a1, a0 + 359.99), g = b - a0 > 180 ? 1 : 0;
    const [x0, y0] = pt(r2, a0), [x1, y1] = pt(r2, b), [x2, y2] = pt(r1, b), [x3, y3] = pt(r1, a0);
    return `M${f2(x0)} ${f2(y0)}A${r2} ${r2} 0 ${g} 1 ${f2(x1)} ${f2(y1)}L${f2(x2)} ${f2(y2)}A${r1} ${r1} 0 ${g} 0 ${f2(x3)} ${f2(y3)}Z`;
  };
  /** Fecha de corte junto a la marca de mantenimiento (boceto `fecha()`): girada para leerse a lo largo del radio */
  const fecha = (an: number, lado: number, txt: string, key: string) => {
    const [bx, by] = pt(42, an), [px, py] = pt(7, an + 90 * lado), x = bx + px - CX, y = by + py - CX;
    let giro = ((((an - 90) % 360) + 540) % 360) - 180;
    if (giro > 90) giro -= 180;
    if (giro <= -90) giro += 180;
    return <text key={key} x={f2(x)} y={f2(y)} textAnchor="middle" dominantBaseline="central" transform={`rotate(${f2(giro)} ${f2(x)} ${f2(y)})`} className={styles.dbdf}>{txt}</text>;
  };
  // Fechas del corte solo con un ciclo real a la vista: «fin anterior» si hay ciclo previo, «inicio» si no es el primero
  const idx = n === 1 ? todos.indexOf(vistos[0]) : -1;
  return (
    <svg viewBox="0 0 200 200" className={styles.dbdsvg} role="img" aria-label={cero ? `Ciclos entre mantenimientos de ${cero}` : 'Sin CERO elegido'}>
      {!n && <path d={sec(RI, RO, 0, 360)} className={styles.dbvac} />}
      {vistos.map((ci, k) => {
        const a0 = INI + k * paso, tot = DORD.reduce((x, e) => x + ci.horas[e], 0) || 1, mt = ci.horas.MANTENIMIENTO;
        const aM = mt > 0 ? Math.min(Math.max((mt / tot) * paso, 4), paso / 2) : 0;
        // Evento: mínimo 6° (si hay horas); el resto se reparte proporcional entre Encendido y Apagado
        const ev = ci.horas.EVENTO, otros = tot - mt - ev;
        const aE = ev > 0 ? (otros > 0 ? Math.min(Math.max((ev / tot) * paso, 6), (paso - aM) / 2) : paso - aM) : 0;
        let d = a0;
        const pcts = DORD.map((e) => `${DEST[e][0]} ${Math.round((ci.horas[e] / tot) * 100)} %`).join(', ');
        return (
          <g key={ci.numero} data-ciclo={n > 1 ? todos.indexOf(ci) : undefined} style={n > 1 ? { cursor: 'pointer' } : undefined} onClick={n > 1 ? () => onCiclo(todos.indexOf(ci)) : undefined}>
            <title>{`Ciclo ${ci.romano}: ${dDMA(ci.inicio)} → ${dDMA(ci.fin)}${ci.completo ? '' : ' (en curso)'} · ${pcts}`}</title>
            {DORD.filter((e) => ci.horas[e] > 0).map((e) => {
              const an = e === 'MANTENIMIENTO' ? aM : e === 'EVENTO' ? aE : (ci.horas[e] / (otros || 1)) * (paso - aM - aE);
              const p = <path key={e} d={sec(RI, RO, d, d + an)} fill={DEST[e][1]} />;
              d += an;
              return p;
            })}
          </g>
        );
      })}
      {cero && r?.linea_tiempo && n > 0 && (() => {
        const lt = r.linea_tiempo, tr = Date.parse(r.desde), cic = n === 1 && idx >= 0 ? vistos[0] : null;
        const T0 = Date.parse(cic ? cic.inicio : r.desde), T1 = Date.parse(cic ? cic.fin : r.hasta);
        if (!(T1 > T0)) return null;
        const m0 = (T0 - tr) / 60000, m1 = (T1 - tr) / 60000;
        const ang = (m: number) => INI + Math.min(Math.max((m - m0) / (m1 - m0), 0), 1) * 360;
        // Meses de Colombia (UTC−5): el mes empieza el día 1 a las 05:00 UTC
        const BOG = 5 * 3600000;
        const piezas: { t0: number; t1: number; y: number; mo: number }[] = [];
        for (let s = T0; s < T1;) {
          const q = new Date(s - BOG), e = Math.min(Date.UTC(q.getUTCFullYear(), q.getUTCMonth() + 1, 1) + BOG, T1);
          piezas.push({ t0: s, t1: e, y: q.getUTCFullYear(), mo: q.getUTCMonth() });
          s = e;
        }
        // Porción de cada mes: 1° menos a cada lado de un corte de mes (no en el inicio ni el fin del rango)
        const tramosMes = piezas.map((p, i) => {
          const a0 = ang((p.t0 - tr) / 60000), a1 = ang((p.t1 - tr) / 60000);
          return { p, i, lo: a0 + (i > 0 ? GAP : 0), hi: a1 - (i < piezas.length - 1 ? GAP : 0) };
        });
        const recorta = (r1: number, r2: number, a: number, b: number) => tramosMes.map((t) => {
          const x = Math.max(a, t.lo), y = Math.min(b, t.hi);
          return y > x ? sec(r1, r2, x, y) : '';
        }).join('');
        // Base: encendido/apagado proporcionales; tramos < 0,3° se funden con el vecino y un solo path por estado
        const segs: { e: Estado; a: number; b: number }[] = [];
        for (const [e, a, b] of lt) {
          if (b <= m0 || a >= m1) continue;
          const x0 = ang(a), x1 = ang(b), ult = segs[segs.length - 1];
          if (e === 'EVENTO' || e === 'MANTENIMIENTO') {
            if (ult) ult.b = Math.max(ult.b, x1); else segs.push({ e: 'APAGADO', a: x0, b: x1 });
          } else if (ult && (ult.e === e || x1 - x0 < MIN_BASE)) ult.b = Math.max(ult.b, x1);
          else if (x1 - x0 >= MIN_BASE || !ult) segs.push({ e, a: x0, b: x1 });
        }
        // Rayas: un evento que empieza a < 1,2° del final de la raya en curso se une a ella
        const agrupa = (e: Estado, minW: number) => {
          const out: { a0: number; a1: number; n: number; ta: number; tb: number; min: number }[] = [];
          for (const [x, a, b] of lt) {
            if (x !== e || b <= m0 || a >= m1) continue;
            const x0 = ang(a), x1 = ang(b), c = out[out.length - 1], dur = Math.min(b, m1) - Math.max(a, m0);
            if (c && x0 - c.a1 < UNION) { c.a1 = Math.max(c.a1, x1, x0 + minW); c.n++; c.tb = b; c.min += dur; }
            else out.push({ a0: x0, a1: Math.max(x1, x0 + minW), n: 1, ta: a, tb: b, min: dur });
          }
          return out;
        };
        const mitad = (RI2 + RO2) / 2;
        const rayas = [
          ...agrupa('EVENTO', MIN_EV).map((q) => ({ e: 'EVENTO' as Estado, r1: RI2, r2: mitad, q })),
          ...agrupa('MANTENIMIENTO', MIN_MT).map((q) => ({ e: 'MANTENIMIENTO' as Estado, r1: mitad, r2: RO2, q })),
        ];
        const tit = (e: Estado, q: (typeof rayas)[number]['q']) => {
          const rng = `${dDMH(tr + q.ta * 60000)} – ${dDMH(tr + q.tb * 60000)}`, nom = DEST[e][0];
          return q.n === 1 ? `${nom}: ${rng}` : `${q.n} ${e === 'EVENTO' ? 'eventos' : 'mantenimientos'}: ${rng} · ${Math.round(q.min)} min en ${nom.toLowerCase()}`;
        };
        return (
          <g data-aro="interno">
            <g pointerEvents="none">
              {(['ENCENDIDO', 'APAGADO'] as Estado[]).map((e) => {
                const d = segs.filter((q) => q.e === e).map((q) => recorta(RI2, RO2, q.a, q.b)).join('');
                return d ? <path key={e} d={d} fill={DEST[e][1]} /> : null;
              })}
            </g>
            {tramosMes.map(({ p, lo, hi }) => {
              const pm0 = (p.t0 - tr) / 60000, pm1 = (p.t1 - tr) / 60000;
              let nev = 0, hev = 0, hmt = 0;
              for (const [e, a, b] of lt) {
                const ov = Math.max(0, Math.min(b, pm1) - Math.max(a, pm0)) / 60;
                if (e === 'EVENTO') { hev += ov; if (a >= pm0 && a < pm1) nev++; } else if (e === 'MANTENIMIENTO') hmt += ov;
              }
              return (
                <path key={`${p.y}-${p.mo}`} d={sec(RI2, RO2, lo, hi)} fill="transparent" pointerEvents="auto" data-mes={`${p.y}-${String(p.mo + 1).padStart(2, '0')}`}>
                  <title>{`${MESES[p.mo]} ${p.y} · ${nev} evento${nev === 1 ? '' : 's'} · ${f1(hev)} h en evento · ${f1(hmt)} h mantenimiento`}</title>
                </path>
              );
            })}
            {rayas.map(({ e, r1, r2, q }, i) => {
              const d = recorta(r1, r2, q.a0, q.a1);
              return d ? <path key={i} d={d} fill={DEST[e][1]} data-raya={e} data-n={q.n} pointerEvents="auto"><title>{tit(e, q)}</title></path> : null;
            })}
            <g pointerEvents="none">
              {piezas.slice(1).map((p) => {
                const [xa, ya] = pt(RI2 - 6, ang((p.t0 - tr) / 60000)), [xb, yb] = pt(RO2, ang((p.t0 - tr) / 60000));
                return <line key={p.t0} data-muesca={`${p.y}-${String(p.mo + 1).padStart(2, '0')}`} x1={f2(xa)} y1={f2(ya)} x2={f2(xb)} y2={f2(yb)} stroke="var(--mute)" strokeWidth="1.2" />;
              })}
              {tramosMes.map(({ p, lo, hi }) => {
                if (hi - lo < 25) return null;
                const completo = p.t0 === Date.UTC(p.y, p.mo, 1) + BOG && p.t1 === Date.UTC(p.y, p.mo + 1, 1) + BOG;
                const dias = Math.max(1, Math.round((p.t1 - p.t0) / 86400000));
                const txt = completo ? MESES[p.mo] : `${dias} ${dias === 1 ? 'día' : 'días'} de ${MESES[p.mo].toLowerCase()}`;
                const [x, y] = pt(R_MES, (lo + hi) / 2);
                return <text key={`n${p.y}-${p.mo}`} x={f2(x)} y={f2(y)} textAnchor="middle" dominantBaseline="central" className={styles.dbmes}>{txt}</text>;
              })}
            </g>
          </g>
        );
      })()}
      {n > 0 && cero && !r?.linea_tiempo && <path d={sec(RI2, RO2, 0, 360)} className={styles.dbvac} />}
      {vistos.map((ci, k) => {
        const an = INI + k * paso;
        const [xi, yi] = pt(10, an), [xa, ya] = pt(HUECO, an), [xb, yb] = pt(RO + 1, an);
        return (
          <g key={`m${ci.numero}`}>
            <line x1={f2(xi)} y1={f2(yi)} x2={f2(xa)} y2={f2(ya)} stroke="#FF8A4C" strokeOpacity=".75" />
            {n > 1 && <line x1={f2(xa)} y1={f2(ya)} x2={f2(xb)} y2={f2(yb)} stroke="#FF8A4C" strokeWidth="2.2" />}
            {n === 1 && idx > 0 && fecha(an, -1, dDMA(todos[idx - 1].fin), 'f1')}
            {n === 1 && idx > 0 && fecha(an, 1, dDMA(ci.inicio), 'f2')}
          </g>
        );
      })}
      {n > 1 && (() => {
        const rad = (paso * Math.PI) / 180, rn = (4 * HUECO * Math.sin(rad / 2)) / (3 * rad);
        return vistos.map((ci, k) => {
          const [x, y] = pt(Math.min(rn, 42), INI + k * paso + paso / 2);
          return <text key={`r${ci.numero}`} x={f2(x)} y={f2(y)} textAnchor="middle" dominantBaseline="central" className={styles.dbrom}>{ci.romano}</text>;
        });
      })()}
    </svg>
  );
}

export function DashDona({ cero, r, d }: { cero: string | null; r: ResumenRespuesta | null; d: DashEstado }) {
  const ciclos = r?.ciclos ?? [];
  const sel = d.ciclo !== null ? ciclos[d.ciclo] ?? null : null;
  // Sin ciclos informados: un solo anillo con las horas del período
  const unico: Ciclo[] = r && !ciclos.length ? [{ numero: 1, romano: 'I', inicio: r.desde, fin: r.hasta, completo: false, horas: r.horas }] : [];
  const vistos = !r ? [] : sel ? [sel] : ciclos.length ? ciclos : unico;
  const horas = !r ? SIN_HORAS : sel ? sel.horas : r.horas;
  const info = r?.info;
  // Lo del período elegido (GET /api/periodo/momento) sustituye al producto y al encendido de la consulta de resumen
  const { momento } = useSeleccion();
  const mc = cero && momento ? momento.ceros.find((m) => m.codigo === cero) ?? null : null;
  const estado = mc ? (mc.activoEnPeriodo ? 'ENCENDIDO' : 'APAGADO') : info?.estado ?? null;
  const sondas = info?.sondas ?? [];
  const sonda = sondas[0];
  const tituloSonda = sondas.length
    ? sondas.map((x) => `Sonda ${x.alias ?? '—'}${x.funcion ? ` · ${x.funcion}` : ''}${x.estado ? ` · ${x.estado}` : ''}`).join('\n')
    : 'Sin sonda asignada';
  const colSonda = !estado ? 'var(--mute)' : estado === 'ENCENDIDO' ? DEST.ENCENDIDO[1] : estado === 'APAGADO' ? DEST.APAGADO[1] : DEST.EVENTO[1];
  const linea = info?.caja_codigo ? `${info.caja_codigo}${info.doble ? ' · T1 + T2' : ''}` : r?.ubicacion.ubicacion_nombre ?? null;
  const loteP = mc ? mc.lote : null;
  const prod = mc ? loteP?.producto ?? 'Sin asignación' : info ? info.producto ?? 'Sin asignación' : null;
  const codLote = mc ? loteP?.codigo : info?.lote;
  // El producto va en un solo renglón: la letra baja de 12 a 9 px hasta caber y se aplica a los demás renglones (boceto `dUnaLinea`)
  const info$ = useRef<HTMLDListElement>(null);
  useLayoutEffect(() => {
    const ajustar = () => {
      const dl = info$.current;
      const e = dl?.querySelector<HTMLElement>('[data-prod]');
      if (!dl || !e) return;
      let f = 12;
      e.style.fontSize = `${f}px`;
      while (e.scrollWidth > e.clientWidth && f > 9) { f -= 0.5; e.style.fontSize = `${f}px`; }
      dl.querySelectorAll<HTMLElement>('dd:not([data-prod])').forEach((o) => { o.style.fontSize = `${f}px`; });
    };
    ajustar();
    window.addEventListener('resize', ajustar);
    return () => window.removeEventListener('resize', ajustar);
  });
  // Leyenda: con ciclos, suma de las horas de cada ciclo (en la unidad elegida) redondeada a 1 decimal
  // Número de eventos del período o ciclo visto (de la línea de tiempo)
  const nEv = r?.linea_tiempo ? (() => {
    const t0 = Date.parse(r.desde), lo = sel ? (Date.parse(sel.inicio) - t0) / 60000 : -Infinity, hi = sel ? (Date.parse(sel.fin) - t0) / 60000 : Infinity;
    return r.linea_tiempo.filter(([e, a, b]) => e === 'EVENTO' && b > lo && a < hi).length;
  })() : null;
  const valor = (e: Estado) => (sel ? enU(sel.horas[e], d.unidad) : ciclos.length ? Math.round(ciclos.reduce((x, ci) => x + enU(ci.horas[e], d.unidad), 0) * 10) / 10 : enU(horas[e], d.unidad));
  return (
    <div className={`${styles.pl} ${styles.dbcard}`}>
      <div className={styles.dbcic} role="group" aria-label="Período de la dona">
        <span className={styles.dbtit}>Período:</span>
        {r ? ciclos.map((ci, i) => (
          <button key={ci.numero} type="button" className={`${styles.dbb} ${d.ciclo === i ? styles.on : ''}`} onClick={() => d.setCiclo(i)}
            title={`Ciclo ${ci.romano}: ${dDMA(ci.inicio)} – ${dDMA(ci.fin)}${ci.completo ? '' : ' (en curso)'}`}>{ci.romano}</button>
        )) : <span className={styles.dbnd}>—</span>}
        <button type="button" className={`${styles.dbb} ${styles.todo} ${d.ciclo === null ? styles.on : ''}`} disabled={!r} onClick={() => d.setCiclo(null)} title="Todos los ciclos del período consultado">Todo</button>
      </div>
      <div className={styles.dbbody}>
        <dl className={styles.dbinfo} ref={info$}>
          <div><dt>Producto</dt><dd data-prod="" className={styles.dbprod} style={prod ? undefined : { color: 'var(--mute)' }} title={prod ? `${prod}${codLote ? ` · Lote ${codLote}` : ''}` : undefined}>{prod ?? '—'}</dd></div>
          <div><dt>Estado</dt><dd style={{ color: estado ? DEST[estado][1] : 'var(--mute)' }}><i className={styles.dbpt} />{estado ? DEST[estado][0] : '—'}</dd></div>
          <div><dt>Línea</dt><dd style={linea ? undefined : { color: 'var(--mute)' }}>{linea ?? '—'}</dd></div>
          <div><dd className={styles.dbson} style={{ color: sonda ? colSonda : 'var(--mute)' }} title={tituloSonda}><i className={styles.dbpt} />Sonda</dd></div>
        </dl>
        <div className={styles.dbdon}>
          <Dona vistos={vistos} todos={ciclos} cero={cero} r={r} onCiclo={d.setCiclo} />
          {!cero && <div className={styles.dbav}><span>Elige un CERO en el árbol</span></div>}
        </div>
        <div className={styles.dbuni} role="radiogroup" aria-label="Unidad">
          <small>Unidad</small>
          {(Object.entries(DUNI) as [keyof typeof DUNI, (typeof DUNI)[keyof typeof DUNI]][]).map(([k, u]) => (
            <button key={k} type="button" role="radio" aria-checked={d.unidad === k} className={`${styles.dbrad} ${d.unidad === k ? styles.on : ''}`} onClick={() => d.setUnidad(k)}><i />{u[0]}</button>
          ))}
        </div>
      </div>
      <div className={styles.dbley}>
        {DORD.map((e) => (
          <span key={e} title={DEST[e][0]}><i style={{ background: DEST[e][1] }} />{DCORTO[e]}{e === 'EVENTO' && nEv !== null && ` (${nEv})`}<b>{r ? `${fx(valor(e), d.unidad === 'h' ? 0 : 1)} ${DUNI[d.unidad][1]}` : '—'}</b></span>
        ))}
      </div>
    </div>
  );
}
