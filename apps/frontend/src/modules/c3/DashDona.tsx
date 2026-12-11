import { useLayoutEffect, useRef } from 'react';
import type { Estado, ResumenRespuesta } from '../../contracts/series';
import type { DashEstado } from './dashEstado';
import { DCORTO, DEST, DORD, DUNI, dDMA, enU, fx } from './dashComun';
import { useSeleccion } from './seleccion';
import styles from './dash.module.css';

type Ciclo = ResumenRespuesta['ciclos'][number];
const f2 = (n: number) => Math.round(n * 100) / 100;
const SIN_HORAS: Record<Estado, number> = { ENCENDIDO: 0, APAGADO: 0, EVENTO: 0, MANTENIMIENTO: 0 };

/** Dona de ciclos entre mantenimientos (SVG puro, medidas del DonutPanel / boceto C3) */
function Dona({ vistos, todos, cero, onCiclo }: { vistos: Ciclo[]; todos: Ciclo[]; cero: string | null; onCiclo: (i: number) => void }) {
  const n = vistos.length, paso = 360 / Math.max(n, 1), INI = 270, CX = 100, RO = 97, RI = 77, HUECO = 76;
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
        const aM = mt > 0 ? Math.min(Math.max((mt / tot) * paso, 4), paso / 2) : 0, resto = tot - mt || 1;
        let d = a0;
        const pcts = DORD.map((e) => `${DEST[e][0]} ${Math.round((ci.horas[e] / tot) * 100)} %`).join(', ');
        return (
          <g key={ci.numero} data-ciclo={n > 1 ? todos.indexOf(ci) : undefined} style={n > 1 ? { cursor: 'pointer' } : undefined} onClick={n > 1 ? () => onCiclo(todos.indexOf(ci)) : undefined}>
            <title>{`Ciclo ${ci.romano}: ${dDMA(ci.inicio)} → ${dDMA(ci.fin)}${ci.completo ? '' : ' (en curso)'} · ${pcts}`}</title>
            {DORD.filter((e) => ci.horas[e] > 0).map((e) => {
              const an = e === 'MANTENIMIENTO' ? aM : (ci.horas[e] / resto) * (paso - aM);
              const p = <path key={e} d={sec(RI, RO, d, d + an)} fill={DEST[e][1]} />;
              d += an;
              return p;
            })}
          </g>
        );
      })}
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
          const [x, y] = pt(rn, INI + k * paso + paso / 2);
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
  const linea = info?.caja_codigo ? `${info.caja_codigo}${info.doble ? ' · T1 + T2' : ''}` : r?.ubicacion.lugar_nombre ?? null;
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
          <Dona vistos={vistos} todos={ciclos} cero={cero} onCiclo={d.setCiclo} />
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
          <span key={e} title={DEST[e][0]}><i style={{ background: DEST[e][1] }} />{DCORTO[e]}<b>{r ? `${fx(valor(e), d.unidad === 'h' ? 0 : 1)} ${DUNI[d.unidad][1]}` : '—'}</b></span>
        ))}
      </div>
    </div>
  );
}
