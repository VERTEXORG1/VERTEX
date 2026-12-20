import { useLayoutEffect, useRef } from 'react';
import type { Estado, ResumenRespuesta } from '../../contracts/series';
import type { DashEstado } from './dashEstado';
import { DonaCiclos } from './DonaCiclos';
import { DCORTO, DEST, DORD, DUNI, dDMA, enU, fx } from './dashComun';
import { useSeleccion } from './seleccion';
import styles from './dash.module.css';


export function DashDona({ cero, r, d }: { cero: string | null; r: ResumenRespuesta | null; d: DashEstado }) {
  const ciclos = r?.ciclos ?? [];
  // Los números solo salen con dos ciclos o más en el período
  const varios = ciclos.length > 1;
  const sel = varios && d.ciclo !== null ? ciclos[d.ciclo] ?? null : null;
  // Tramos del período en «Todo»: el previo (antes del primer corte) y los ciclos con número
  const tramos = [...(r?.previo ? [r.previo] : []), ...ciclos];
  const info = r?.info;
  // Lo del período elegido (GET /api/periodo/momento) sustituye al producto y al encendido de la consulta de resumen
  const { momento, seleccion } = useSeleccion();
  const mc = cero && momento ? momento.ceros.find((m) => m.codigo === cero) ?? null : null;
  const estado = mc ? (mc.activoEnPeriodo ? 'ENCENDIDO' : 'APAGADO') : info?.estado ?? null;
  const sondas = info?.sondas ?? [];
  const sonda = sondas[0];
  const tituloSonda = sondas.length
    ? sondas.map((x) => `Sonda ${x.alias ?? '—'}${x.funcion ? ` · ${x.funcion}` : ''}${x.estado ? ` · ${x.estado}` : ''}`).join('\n')
    : 'Sin sonda asignada';
  const colSonda = !estado ? 'var(--mute)' : estado === 'ENCENDIDO' ? DEST.ENCENDIDO[1] : estado === 'APAGADO' ? DEST.APAGADO[1] : DEST.EVENTO[1];
  // Solo la línea (la elegida en el árbol), sin caja ni puntos
  const numLinea = seleccion.linea ?? info?.linea ?? r?.ubicacion.linea ?? null;
  const linea = numLinea != null ? `Línea ${numLinea}` : r?.ubicacion.ubicacion_nombre ?? null;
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
  // Leyenda: con tramos, suma de las horas de cada uno (en la unidad elegida) redondeada a 1 decimal
  // Número de eventos del período o ciclo visto (de la línea de tiempo)
  const nEv = r?.linea_tiempo ? (() => {
    const t0 = Date.parse(r.desde), lo = sel ? (Date.parse(sel.inicio) - t0) / 60000 : -Infinity, hi = sel ? (Date.parse(sel.fin) - t0) / 60000 : Infinity;
    return r.linea_tiempo.filter(([e, a, b]) => e === 'EVENTO' && b > lo && a < hi).length;
  })() : null;
  const valor = (e: Estado) => (sel ? enU(sel.horas[e], d.unidad) : tramos.length ? Math.round(tramos.reduce((x, t) => x + enU(t.horas[e], d.unidad), 0) * 10) / 10 : r ? enU(r.horas[e], d.unidad) : 0);
  return (
    <div className={`${styles.pl} ${styles.dbcard}`}>
      <div className={styles.dbcic} role="group" aria-label="Período de la dona">
        <span className={styles.dbtit}>Período:</span>
        {r ? varios && ciclos.map((ci, i) => (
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
          <DonaCiclos elegido={sel} cero={cero} r={r} onCiclo={d.setCiclo} />
          {!cero && <div className={styles.dbav}><span>Elige un equipo</span></div>}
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
