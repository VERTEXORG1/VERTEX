import { useId } from 'react';
import type { Estado, ResumenRespuesta } from '../../contracts/series';
import { DEST, DORD, dDM, dDMA, dDMH } from './dashComun';
import styles from './dash.module.css';

type Ciclo = ResumenRespuesta['ciclos'][number];
type Mtto = { inicio: string; fin: string };
const f2 = (n: number) => Math.round(n * 100) / 100;
const INI = 270, CX = 100, RO = 97, RI = 77, HUECO = 76, RI2 = 64, RO2 = 74, MIN_BASE = 0.3, MIN_EV = 1.2, MIN_MT = 2.5, UNION = 1.2, GAP = 1;
const MESES = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];
const f1 = (x: number) => x.toLocaleString('es-CO', { maximumFractionDigits: 1 });
const pt = (r: number, a: number): [number, number] => { const q = (a * Math.PI) / 180; return [CX + r * Math.sin(q), CX - r * Math.cos(q)]; };
const sec = (r1: number, r2: number, a0: number, a1: number) => {
  const b = Math.min(a1, a0 + 359.99), g = b - a0 > 180 ? 1 : 0;
  const [x0, y0] = pt(r2, a0), [x1, y1] = pt(r2, b), [x2, y2] = pt(r1, b), [x3, y3] = pt(r1, a0);
  return `M${f2(x0)} ${f2(y0)}A${r2} ${r2} 0 ${g} 1 ${f2(x1)} ${f2(y1)}L${f2(x2)} ${f2(y2)}A${r1} ${r1} 0 ${g} 0 ${f2(x3)} ${f2(y3)}Z`;
};
/** Ancho de cada estado en una porción de `paso` grados: Mantenimiento y Evento tienen un mínimo visible; el resto se reparte proporcional */
const anchos = (horas: Record<Estado, number>, paso: number, minMt: number, minEv: number): Record<Estado, number> => {
  const tot = DORD.reduce((x, e) => x + horas[e], 0) || 1, mt = horas.MANTENIMIENTO, ev = horas.EVENTO, otros = tot - mt - ev;
  const aM = mt > 0 ? (otros + ev > 0 ? Math.min(Math.max((mt / tot) * paso, minMt), paso / 2) : paso) : 0;
  const aE = ev > 0 ? (otros > 0 ? Math.min(Math.max((ev / tot) * paso, minEv), (paso - aM) / 2) : paso - aM) : 0;
  const de = (e: Estado) => (horas[e] / (otros || 1)) * (paso - aM - aE);
  return { ENCENDIDO: de('ENCENDIDO'), APAGADO: de('APAGADO'), EVENTO: aE, MANTENIMIENTO: aM };
};
/** Nombre del mes que cabe en `grados` por fuera del aro (letra de 11): entero, tres letras o nada */
const nombreMes = (mo: number, grados: number) => [MESES[mo], MESES[mo].slice(0, 3)].find((t) => t.length * 3.6 + 2 <= grados) ?? null;
/** Dos fechas del mantenimiento; si empieza y termina el mismo día llevan la hora */
const dosFechas = (m: Mtto) => (dDMA(m.inicio) === dDMA(m.fin) ? [dDMH(m.inicio), dDMH(m.fin)] : [dDMA(m.inicio), dDMA(m.fin)]);

/**
 * Dona de ciclos entre mantenimientos (SVG puro).
 * - Un motor: un aro, una porción igual por ciclo con sus horas por estado.
 * - Doble motor: los dos motores marchan, paran y entran a mantenimiento juntos; los dos aros pintan la misma línea de tiempo,
 *   alineados y cortados por mes. Los nombres de los meses van por fuera.
 * - Mantenimiento: empieza siempre en el eje X negativo (punto 0 de los ciclos), con su duración hacia arriba, y, en el centro, sus fechas: abajo el inicio y arriba el fin (sentido del reloj).
 */
export function DonaCiclos({ vistos, todos, elegido, cero, doble, r, onCiclo }: { doble: boolean; vistos: Ciclo[]; todos: Ciclo[]; /** Ciclo elegido; null = «Todo» */ elegido: Ciclo | null; cero: string | null; r: ResumenRespuesta | null; onCiclo: (i: number) => void }) {
  const uid = useId();
  const n = vistos.length, paso = 360 / Math.max(n, 1);
  const cerca = (a: string, b: string) => Math.abs(Date.parse(a) - Date.parse(b)) < 60000;
  // Ciclo en curso: la dona arranca en el inicio del mantenimiento que lo abrió, para que se vea su duración
  const abre = n && !(elegido && r?.mantenimientos?.some((m) => cerca(m.fin, elegido.fin))) ? r?.mantenimientos?.find((m) => cerca(m.fin, vistos[0].inicio)) : undefined;
  const C0 = n ? Date.parse(vistos[0].inicio) : 0;
  const T0 = abre && r ? Math.min(C0, Math.max(Date.parse(abre.inicio), Date.parse(r.desde))) : C0, T1 = n ? Date.parse(vistos[n - 1].fin) : 0;
  const lt = r?.linea_tiempo ?? null;
  /** Los dos aros sobre el eje de tiempo */
  const eje = !!(cero && doble && lt && T1 > T0);
  const tr = r ? Date.parse(r.desde) : 0;
  const m0 = (T0 - tr) / 60000, m1 = (T1 - tr) / 60000;
  // Mantenimiento que se rotula: el que cierra el ciclo elegido (la porción naranja que se ve) o, si sigue en curso, el que lo abrió; en «Todo», los del período
  const mttos = n ? (r?.mantenimientos ?? []).filter((m) => Date.parse(m.fin) >= T0 && Date.parse(m.inicio) < T1) : [];
  const delCiclo = elegido && (mttos.find((m) => cerca(m.fin, elegido.fin)) ?? mttos.find((m) => cerca(m.fin, elegido.inicio)) ?? mttos[mttos.length - 1]);
  const ver: Mtto[] = elegido ? (delCiclo ? [delCiclo] : []) : mttos;
  // El mantenimiento es el punto 0: la dona gira para que su inicio (el del primero, si hay varios) caiga en el eje X negativo (270°) y su duración quede por encima
  const vuelta = (m: number) => Math.min(Math.max((m - m0) / (m1 - m0), 0), 1) * 360;
  const cero0 = ver.length ? ver.reduce((a, b) => (Date.parse(b.fin) < Date.parse(a.fin) ? b : a)) : null;
  /** Un motor (porciones iguales): grados desde el inicio de la vuelta hasta el comienzo del mantenimiento, que va al final del ciclo que cierra */
  const iniPorcion = (m: Mtto) => {
    const k = vistos.findIndex((c) => cerca(c.fin, m.fin));
    return k >= 0 ? (k + 1) * paso - anchos(vistos[k].horas, paso, 4, 6).MANTENIMIENTO : Math.max(vistos.findIndex((c) => cerca(c.inicio, m.fin)), 0) * paso;
  };
  const g0 = !cero0 ? 0 : eje ? vuelta((Date.parse(cero0.inicio) - tr) / 60000) : iniPorcion(cero0);
  /** Con giro, la unión entre el fin y el inicio del período queda dentro de la vuelta y lleva su corte */
  const girado = g0 > 0.01 && g0 < 359.99;
  const ORI = INI - (girado ? g0 : 0);
  const ang = (m: number) => ORI + vuelta(m);
  const angT = (t: number) => ang((t - tr) / 60000);
  /** Horas por estado entre dos minutos de la línea de tiempo */
  const horasDe = (a0: number, b0: number) => {
    const h: Record<Estado, number> = { ENCENDIDO: 0, APAGADO: 0, EVENTO: 0, MANTENIMIENTO: 0 };
    for (const [e, a, b] of lt ?? []) h[e] += Math.max(0, Math.min(b, b0) - Math.max(a, a0)) / 60;
    return h;
  };
  // Meses de Colombia (UTC−5): el mes empieza el día 1 a las 05:00 UTC
  const BOG = 5 * 3600000;
  const piezas: { t0: number; t1: number; y: number; mo: number }[] = [];
  if (eje) for (let s = T0; s < T1;) {
    const q = new Date(s - BOG), e = Math.min(Date.UTC(q.getUTCFullYear(), q.getUTCMonth() + 1, 1) + BOG, T1);
    piezas.push({ t0: s, t1: e, y: q.getUTCFullYear(), mo: q.getUTCMonth() });
    s = e;
  }
  // Porción de cada mes: 1° menos a cada lado de un corte de mes (y de la unión entre el fin y el inicio, si la dona está girada)
  const tramosMes = piezas.map((p, i) => {
    const a0 = angT(p.t0), a1 = angT(p.t1);
    return { p, i, lo: a0 + (i > 0 || girado ? GAP : 0), hi: a1 - (i < piezas.length - 1 || girado ? GAP : 0) };
  });

  /** Ángulo del corte (inicio del mantenimiento) */
  const corte = (m: Mtto) => (eje ? angT(Date.parse(m.inicio)) : ORI + iniPorcion(m));
  const uno = ver.length === 1 ? ver[0] : null;
  const radio = eje ? RI2 - 2 : HUECO;
  const MX = 46, MY = 21; // media caja de las fechas del centro

  const aroExterno = eje
    ? tramosMes.flatMap(({ p, lo, hi }) => {
      // El mes se parte también donde cambia el ciclo
      const t = [p.t0, ...vistos.slice(1).map((c) => Date.parse(c.inicio)).filter((x) => x > p.t0 && x < p.t1), p.t1];
      return t.slice(1).map((fin, i) => {
        const a = Math.max(lo, angT(t[i])), b = Math.min(hi, angT(fin));
        const ci = Math.max(0, vistos.findLastIndex((c) => Date.parse(c.inicio) <= t[i]));
        return { clave: `${p.y}-${p.mo}-${i}`, ci, a, b, horas: horasDe((t[i] - tr) / 60000, (fin - tr) / 60000), titulo: `${MESES[p.mo]} ${p.y}${n > 1 ? ` · ciclo ${vistos[ci].romano}` : ''}` };
      }).filter((x) => x.b > x.a);
    })
    : vistos.map((ci, k) => ({ clave: `c${ci.numero}`, ci: k, a: ORI + k * paso, b: ORI + (k + 1) * paso, horas: ci.horas, titulo: `Ciclo ${ci.romano}: ${dDMA(ci.inicio)} → ${dDMA(ci.fin)}${ci.completo ? '' : ' (en curso)'}` }));

  const interno = () => {
    if (!eje || !lt) return null;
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
    const rayas = [
      ...agrupa('EVENTO', MIN_EV).map((q) => ({ e: 'EVENTO' as Estado, q })),
      ...agrupa('MANTENIMIENTO', MIN_MT).map((q) => ({ e: 'MANTENIMIENTO' as Estado, q })),
    ];
    const tit = (e: Estado, q: (typeof rayas)[number]['q']) => {
      const rng = `${dDMH(tr + q.ta * 60000)} – ${dDMH(tr + q.tb * 60000)}`, nom = DEST[e][0];
      return q.n === 1 ? `${nom}: ${rng}` : `${q.n} ${e === 'EVENTO' ? 'eventos' : 'mantenimientos'}: ${rng} · ${Math.round(q.min)} min en ${nom.toLowerCase()}`;
    };
    return (
      <g data-aro="interno">
        <g pointerEvents="none">
          {(['ENCENDIDO', 'APAGADO'] as Estado[]).map((e) => {
            const d = segs.filter((q) => q.e === e).map((q) => recorta(RI, RO, q.a, q.b) + recorta(RI2, RO2, q.a, q.b)).join('');
            return d ? <path key={e} d={d} fill={DEST[e][1]} /> : null;
          })}
          {rayas.map(({ e, q }, i) => <path key={`x${i}`} d={recorta(RI, RO, q.a0, q.a1)} fill={DEST[e][1]} />)}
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
        {rayas.map(({ e, q }, i) => {
          const d = recorta(RI2, RO2, q.a0, q.a1);
          return d ? <path key={i} d={d} fill={DEST[e][1]} data-raya={e} data-n={q.n} pointerEvents="auto"><title>{tit(e, q)}</title></path> : null;
        })}
        <g pointerEvents="none">
          {(girado ? piezas : piezas.slice(1)).map((p) => {
            const [xa, ya] = pt(RI2 - 3, angT(p.t0)), [xb, yb] = pt(RO + 3, angT(p.t0));
            return <line key={p.t0} data-muesca={`${p.y}-${String(p.mo + 1).padStart(2, '0')}`} x1={f2(xa)} y1={f2(ya)} x2={f2(xb)} y2={f2(yb)} stroke="var(--mute)" strokeWidth="1.2" />;
          })}
        </g>
      </g>
    );
  };

  return (
    <svg viewBox={eje ? '-14 -14 228 228' : '0 0 200 200'} className={styles.dbdsvg} role="img" aria-label={cero ? `Ciclos entre mantenimientos de ${cero}` : 'Sin CERO elegido'}>
      {!n && <path d={sec(RI, RO, 0, 360)} className={styles.dbvac} />}
      {aroExterno.map((x) => {
        const an = anchos(x.horas, x.b - x.a, 4, 6), tot = DORD.reduce((s, e) => s + x.horas[e], 0) || 1;
        let d = x.a;
        const i = n > 1 ? todos.indexOf(vistos[x.ci]) : undefined;
        return (
          <g key={x.clave} data-ciclo={i} style={i !== undefined ? { cursor: 'pointer' } : undefined} onClick={i !== undefined ? () => onCiclo(i) : undefined}>
            <title>{`${x.titulo} · ${DORD.map((e) => `${DEST[e][0]} ${Math.round((x.horas[e] / tot) * 100)} %`).join(', ')}`}</title>
            {eje ? <path d={sec(RI, RO, x.a, x.b)} fill="transparent" /> : DORD.filter((e) => x.horas[e] > 0).map((e) => {
              const p = <path key={e} d={sec(RI, RO, d, d + an[e])} fill={DEST[e][1]} />;
              d += an[e];
              return p;
            })}
          </g>
        );
      })}
      {interno()}
      {tramosMes.map(({ p, lo, hi }) => {
        const txt = nombreMes(p.mo, hi - lo);
        if (!txt) return null;
        // Por fuera del aro, siguiendo la curva; en la mitad de abajo el arco va al revés para que no quede de cabeza
        const abajo = Math.cos((((lo + hi) / 2) * Math.PI) / 180) < 0, R = RO + (abajo ? 12 : 4), id = `${uid}m${p.y}-${p.mo}`;
        const b = Math.min(hi, lo + 359.9), [x0, y0] = pt(R, abajo ? b : lo), [x1, y1] = pt(R, abajo ? lo : b);
        return (
          <g key={id} pointerEvents="none">
            <path id={id} fill="none" d={`M${f2(x0)} ${f2(y0)}A${R} ${R} 0 ${b - lo > 180 ? 1 : 0} ${abajo ? 0 : 1} ${f2(x1)} ${f2(y1)}`} />
            <text className={styles.dbmes} textAnchor="middle"><textPath href={`#${id}`} startOffset="50%">{txt}</textPath></text>
          </g>
        );
      })}
      {n > 0 && cero && doble && !lt && <path d={sec(RI2, RO2, 0, 360)} className={styles.dbvac} />}
      {/* Cortes entre ciclos sobre el aro */}
      {n > 1 && vistos.map((ci, k) => {
        if (eje && k === 0) return null;
        const m = mttos.find((q) => cerca(q.fin, ci.inicio));
        const an = m && k > 0 ? corte(m) : eje ? angT(Date.parse(ci.inicio)) : ORI + k * paso, [xa, ya] = pt(eje ? RI2 - 2 : HUECO, an), [xb, yb] = pt(RO + 1, an);
        return <line key={`k${ci.numero}`} x1={f2(xa)} y1={f2(ya)} x2={f2(xb)} y2={f2(yb)} stroke={k === 0 && girado ? 'var(--mute)' : '#FF8A4C'} strokeWidth={k === 0 && girado ? 1.2 : 2.2} pointerEvents="none" />;
      })}
      {/* Fechas del mantenimiento: abajo el inicio, arriba el fin */}
      {uno && (() => {
        const an = corte(uno), q = (an * Math.PI) / 180, [x1, y1] = pt(radio, an);
        const [x0, y0] = pt(Math.min(MX / (Math.abs(Math.sin(q)) || 1e-6), MY / (Math.abs(Math.cos(q)) || 1e-6)), an);
        const [ini, fin] = dosFechas(uno);
        return (
          <g data-mtto="1">
            <title>{`Mantenimiento: ${dDMH(uno.inicio)} → ${dDMH(uno.fin)}`}</title>
            <line x1={f2(x0)} y1={f2(y0)} x2={f2(x1)} y2={f2(y1)} stroke="#FF8A4C" strokeWidth="1.2" />
            <line x1={CX - MX + 4} y1={CX} x2={CX + MX - 4} y2={CX} stroke="#FF8A4C" strokeWidth="1.2" />
            <text x={CX} y={CX + 11} textAnchor="middle" dominantBaseline="central" className={styles.dbdf}>{ini}</text>
            <text x={CX} y={CX - 11} textAnchor="middle" dominantBaseline="central" className={styles.dbdf}>{fin}</text>
          </g>
        );
      })()}
      {/* Varios mantenimientos a la vista: día y mes a cada lado de su raya */}
      {!uno && ver.map((m) => {
        const an = corte(m), [x0, y0] = pt(16, an), [x1, y1] = pt(radio, an);
        let giro = ((((an - 90) % 360) + 540) % 360) - 180;
        if (giro > 90) giro -= 180;
        if (giro <= -90) giro += 180;
        const t = (lado: number, txt: string) => {
          const [bx, by] = pt(radio - 22, an), [px, py] = pt(8, an + 90 * lado), x = f2(bx + px - CX), y = f2(by + py - CX);
          return <text x={x} y={y} textAnchor="middle" dominantBaseline="central" transform={`rotate(${f2(giro)} ${x} ${y})`} className={styles.dbdf}>{txt}</text>;
        };
        return (
          <g key={m.inicio} data-mtto="1">
            <title>{`Mantenimiento: ${dDMH(m.inicio)} → ${dDMH(m.fin)}`}</title>
            <line x1={f2(x0)} y1={f2(y0)} x2={f2(x1)} y2={f2(y1)} stroke="#FF8A4C" strokeWidth="1.2" />
            {t(-1, dDM(m.inicio))}
            {t(1, dDM(m.fin))}
          </g>
        );
      })}
      {n > 1 && vistos.map((ci, k) => {
        const a = eje ? angT(Date.parse(ci.inicio)) : ORI + k * paso, b = eje ? angT(Date.parse(ci.fin)) : a + paso;
        if (b - a < 45) return null; // porción angosta: el número queda en los botones de arriba
        const rad = ((b - a) * Math.PI) / 180, rn = (4 * HUECO * Math.sin(rad / 2)) / (3 * rad);
        const [x, y] = pt(uno ? (eje ? 52 : 60) : Math.min(rn, 42), (a + b) / 2);
        if (uno && Math.abs(x - CX) < MX + 12 && Math.abs(y - CX) < MY + 8) return null; // no se escribe sobre las fechas
        return <text key={`r${ci.numero}`} x={f2(x)} y={f2(y)} textAnchor="middle" dominantBaseline="central" className={styles.dbrom}>{ci.romano}</text>;
      })}
    </svg>
  );
}
