import { useId } from 'react';
import type { Estado, ResumenRespuesta } from '../../contracts/series';
import { DEST, dDMA, dDMH } from './dashComun';
import { donaMeses, franjasDe, type Horas, type Pieza } from './donaMeses';
import styles from './dash.module.css';

type Ciclo = ResumenRespuesta['ciclos'][number];
const f2 = (n: number) => Math.round(n * 100) / 100;
const INI = 270, CX = 100, RO = 97, RI = 77, HUECO = 76, GAP = 0.8, BOG = 5 * 3600000, AZUL = '#2BE0F0';
const MESES = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];
const SIN_HORAS: Horas = { ENCENDIDO: 0, APAGADO: 0, EVENTO: 0, MANTENIMIENTO: 0 };
const f1 = (x: number) => x.toLocaleString('es-CO', { maximumFractionDigits: 1 });
const pt = (r: number, a: number): [number, number] => { const q = (a * Math.PI) / 180; return [CX + r * Math.sin(q), CX - r * Math.cos(q)]; };
const sec = (r1: number, r2: number, a0: number, a1: number) => {
  const b = Math.min(a1, a0 + 359.99), g = b - a0 > 180 ? 1 : 0;
  const [x0, y0] = pt(r2, a0), [x1, y1] = pt(r2, b), [x2, y2] = pt(r1, b), [x3, y3] = pt(r1, a0);
  return `M${f2(x0)} ${f2(y0)}A${r2} ${r2} 0 ${g} 1 ${f2(x1)} ${f2(y1)}L${f2(x2)} ${f2(y2)}A${r1} ${r1} 0 ${g} 0 ${f2(x3)} ${f2(y3)}Z`;
};
/** Nombre del mes que cabe en `grados` por fuera del aro (letra de 11): entero, tres letras o nada */
const nombreMes = (mo: number, grados: number) => [MESES[mo], MESES[mo].slice(0, 3)].find((t) => t.length * 3.6 + 2 <= grados) ?? null;
/** Horas reales de cada estado para el globo (el mantenimiento solo si lo hay) */
const textoHoras = (h: Horas) => (['ENCENDIDO', 'APAGADO', 'EVENTO', 'MANTENIMIENTO'] as Estado[]).filter((e) => e !== 'MANTENIMIENTO' || h[e] > 0).map((e) => `${DEST[e][0]} ${f1(h[e])} h`).join(', ');

/**
 * Dona del Dashboard (SVG puro): un solo aro cortado por mes (meses de Colombia), con los estados agrupados dentro de cada mes.
 * - El inicio de lo consultado («Todo») o del ciclo elegido cae siempre en 270° (eje X negativo), con su línea azul, y avanza en sentido del reloj.
 * - Cada mantenimiento es una pieza naranja con su raya y sus dos fechas completas sobre ella.
 * - Con dos ciclos o más, cada uno lleva su romano en el centro del espacio entre sus rayas, con la inclinación de las fechas.
 * - Sin línea de tiempo: un aro sin meses con los estados agrupados.
 */
export function DonaCiclos({ elegido, cero, r, onCiclo }: { /** Ciclo elegido; null = «Todo» */ elegido: Ciclo | null; cero: string | null; r: ResumenRespuesta | null; onCiclo: (i: number) => void }) {
  const uid = useId();
  const ciclos = r?.ciclos ?? [], previo = r?.previo ?? null, mants = r?.mantenimientos ?? [];
  const cerca = (a: string, b: string) => Math.abs(Date.parse(a) - Date.parse(b)) < 60000;
  const desde = r ? Date.parse(r.desde) : 0;
  let T0 = 0, T1 = 0, inicios: number[] = [], horas: Horas = SIN_HORAS;
  if (r) {
    if (elegido) {
      T0 = Date.parse(elegido.inicio);
      T1 = Date.parse(elegido.fin);
      inicios = [Date.parse(elegido.inicio)];
      horas = elegido.horas;
    } else {
      const tramos = [...(previo ? [previo] : []), ...ciclos];
      if (tramos.length) {
        T0 = Date.parse(tramos[0].inicio);
        T1 = Date.parse(tramos[tramos.length - 1].fin);
        horas = { ...SIN_HORAS };
        for (const t of tramos) for (const e of Object.keys(horas) as Estado[]) horas[e] += t.horas[e];
      } else {
        T0 = desde;
        T1 = Date.parse(r.hasta);
        horas = r.horas;
      }
      inicios = ciclos.map((c) => Date.parse(c.inicio));
    }
  }
  const lt = r?.linea_tiempo ?? null;
  const conMeses = !!(cero && r && lt && T1 > T0);
  const piezas: Pieza[] = conMeses ? donaMeses(lt, desde, T0, T1, mants.map((m) => ({ inicio: Date.parse(m.inicio), fin: Date.parse(m.fin) })), inicios) : [];
  const n = piezas.length;
  // Entre dos meses (y en la unión del fin con el inicio) hay un corte gris con separación; junto a un mantenimiento no
  const conCorte = (i: number) => n > 0 && piezas[(i - 1 + n) % n].tipo === 'mes' && piezas[i].tipo === 'mes';
  const lim = piezas.map((p, i) => ({ lo: INI + p.a0 + (conCorte(i) ? GAP : 0), hi: INI + p.a1 - (conCorte((i + 1) % n) ? GAP : 0) }));
  // Cada mes, de corte a corte, con su mantenimiento incluido: su nombre va en la mitad
  const angT = (t: number) => { const p = piezas.find((x) => t <= x.fin) ?? piezas[n - 1]; return INI + p.a0 + ((p.a1 - p.a0) * (t - p.inicio)) / (p.fin - p.inicio); };
  const meses: { anio: number; mes: number; lo: number; hi: number }[] = [];
  if (n) for (let t = T0; t < T1;) {
    const q = new Date(t - BOG), e = Math.min(Date.UTC(q.getUTCFullYear(), q.getUTCMonth() + 1, 1) + BOG, T1);
    meses.push({ anio: q.getUTCFullYear(), mes: q.getUTCMonth(), lo: angT(t), hi: angT(e) });
    t = e;
  }
  const romanoDe = (p: Pieza) => (p.ciclo < 0 || ciclos.length < 2 ? null : elegido ? elegido.romano : ciclos[p.ciclo]?.romano ?? null);

  /** Fechas completas a cada lado de la raya de cada mantenimiento: posición y giro de cada texto */
  const etiquetas = piezas.filter((p) => p.tipo === 'mantenimiento').map((p) => {
    const m = mants[p.mtto], an = INI + p.a0;
    let giro = ((((an - 90) % 360) + 540) % 360) - 180;
    if (giro > 90) giro -= 180;
    if (giro <= -90) giro += 180;
    const t = (lado: number, txt: string) => {
      const [bx, by] = pt(45, an), [px, py] = pt(7, an + 90 * lado);
      return { x: f2(bx + px - CX), y: f2(by + py - CX), txt, giro: f2(giro) };
    };
    return { m, an, t: [t(-1, dDMA(m.inicio)), t(1, dDMA(m.fin))] };
  });

  // Espacio de cada ciclo: de la raya del mantenimiento que lo abre a la del siguiente; el último llega hasta la primera raya
  const rayas = elegido || ciclos.length < 2 ? [] : ciclos.map((c) => etiquetas.find((e) => cerca(e.m.fin, c.inicio))?.an ?? (n ? angT(Date.parse(c.inicio)) : INI));
  const romanos = rayas.flatMap((a, k) => {
    const b = k + 1 < rayas.length ? rayas[k + 1] : rayas[0] + 360, rad = ((b - a) * Math.PI) / 180;
    if (!n || b - a < 45) return []; // porción angosta: el número queda en los botones de arriba
    const [x, y] = pt(Math.max(38, (4 * HUECO * Math.sin(rad / 2)) / (3 * rad)), (a + b) / 2);
    if (etiquetas.some((e) => e.t.some((q) => Math.hypot(q.x - x, q.y - y) < 16))) return []; // no pisa las fechas
    // Inclinación media de las dos rayas (ejes: se promedia el ángulo doble)
    const [g, h] = [a, b].map((z) => ((z - 90) * Math.PI) / 90);
    const giro = (Math.atan2(Math.sin(g) + Math.sin(h), Math.cos(g) + Math.cos(h)) * 90) / Math.PI;
    return [{ k, x: f2(x), y: f2(y), giro: f2(giro) }];
  });

  const vacio = !cero || !r || (!conMeses && !Object.values(horas).some((h) => h > 0));
  const fr = !conMeses && !vacio ? franjasDe(horas, 0, 360) : [];
  return (
    <svg viewBox={conMeses ? '-14 -14 228 228' : '0 0 200 200'} className={styles.dbdsvg} role="img" aria-label={cero ? `Ciclos entre mantenimientos de ${cero}` : 'Sin CERO elegido'}>
      {vacio && <path d={sec(RI, RO, 0, 360)} className={styles.dbvac} />}
      {fr.length > 0 && (
        <g data-pieza="aro">
          <title>{textoHoras(horas)}</title>
          {fr.map((f) => <path key={f.estado} d={sec(RI, RO, INI + f.a0, INI + f.a1)} fill={DEST[f.estado][1]} />)}
        </g>
      )}
      {piezas.map((p, i) => {
        const { lo, hi } = lim[i], k = !elegido && ciclos.length > 1 && p.ciclo >= 0 ? p.ciclo : undefined, rom = romanoDe(p);
        const ro = rom ? ` · ciclo ${rom}` : '';
        const titulo = p.tipo === 'mantenimiento' ? `Mantenimiento: ${dDMH(mants[p.mtto].inicio)} → ${dDMH(mants[p.mtto].fin)}${ro}` : `${MESES[p.mes]} ${p.anio}${ro} · ${textoHoras(p.horas)}`;
        return (
          <g key={`${p.tipo}${p.inicio}`} data-pieza={p.tipo} data-mes={p.tipo === 'mes' ? `${p.anio}-${String(p.mes + 1).padStart(2, '0')}` : undefined} data-ciclo={k} style={k !== undefined ? { cursor: 'pointer' } : undefined} onClick={k !== undefined ? () => onCiclo(k) : undefined}>
            <title>{titulo}</title>
            {p.franjas.map((f) => {
              const a = Math.max(lo, INI + f.a0), b = Math.min(hi, INI + f.a1);
              return b > a ? <path key={f.estado} d={sec(RI, RO, a, b)} fill={DEST[f.estado][1]} data-estado={f.estado} /> : null;
            })}
          </g>
        );
      })}
      {/* Cortes grises entre meses (en el inicio va la línea azul) */}
      {piezas.map((p, i) => {
        if (!i || !conCorte(i)) return null;
        const [xa, ya] = pt(RI - 3, INI + p.a0), [xb, yb] = pt(RO + 3, INI + p.a0);
        return <line key={`c${p.inicio}`} data-corte={`${p.anio}-${String(p.mes + 1).padStart(2, '0')}`} x1={f2(xa)} y1={f2(ya)} x2={f2(xb)} y2={f2(yb)} stroke="var(--mute)" strokeWidth="1.2" pointerEvents="none" />;
      })}
      {/* Nombres de los meses por fuera, siguiendo la curva; abajo el arco va al revés para que no quede de cabeza */}
      {meses.map(({ anio, mes, lo, hi }) => {
        const txt = nombreMes(mes, hi - lo);
        if (!txt) return null;
        const abajo = Math.cos((((lo + hi) / 2) * Math.PI) / 180) < 0, R = RO + (abajo ? 12 : 4), id = `${uid}m${anio}-${mes}`;
        const b = Math.min(hi, lo + 359.9), [x0, y0] = pt(R, abajo ? b : lo), [x1, y1] = pt(R, abajo ? lo : b);
        return (
          <g key={id} pointerEvents="none">
            <path id={id} fill="none" d={`M${f2(x0)} ${f2(y0)}A${R} ${R} 0 ${b - lo > 180 ? 1 : 0} ${abajo ? 0 : 1} ${f2(x1)} ${f2(y1)}`} />
            <text className={styles.dbmes} textAnchor="middle"><textPath href={`#${id}`} startOffset="50%">{txt}</textPath></text>
          </g>
        );
      })}
      {/* Raya naranja al inicio de cada mantenimiento, con sus fechas a los lados */}
      {etiquetas.map(({ m, an, t }) => {
        const [x0, y0] = pt(14, an), [x1, y1] = pt(RO + 1, an);
        return (
          <g key={m.inicio} data-mtto="1">
            <title>{`Mantenimiento: ${dDMH(m.inicio)} → ${dDMH(m.fin)}`}</title>
            <line x1={f2(x0)} y1={f2(y0)} x2={f2(x1)} y2={f2(y1)} stroke="#FF8A4C" strokeWidth="1.2" />
            {t.map((e) => <text key={e.txt + e.x} x={e.x} y={e.y} textAnchor="middle" dominantBaseline="central" transform={`rotate(${e.giro} ${e.x} ${e.y})`} className={styles.dbdf}>{e.txt}</text>)}
          </g>
        );
      })}
      {/* Números romanos de los ciclos (dos o más) */}
      {romanos.map(({ k, x, y, giro }) => <text key={`r${k}`} x={x} y={y} textAnchor="middle" dominantBaseline="central" transform={`rotate(${giro} ${x} ${y})`} className={styles.dbrom}>{ciclos[k].romano}</text>)}
      {/* Inicio de lo consultado: siempre en el eje X negativo */}
      {n > 0 && (
        <line data-inicio="1" x1={CX - RO - 8} y1={CX} x2={CX - RI + 2} y2={CX} stroke={AZUL} strokeWidth="3" strokeLinecap="round" style={{ filter: `drop-shadow(0 0 3px ${AZUL})` }}>
          <title>{`Inicio: ${dDMA(T0)}`}</title>
        </line>
      )}
    </svg>
  );
}
