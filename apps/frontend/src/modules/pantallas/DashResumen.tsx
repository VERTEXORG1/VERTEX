import type { ArbolData, CeroArbol } from '../../contracts/arbol';
import type { ResumenRespuesta } from '../../contracts/series';
import type { DashEstado } from './dashEstado';
import { DEST, dDMA, fx } from './dashComun';
import { diaColombia, horaColombia, sumarDias } from './dash.service';
import { useSeleccion } from './seleccion';
import styles from './dash.module.css';

const celda = (iso: string) => (
  <>
    {dDMA(iso)}
    <small className={styles.dbhm}>{horaColombia(iso)}</small>
  </>
);

type Fila = ResumenRespuesta['bloques'][number];
/** Estados de un ciclo, recortados a sus bordes. Si el servidor no mandó todos los bloques (máximo 500), salen de la línea de tiempo */
const filasDeCiclo = (r: ResumenRespuesta, c: ResumenRespuesta['ciclos'][number]): Fila[] => {
  const t0 = Date.parse(r.desde), lo = Date.parse(c.inicio), hi = Date.parse(c.fin);
  const deLinea = !!r.linea_tiempo && r.bloques.length < r.bloques_total;
  const base = deLinea
    ? r.linea_tiempo!.map(([estado, a, b, variables], i) => ({ n: i + 1, estado, variables, a: t0 + a * 60000, b: t0 + b * 60000 }))
    : r.bloques.map((x) => ({ n: x.n, estado: x.estado, variables: x.variables, a: Date.parse(x.inicio), b: Date.parse(x.fin) }));
  return base
    .map((x) => ({ ...x, a: Math.max(x.a, lo), b: Math.min(x.b, hi) }))
    // La línea de tiempo va en minutos enteros: menos de un minuto en el borde es redondeo, no un estado
    .filter((x) => (deLinea ? x.b - x.a >= 60000 : x.b > x.a))
    .map((x) => ({ n: x.n, estado: x.estado, variables: x.variables, inicio: new Date(x.a).toISOString(), fin: new Date(x.b).toISOString(), minutos: (x.b - x.a) / 60000 }));
};

/** Resumen del período (o del ciclo elegido en la dona): tabla de bloques de estado + atajos 7/15/30/Todo */
export function DashResumen({ cero, r, d }: { cero: string | null; r: ResumenRespuesta | null; d: DashEstado }) {
  const ciclo = r && d.ciclo !== null ? r.ciclos[d.ciclo] ?? null : null;
  const filas = r ? (ciclo ? filasDeCiclo(r, ciclo) : [...r.bloques]).sort((a, b) => b.inicio.localeCompare(a.inicio)) : [];
  const total = ciclo ? filas.length : r?.bloques_total ?? filas.length;
  const atajo = (dias: number | null) => {
    if (!cero) return;
    const desde = dias === null ? (r?.primer_dato ? diaColombia(r.primer_dato) : d.desde) : sumarDias(d.hasta, -(dias - 1));
    d.setRango(desde, d.hasta);
  };
  const on = (dias: number | null) => (dias === null ? !!r?.primer_dato && d.desde === diaColombia(r.primer_dato) : d.desde === sumarDias(d.hasta, -(dias - 1)));
  return (
    <div className={`${styles.pl} ${styles.dbcard}`}>
      <div className={styles.dbresh}><span className={styles.dbtit}>Resumen del período ({total})</span></div>
      <div className={styles.dbseg4}>
        {([[7, '7 días'], [15, '15 días'], [30, '30 días'], [null, 'Todo']] as [number | null, string][]).map(([k, n]) => (
          <button key={n} type="button" className={on(k) ? styles.on : ''} onClick={() => atajo(k)}>{n}</button>
        ))}
      </div>
      <div className={styles.dbtab}>
        {!cero ? <div className={styles.dbav}><span>Elige un equipo</span></div>
          : filas.length ? (
            <table className={styles.tabla}>
              <thead><tr><th className={styles.r}>#</th><th>Inicio</th><th>Fin</th><th className={styles.r}>Duración</th><th>Estado</th></tr></thead>
              <tbody>
                {filas.map((x, i) => (
                  <tr key={x.n}>
                    <td className={`${styles.r} ${styles.dim}`}>{i + 1}</td>
                    <td>{celda(x.inicio)}</td>
                    <td>{celda(x.fin)}</td>
                    <td className={styles.r}>{fx(x.minutos / 60, 1)} h</td>
                    <td><span className={`${styles.dbst} ${x.variables?.length ? styles.dbev : ''}`} data-var={x.variables?.length ? x.variables.join(' · ') : undefined} style={{ ['--c' as string]: DEST[x.estado][1] }}>{DEST[x.estado][0]}</span></td>
                  </tr>
                ))}
              </tbody>
            </table>
          ) : r ? <p className={styles.nota}>Sin estados en el período.</p> : null}
      </div>
    </div>
  );
}

const colPunto = (c: CeroArbol, activo: boolean | null) => activo === true ? '#5FE29A' : /FALLA|ERROR|SIN_SE|ADVERT/i.test(c.estado ?? '') ? '#FF5468' : '#7D8F91';
const numCero = (codigo: string) => codigo.replace(/^CERO-/i, '');
const ORDEN_ARRIBA = [1, 2, 6];
const ORDEN_ABAJO = [3, 4, 5];

/** Ubicación de equipos: plano con cada CERO en su caja, banco o «Disponibles» */
export function DashUbicacion({ arbol, cero, r }: { arbol: ArbolData | null; cero: string | null; r: ResumenRespuesta | null }) {
  const { elegirCero, seleccion, momento } = useSeleccion();
  const u = r?.ubicacion;
  // Punto verde: CERO activo en el período (solo se conoce para la línea elegida); sin dato del período, nunca verde
  const activoMap = new Map(momento && seleccion.linea ? momento.ceros.map((m) => [m.codigo, m.activoEnPeriodo]) : []);
  const activoDe = (c: CeroArbol, ubic: { linea?: number | null }): boolean | null => (ubic.linea && ubic.linea === seleccion.linea && momento ? activoMap.get(c.codigo) === true : null);
  const W = 1000, X0 = 74, RH = 36;

  type Ubic = { linea?: number | null; banco?: ArbolData['fuera'][number]['clave'] | null };
  /** Un CERO: círculo + número. `r`/`fs` se achican cuando la caja o el banco llevan varios CEROS en dos filas. */
  const punto = (c: CeroArbol, cx: number, cy: number, ubic: Ubic, r = 7, fs = 12.5) => {
    const on = c.codigo === cero;
    return (
      <g key={c.codigo} data-cero={c.codigo} data-activo={activoDe(c, ubic) ?? undefined} className={`${styles.dbmp} ${on ? styles.on : ''}`} onClick={() => elegirCero(c.codigo, ubic)}>
        <title>{`${c.codigo}${c.motores ? ` ${c.motores}M` : ''} · ${c.caja_codigo ?? 'sin caja'} · ${c.estado ?? '—'}`}</title>
        {on && <circle cx={cx} cy={cy} r={r + 6.5} className={styles.dbmsel} />}
        <circle cx={cx} cy={cy} r={on ? r + 1.5 : r} fill={colPunto(c, activoDe(c, ubic))} />
        <text x={cx + r + 5} y={cy + 4.5 * (fs / 12.5)} className={styles.dbmn} style={fs === 12.5 ? undefined : { fontSize: on ? fs + 1.5 : fs }}>{numCero(c.codigo)}</text>
        {c.motores && <text x={cx + r + 5} y={cy + 4.5 * (fs / 12.5) + fs * 0.72} className={styles.dbmn} style={{ fontSize: fs * 0.68, fill: 'var(--dat)' }}>{c.motores}M</text>}
      </g>
    );
  };
  /** Reparte `n` CEROS dentro de un recuadro: una fila (hasta `max1`) o dos filas más pequeñas, sin salirse del ancho `ancho` */
  const rejilla = (n: number, x0: number, yc: number, ancho: number, alto: number, max1: number) => {
    const dos = n > max1, cols = dos ? Math.ceil(n / 2) : n, dx = dos ? Math.min(42, Math.floor((ancho - 22) / cols)) : Math.min(44, Math.floor((ancho - 22) / Math.max(n, 1)));
    const dy = alto / 4;
    return Array.from({ length: n }, (_, j) => ({ x: x0 + (dos ? j % cols : j) * dx, y: dos ? yc + (j < cols ? -dy : dy) : yc, r: dos ? 5 : 7, fs: dos ? (cols > 2 ? 9.5 : 10.5) : 12.5 }));
  };
  const fila = (n: number, y: number) => {
    const L = arbol?.lineas.find((l) => l.numero === n);
    if (!L) return null;
    const activa = L.tramos.some((t) => t.activo);
    const cajas: (string | null)[] = [...new Set([...L.ceros.map((c) => c.caja_codigo), ...L.tramos.filter((t) => t.activo).map((t) => t.caja_codigo)].filter((x): x is string => !!x))].sort();
    // CEROS de la línea sin caja vigente: un recuadro propio al final, para que ninguno quede sin pintar
    if (L.ceros.some((c) => !c.caja_codigo)) cajas.push(null);
    const SWn = (W - X0 - 8) / Math.max(7, cajas.length);
    const mia = u?.linea === n;
    return (
      <g key={`l${n}`}>
        <rect x="4" y={y} width={W - 8} height={RH} rx="4" className={`${styles.dbml} ${activa ? '' : styles.off} ${mia ? styles.mia : ''}`} />
        <text x="14" y={y + 17} className={styles.dbmL}>L{n}</text>
        <text x="14" y={y + 30} className={styles.dbms}>{activa ? 'activa' : 'apagada'}</text>
        {cajas.map((cj, i) => {
          const x = X0 + i * SWn, cs = L.ceros.filter((c) => (c.caja_codigo ?? null) === cj);
          const pos = rejilla(cs.length, x + 40, y + RH / 2, SWn - 8 - 40, RH - 8, 2);
          return (
            <g key={cj ?? 'sin-caja'}>
              <rect x={x} y={y + 4} width={SWn - 8} height={RH - 8} rx="3" className={`${styles.dbmc} ${cj && u?.caja_codigo === cj ? styles.mia : ''}`}><title>{cj ?? 'Sin caja'}</title></rect>
              <text x={x + 5} y={y + 21} className={styles.dbms}>{cj ? cj.replace(/^.*-/, '') : 's/c'}</text>
              {cs.map((c, j) => punto(c, pos[j].x, pos[j].y, { linea: n }, pos[j].r, pos[j].fs))}
            </g>
          );
        })}
      </g>
    );
  };
  const bw = (W - 8 - 20) / 3;
  const banco = (clave: 'BANCO_1' | 'BANCO_2' | 'DISPONIBLES', nom: string, k: number) => {
    const x = 4 + k * (bw + 10), y = 312, b = arbol?.fuera.find((f) => f.clave === clave);
    const mia = !!u && !u.linea && u.ubicacion_nombre?.toUpperCase() === nom.toUpperCase();
    const cs = b?.ceros ?? [];
    const pos = rejilla(cs.length, x + 100, y + 17, bw - 100 - 8, RH - 2, 4);
    return (
      <g key={clave}>
        <rect x={x} y={y} width={bw} height={RH - 2} rx="4" className={`${styles.dbml} ${styles.fuera} ${mia ? styles.mia : ''}`} />
        <text x={x + 10} y={y + 21} className={`${styles.dbms} ${styles.dbmb}`}>{nom.toUpperCase()}</text>
        {cs.map((c, j) => punto(c, pos[j].x, pos[j].y, { banco: clave }, pos[j].r, pos[j].fs))}
      </g>
    );
  };
  const extra = arbol ? arbol.lineas.map((l) => l.numero).filter((n) => ![...ORDEN_ARRIBA, ...ORDEN_ABAJO].includes(n)) : [];
  const ubicTxt = !u ? '' : u.caja_codigo ? `${cero} en ${u.caja_codigo}${u.linea ? ` · Línea ${u.linea}` : ''}` : `${cero} en ${u.ubicacion_nombre ?? '—'}`;
  return (
    <div className={`${styles.pl} ${styles.dbcard}`}>
      <div className={styles.dbh}>
        <b><span className={styles.dbtit}>Ubicación de equipos</span>{ubicTxt && <small> · {ubicTxt}</small>}</b>
        {!cero && <span className={styles.dbhint}>Elige un equipo en el plano</span>}
      </div>
      <div className={styles.dbmap}>
        <svg viewBox={`0 0 ${W} 350`} className={styles.dbmapa} role="img" aria-label="Ubicación de los CEROS en la planta">
          <defs><pattern id="dbhatch" width="6" height="6" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><path d="M0 0v6" stroke="#3A4A50" strokeWidth="2" /></pattern></defs>
          <text x="6" y="12" className={styles.dbmt2}>LADO DEL BANCO 1</text>
          {ORDEN_ARRIBA.map((n, i) => fila(n, 18 + i * 42))}
          <path d={`M4 157H${W - 4}`} className={styles.dbmpa} />
          <text x={W / 2} y="161" textAnchor="middle" className={`${styles.dbmt2} ${styles.dbmpt}`}>PASILLO</text>
          <text x="6" y="178" className={styles.dbmt2}>LADO DEL BANCO 2</text>
          {[...ORDEN_ABAJO, ...extra].slice(0, 3).map((n, i) => fila(n, 184 + i * 42))}
          {banco('BANCO_1', 'Banco 1', 0)}
          {banco('BANCO_2', 'Banco 2', 1)}
          {banco('DISPONIBLES', 'Disponibles', 2)}
        </svg>
      </div>
    </div>
  );
}
