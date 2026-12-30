import { useId, useState } from 'react';
import type { KeyboardEvent, ReactNode } from 'react';
import { romCorto } from '../formato';
import type { Caja } from '../planta.types';
import { mismaSeleccion } from './seleccion';
import type { Seleccion } from './seleccion';
import styles from '../d4.module.css';

interface FiguraProps {
  caja: Caja;
  sel: Seleccion;
  onSel: (s: Seleccion) => void;
}

const tecla = (alElegir: () => void) => (e: KeyboardEvent) => {
  if (e.key === 'Enter' || e.key === ' ') {
    e.preventDefault();
    alElegir();
  }
};

interface PuntoProps {
  cx: number;
  cy: number;
  lleno: boolean;
  etiqueta: string;
  trazo?: string;
  onElegir: () => void;
}

/** Punto de conexión clicable (hover y foco como en el boceto) */
function Punto({ cx, cy, lleno, etiqueta, trazo = '#12DCEE', onElegir }: PuntoProps) {
  return (
    <g className={styles.pt} tabIndex={0} role="button" aria-label={etiqueta} onClick={onElegir} onKeyDown={tecla(onElegir)}>
      <circle className={styles.hit} cx={cx} cy={cy} r="14" />
      <circle cx={cx} cy={cy} r="5.5" fill={lleno ? trazo : '#0A3A49'} stroke={trazo} strokeWidth="2" />
    </g>
  );
}

interface SenalProps {
  clase: 'cMot' | 'cDat' | 'cQry';
  /** Elementos a los que pertenece la señal: al pasar el mouse sobre uno, las demás se atenúan */
  e: string[];
  hover: string | null;
  children: ReactNode;
}

function Senal({ clase, e, hover, children }: SenalProps) {
  const estado = hover ? (e.includes(hover) ? styles.resaltada : styles.atenuada) : '';
  return <g className={`${styles.sg} ${styles[clase]} ${estado}`}>{children}</g>;
}

/**
 * Figura de la caja (cuadro B del boceto D4), generada con los datos: nodo ESP32 arriba y una columna por punto
 * (Inversor → Motor "M" → Sonda). Lo que falta en un punto se dibuja vacío con "—". Con dos puntos mide 680 × 562.
 */
export function Figura({ caja, sel, onSel }: FiguraProps) {
  const uid = useId().replace(/[^a-zA-Z0-9]/g, '');
  const [hover, setHover] = useState<string | null>(null);
  const hv = (k: string) => ({
    onMouseEnter: () => setHover(k),
    onMouseLeave: () => setHover(null),
    onFocus: () => setHover(k),
    onBlur: () => setHover(null),
  });
  const puntos = caja.puntos;
  const n = puntos.length;
  const N = Math.max(1, n);
  const boxW = 300 * N + 20;
  const cx = 20 + boxW / 2;
  const derecha = 20 + boxW;
  const CW = 300 * N + 64;
  const FW = 300 * N + 80;
  const mL = Math.ceil(n / 2);
  const hayNodo = !!caja.nodo;
  const flechas: number[] = [];
  for (let x = -44; x <= CW + 40; x += 44) flechas.push(x);

  const eligeNodo = () => onSel({ tipo: 'nodo' });
  const nodoSel = sel.tipo === 'nodo';

  // Cables de la cinta: uno por punto y uno del ESP32 (se corre a la derecha si choca con el de un punto)
  const cables: { x: number; etiqueta: string; ancho: number }[] = puntos.map((t, i) => ({ x: 40 + 300 * i + 140, etiqueta: `P${t.punto}`, ancho: 19.2 }));
  let xEsp = cx;
  if (cables.some((c) => Math.abs(c.x - xEsp) < 12)) xEsp += 70;
  cables.push({ x: xEsp, etiqueta: 'ESP32', ancho: 39 });
  cables.sort((a, b) => a.x - b.x);

  return (
    <svg className={styles.fig} width={FW} height="562" viewBox={`0 0 ${FW} 562`} preserveAspectRatio="xMinYMin meet" role="img" aria-label={`Figura de la caja ${caja.caja}: nodo, ${n} puntos con inversor, motor y sonda`}>
      <defs>
        <clipPath id={`c${uid}`}>
          <rect x="2" y="508" width={CW - 4} height="24" />
        </clipPath>
        <linearGradient id={`g${uid}`} gradientUnits="userSpaceOnUse" x1="0" y1="0" x2={CW} y2="0">
          <stop offset="0" stopColor="#1c1c1c" />
          <stop offset=".45" stopColor="#8a8a8a" />
          <stop offset="1" stopColor="#fff" />
        </linearGradient>
        <mask id={`m${uid}`} maskUnits="userSpaceOnUse" x="-50" y="-50" width={CW + 140} height="900">
          <rect x="0" y="0" width={CW} height="900" fill={`url(#g${uid})`} />
        </mask>
        {[
          ['mot', '#8CC4D6'],
          ['dat', '#12DCEE'],
          ['qry', '#F0B24A'],
        ].map(([k, c]) => (
          <marker key={k} id={`mk-${k}-${uid}`} viewBox="0 0 7 7" refX="6.5" refY="3.5" markerWidth="7" markerHeight="7" markerUnits="userSpaceOnUse" orient="auto">
            <path d="M0 0L7 3.5L0 7z" fill={c} />
          </marker>
        ))}
      </defs>

      {/* cinta y cables de la caja */}
      <rect x="4" y="511" width={CW} height="28" fill="#8EA5B5" />
      <rect x="0" y="506" width={CW} height="28" fill="#D8E3EB" stroke="#0D2B38" strokeWidth="2" />
      <g clipPath={`url(#c${uid})`} mask={`url(#m${uid})`}>
        <g className={styles.flow}>
          {flechas.map((x) => (
            <path key={x} d={`M${x} 514l9 7l-9 7`} />
          ))}
        </g>
      </g>
      <rect x="10" y="512" width="92.8" height="16" fill="#D8E3EB" />
      <text x="16" y="524" className={styles.mono11b}>{`CINTA L${caja.linea}  →`}</text>
      {cables.map((c, k) => {
        const d = `M${c.x} 462V506`;
        return (
          <g key={c.etiqueta}>
            <path className={`${styles.wb} ${hayNodo ? '' : styles.wo}`} d={d} />
            {hayNodo && <path className={styles.pulse} d={d} style={{ animationDelay: `${(k * 0.4).toFixed(1)}s` }} />}
            <rect x={c.x - 5} y="459" width="10" height="5" fill={hayNodo ? '#0D2B38' : '#7D94A3'} />
            <circle cx={c.x} cy="506" r="5.5" fill={hayNodo ? '#12DCEE' : '#E8EEF3'} stroke={hayNodo ? '#0D2B38' : '#6D8797'} strokeWidth={hayNodo ? 1.8 : 2} />
            <rect x={c.x + 6} y="472" width={c.ancho} height="15" fill="#E8EEF3" />
            <text x={c.x + 9} y="483.5" className={styles.mono11}>
              {c.etiqueta}
            </text>
          </g>
        );
      })}

      {/* cota y cuerpo de la caja */}
      <g stroke="#37576A" strokeWidth="1.2" fill="none">
        <path d={`M20 40H${derecha + 12}M20 33v14M${derecha + 12} 33v14`} />
        <path d={`M20 40l7-3.5v7zM${derecha + 12} 40l-7-3.5v7z`} fill="#37576A" />
      </g>
      <rect x={cx - 76} y="32" width="152" height="16" fill="#E8EEF3" />
      <text x={cx} y="44" textAnchor="middle" className={styles.mono11} fill="#37576A">{`CAJA · ${n} ${n === 1 ? 'PUNTO' : 'PUNTOS'}`}</text>
      <polygon points={`${derecha},70 ${derecha + 12},82 ${derecha + 12},462 ${derecha},450`} fill="#0B3947" />
      <polygon points={`20,450 32,462 ${derecha + 12},462 ${derecha},450`} fill="#072A35" />
      <rect x="20" y="70" width={boxW} height="380" fill="#0F4C5F" stroke="#072A35" strokeWidth="2" />
      <rect x="20" y="70" width={boxW} height="50" fill="#1C7088" />
      <rect x="20" y="70" width={boxW} height="3.5" fill="#6FE0EE" />
      <text x="38" y="104" style={{ font: '700 24px var(--mono)', fill: '#F2FAFC' }}>
        {caja.caja}
      </text>
      <text x={derecha - 18} y="100" textAnchor="end" fontSize="11.5" fill="#D7EBF1">{`${caja.puntos_activos} de ${n} puntos · clic en un punto para elegir`}</text>

      {/* nodo ESP32 */}
      <g className={`${styles.h} ${styles.pt}`} tabIndex={0} role="button" aria-label="Elegir el nodo ESP32" onClick={eligeNodo} onKeyDown={tecla(eligeNodo)} {...hv('esp')}>
        <title>Nodo ESP32: recibe los datos de los inversores, consulta a cada sonda («punto listo») y recibe su lectura.</title>
        <rect x={cx - 92} y="128" width="184" height="58" fill="#0A3A49" stroke={hayNodo ? (nodoSel ? '#6FE0EE' : '#12DCEE') : '#6D8797'} strokeWidth={nodoSel ? 3 : 1.5} strokeDasharray={hayNodo ? undefined : '6 4'} />
        <use href="#i-chip" x={cx - 82} y="140" width="22" height="22" style={{ color: '#9FE9F2' }} />
        <text x={cx - 52} y="147" className={styles.mono10} fill="#A9C9D3">
          NODO ESP32
        </text>
        <text x={cx - 52} y="163" className={styles.mono13} fill="#fff">
          {caja.nodo ? (caja.nodo.nombre ?? `NODO ${caja.caja}`) : '—'}
        </text>
        <circle cx={cx - 79} cy="176" r="3.5" fill="#9FB2BF" />
        <text x={cx - 70} y="180" fontSize="11" fontWeight="700" fill="#BFD3DB">
          {hayNodo ? 'contacto: Pendiente' : 'sin nodo asignado'}
        </text>
      </g>

      {/* barra de datos del nodo hacia los puntos */}
      {n > 0 && (
        <>
          <path d={`M${cx} 186V200M${40 + 140} 200H${40 + 300 * (n - 1) + 140}${puntos.map((_, i) => `M${180 + 300 * i} 200V206`).join('')}`} stroke="#12DCEE" strokeWidth="2" strokeDasharray="6 5" fill="none" />
          <circle cx={cx} cy="200" r="4.5" fill="#12DCEE" />
          {puntos.map((t, i) => (
            <polygon key={t.punto} points={`${173 + 300 * i},205 ${187 + 300 * i},205 ${180 + 300 * i},214`} fill="#12DCEE" />
          ))}
        </>
      )}
      {n === 0 && (
        <text x={cx} y="280" textAnchor="middle" fontSize="13" fill="#D7EBF1">
          Sin puntos · agrega uno con «+ Punto»
        </text>
      )}

      {/* puntos */}
      {puntos.map((t, i) => {
        const x0 = 40 + 300 * i;
        const ts = t.punto;
        const selInv = mismaSeleccion(sel, { tipo: 'inversor', punto: ts });
        const selCero = mismaSeleccion(sel, { tipo: 'cero', punto: ts });
        const selSon = mismaSeleccion(sel, { tipo: 'sonda', punto: ts });
        const eligeInv = () => onSel({ tipo: 'inversor', punto: ts });
        const eligeCero = () => onSel({ tipo: 'cero', punto: ts });
        const eligeSon = () => onSel({ tipo: 'sonda', punto: ts });
        return (
          <g key={ts}>
            <rect x={x0} y="214" width="280" height="206" fill="#0B3F4F" stroke="#072A35" strokeWidth="1.5" />
            <rect x={x0} y="214" width="280" height="3" fill="#1C7088" />
            <text x={x0 + 16} y="239" className={styles.mono11b} style={{ fill: '#9FE9F2' }}>{`PUNTO ${ts}`}</text>
            <text x={x0 + 16} y="257" fontSize="11" fill="#9CC7D2">
              alimentación → motor
            </text>

            {/* inversor */}
            <g className={styles.h} {...hv(`inv${i}`)}>
              <title>{`Inversor del punto ${ts}: envía sus señales al ESP32 (datos) y recibe la señal del motor.`}</title>
              <rect x={x0 + 36} y="284" width="84" height="40" fill={t.inversor ? '#0A3A49' : 'none'} stroke={t.inversor ? (selInv ? '#12DCEE' : '#2E7A8F') : '#6D8797'} strokeWidth={selInv ? 2.5 : 1.2} strokeDasharray={t.inversor ? undefined : '5 4'} />
              <text x={x0 + 78} y="301" fontSize="12.5" fontWeight="700" fill={t.inversor ? '#fff' : '#9CC7D2'} textAnchor="middle">
                Inversor
              </text>
              <text x={x0 + 78} y="316" className={styles.mono10} fill="#A9C9D3" textAnchor="middle">
                {t.inversor?.modelo ?? '—'}
              </text>
            </g>
            <path d={`M${x0 + 120} 304H${x0 + 174}`} stroke="#6FA8BC" strokeWidth="2" strokeDasharray="6 5" fill="none" />
            <Punto cx={x0 + 36} cy={304} lleno={selInv} etiqueta={`Elegir entrada del inversor del punto ${ts}`} onElegir={eligeInv} />
            <Punto cx={x0 + 120} cy={304} lleno={selInv} etiqueta={`Elegir salida del inversor del punto ${ts}`} onElegir={eligeInv} />

            {/* motor (CERO) */}
            <path d={`M${x0 + 206} 336V356`} stroke="#6FA8BC" strokeWidth="2" fill="none" />
            {selCero && (
              <>
                <circle cx={x0 + 206} cy="304" r="39" fill="none" stroke="#12DCEE" strokeWidth="1.4" opacity=".8" />
                <polygon points={`${x0 + 206},262 ${x0 + 199},250 ${x0 + 213},250`} fill="#12DCEE" />
              </>
            )}
            <g className={`${styles.pt} ${styles.mot} ${styles.h}`} tabIndex={0} role="button" aria-label={t.cero ? `Elegir motor ${t.cero}` : `Elegir el motor del punto ${ts} (sin CERO)`} onClick={eligeCero} onKeyDown={tecla(eligeCero)} {...hv(`mot${i}`)}>
              <title>{t.cero ? `Motor ${t.cero}: envía su señal al inversor y su calor a la sonda.` : `Punto ${ts}: sin CERO asignado.`}</title>
              <circle className={styles.hit} cx={x0 + 206} cy="304" r="38" />
              <circle
                cx={x0 + 206}
                cy="304"
                r="32"
                fill={t.cero ? (selCero ? '#146A80' : '#0A3A49') : 'none'}
                stroke={t.cero ? (selCero ? '#12DCEE' : '#6FE0EE') : '#6D8797'}
                strokeWidth={selCero ? 3.5 : 2}
                strokeDasharray={t.cero ? undefined : '5 4'}
              />
              <text x={x0 + 206} y="300" textAnchor="middle" style={{ font: '700 22px var(--mono)' }} fill={t.cero ? '#fff' : '#9CC7D2'}>
                M
              </text>
              <text x={x0 + 206} y="319" textAnchor="middle" style={{ font: '700 10px var(--mono)' }} fill="#D7EBF1">
                {t.cero ?? '—'}
              </text>
            </g>
            <Punto cx={x0 + 174} cy={304} lleno={selCero} etiqueta={`Elegir conexión del motor ${t.cero ?? `del punto ${ts}`}`} onElegir={eligeCero} />

            {/* sonda */}
            <Punto cx={x0 + 206} cy={356} lleno={selSon} etiqueta={`Elegir conexión de la sonda del punto ${ts}`} onElegir={eligeSon} />
            <g className={styles.h} {...hv(`son${i}`)}>
              <title>{`Sonda del punto ${ts}: recibe la temperatura del motor y responde al ESP32 con la lectura cuando éste consulta («punto listo»).`}</title>
              <rect x={x0 + 166} y="364" width="80" height="26" fill={t.sonda ? '#0A3A49' : 'none'} stroke={t.sonda ? (selSon ? '#12DCEE' : '#2E7A8F') : '#6D8797'} strokeWidth={selSon ? 2.5 : 1.2} strokeDasharray={t.sonda ? undefined : '5 4'} />
              <use href="#i-sonda" x={x0 + 174} y="370" width="14" height="14" style={{ color: '#9FE9F2' }} />
              <text x={x0 + 194} y="382" fontSize="12.5" fontWeight="700" fill={t.sonda ? '#fff' : '#9CC7D2'}>
                Sonda
              </text>
            </g>
            <text x={x0 + 206} y="408" textAnchor="middle" className={styles.mono12b} fill="#D7EBF1">
              {t.sonda ? <>{romCorto(t.sonda.rom)}<title>{t.sonda.rom}</title></> : '—'}
            </text>
          </g>
        );
      })}

      {/* señales animadas */}
      <g>
        {puntos.map((t, i) => {
          const x0 = 40 + 300 * i;
          const izq = i < n / 2;
          const grupo = izq ? mL : n - mL;
          const j = izq ? i : i - mL;
          const yq = 157 + (j - (grupo - 1) / 2) * 10;
          const canal = izq ? x0 - 10 : x0 + 290;
          const ex = izq ? cx - 92 : cx + 92;
          const sx = izq ? x0 + 160 : x0 + 252;
          const finX = izq ? cx - 30 - 8 * (mL - 1 - i) : cx + 30 + 8 * (i - mL);
          const giro = izq ? x0 + 126 : x0 + 154;
          const consulta = `M${ex} ${yq}H${canal}V377H${sx}`;
          const respuesta = `M${sx} 377H${canal}V${yq}H${ex}`;
          const datos = `M${x0 + 36} 298V272H${x0 + 136}V244H${x0 + 274}V220H${giro}V194H${finX}V186`;
          const eInv = `inv${i}`;
          const eMot = `mot${i}`;
          const eSon = `son${i}`;
          return (
            <g key={t.punto}>
              {t.cero && t.inversor && (
                <Senal clase="cMot" e={[eMot, eInv]} hover={hover}>
                  <path className={styles.ln} d={`M${x0 + 168} 304H${x0 + 126}`} markerEnd={`url(#mk-mot-${uid})`} />
                  <path className={`${styles.pl} ${styles.a}`} d={`M${x0 + 168} 304H${x0 + 126}`} />
                </Senal>
              )}
              {t.cero && t.sonda && (
                <Senal clase="cMot" e={[eMot, eSon]} hover={hover}>
                  <path className={styles.ln} d={`M${x0 + 206} 337V346`} markerEnd={`url(#mk-mot-${uid})`} />
                  <path className={`${styles.pl} ${styles.a}`} d={`M${x0 + 206} 337V346`} />
                </Senal>
              )}
              {hayNodo && t.inversor && (
                <Senal clase="cDat" e={[eInv, 'esp']} hover={hover}>
                  <path className={styles.ln} d={datos} markerEnd={`url(#mk-dat-${uid})`} />
                  <path className={`${styles.pl} ${styles.b}`} d={datos} />
                  <path className={styles.ln} d={`M${x0 + 120} 298V272`} />
                  <path className={`${styles.pl} ${styles.b}`} d={`M${x0 + 120} 298V272`} />
                </Senal>
              )}
              {hayNodo && t.sonda && (
                <>
                  <Senal clase="cQry" e={[eSon, 'esp']} hover={hover}>
                    <path className={styles.ln} d={consulta} markerEnd={`url(#mk-qry-${uid})`} />
                    <g className={styles.pk}>
                      <path d="M0 -6L6 0L0 6L-6 0Z" fill="#F0B24A" stroke="#7A4A00" strokeWidth="1" />
                      <animateMotion dur="3.6s" repeatCount="indefinite" path={consulta} keyPoints="0;1;1" keyTimes="0;.42;1" calcMode="linear" />
                      <animate attributeName="opacity" dur="3.6s" repeatCount="indefinite" values="1;1;0;0" keyTimes="0;.42;.43;1" />
                    </g>
                    <circle className={styles.pk} cx={sx} cy="377" r="4" fill="none" stroke="#F0B24A" strokeWidth="2" opacity="0">
                      <animate attributeName="r" dur="3.6s" repeatCount="indefinite" values="4;4;14;14" keyTimes="0;.42;.54;1" />
                      <animate attributeName="opacity" dur="3.6s" repeatCount="indefinite" values="0;0;1;0;0" keyTimes="0;.42;.44;.54;1" />
                    </circle>
                  </Senal>
                  <Senal clase="cDat" e={[eSon, 'esp']} hover={hover}>
                    <path className={styles.ln} stroke="none" d={respuesta} markerEnd={`url(#mk-dat-${uid})`} />
                    <g className={styles.pk} opacity="0">
                      <circle r="7" fill="rgba(18,220,238,.25)" />
                      <circle r="4" fill="#12DCEE" stroke="#04414C" strokeWidth="1" />
                      <animateMotion dur="3.6s" repeatCount="indefinite" path={respuesta} keyPoints="0;0;1;1" keyTimes="0;.54;.95;1" calcMode="linear" />
                      <animate attributeName="opacity" dur="3.6s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;.53;.54;.95;.96;1" />
                    </g>
                    <circle className={styles.pk} cx={ex} cy={yq} r="4" fill="none" stroke="#12DCEE" strokeWidth="2" opacity="0">
                      <animate attributeName="r" dur="3.6s" repeatCount="indefinite" values="4;4;12;12" keyTimes="0;.95;1;1" />
                      <animate attributeName="opacity" dur="3.6s" repeatCount="indefinite" values="0;0;1;0" keyTimes="0;.95;.97;1" />
                    </circle>
                  </Senal>
                </>
              )}
            </g>
          );
        })}
      </g>

      {/* puntos de consulta del ESP32 a cada sonda */}
      {puntos.map((t, i) => {
        const x0 = 40 + 300 * i;
        const izq = i < n / 2;
        return (
          <Punto
            key={t.punto}
            cx={izq ? x0 + 166 : x0 + 246}
            cy={377}
            lleno={mismaSeleccion(sel, { tipo: 'sonda', punto: t.punto })}
            trazo="#F0B24A"
            etiqueta={`Elegir conexión de consulta del ESP32 a la sonda del punto ${t.punto}`}
            onElegir={() => onSel({ tipo: 'sonda', punto: t.punto })}
          />
        );
      })}

      <g transform="translate(38,438)">
        <circle cx="6" cy="0" r="4.5" fill="#0A3A49" stroke="#12DCEE" strokeWidth="2" />
        <text x="16" y="4" fontSize="11" fill="#BFE3EB">
          punto de conexión (clic)
        </text>
        <circle cx="176" cy="0" r="4.5" fill="#12DCEE" stroke="#12DCEE" strokeWidth="2" />
        <text x="186" y="4" fontSize="11" fill="#BFE3EB">
          elegido
        </text>
      </g>
    </svg>
  );
}
