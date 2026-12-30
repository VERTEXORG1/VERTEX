import { useId } from 'react';
import type { Caja, LineaPlanta } from '../planta.types';
import { tieneCero } from '../pendientes';
import { CajaDesk } from './CajaDesk';
import type { AlPendientes } from './MarcaPunto';
import { activas, colocarEscritorio, huecosDeLinea } from './geometria';
import styles from '../d4.module.css';

interface LineaDeskProps {
  linea: LineaPlanta;
  indice: number;
  total: number;
  onAbrir: (caja: Caja, activar?: boolean) => void;
  onPendientes: AlPendientes;
}

interface Cable {
  x: number;
  etiqueta: string;
  ancho: number;
  /** Con corriente: solo si hay un CERO que la envíe */
  activo: boolean;
}

const retraso = (k: number) => `${((k * 0.41) % 2.4).toFixed(2)}s`;

/** Una línea del cuadro A: encabezado, cajas 2.5D, cables, cinta con flechas y cota */
export function LineaDesk({ linea, indice, total, onAbrir, onPendientes }: LineaDeskProps) {
  const uid = useId().replace(/[^a-zA-Z0-9]/g, '');
  const colocadas = colocarEscritorio(huecosDeLinea(linea.cajas));
  const ultima = colocadas[colocadas.length - 1];
  const W = Math.max(1240, ultima.x + ultima.w + 9 + 37);
  const flechas: number[] = [];
  for (let x = -44; x <= W + 40; x += 44) flechas.push(x);
  const conActiva = colocadas.filter((h) => h.caja.activa);
  const finCota = ultima.x + ultima.w + 9;
  const nActivas = activas(linea.cajas);

  return (
    <div className={styles.linea} id={`vx-linea-${linea.linea}`} tabIndex={0} role="region" aria-label={`Línea L${linea.linea}, se desplaza a los lados`}>
      <svg width={W} height="282" viewBox={`0 0 ${W} 282`} role="img" aria-label={`Línea L${linea.linea}: ${nActivas} cajas`}>
        <defs>
          <linearGradient id={`g${uid}`} gradientUnits="userSpaceOnUse" x1="0" y1="0" x2={W} y2="0">
            <stop offset="0" stopColor="#1c1c1c" />
            <stop offset=".45" stopColor="#8a8a8a" />
            <stop offset="1" stopColor="#fff" />
          </linearGradient>
          <mask id={`m${uid}`} maskUnits="userSpaceOnUse" x="-50" y="-50" width={W + 160} height="900">
            <rect x="0" y="0" width={W} height="900" fill={`url(#g${uid})`} />
          </mask>
          <clipPath id={`c${uid}`}>
            <rect x="2" y="230" width={W - 4} height="24" />
          </clipPath>
        </defs>
        <rect x="0.75" y="0.75" width="610" height="34" fill="#F6F9FB" stroke="#0D2B38" strokeWidth="1.5" />
        <text x="8" y="12" className={styles.mono10} fill="#37576A">
          LÍNEA
        </text>
        <text x="8" y="29" className={styles.mono15} fill="#0D2B38">{`L${linea.linea}`}</text>
        <path d="M120 0V35" stroke="#0D2B38" strokeWidth="1" />
        <text x="128" y="12" className={styles.mono10} fill="#37576A">
          PROCESO
        </text>
        <text x="128" y="29" className={styles.sans13b} fill="#0D2B38">
          —
        </text>
        <path d="M300 0V35" stroke="#0D2B38" strokeWidth="1" />
        <text x="308" y="12" className={styles.mono10} fill="#37576A">
          CAJAS ACTIVAS
        </text>
        <text x="308" y="29" className={styles.sans13b} fill="#0D2B38">{`${nActivas} / ${linea.cajas.length}`}</text>
        <path d="M420 0V35" stroke="#0D2B38" strokeWidth="1" />
        <text x="428" y="12" className={styles.mono10} fill="#37576A">
          PRODUCCIÓN
        </text>
        <text x="428" y="29" className={styles.sans13b} fill="#0D2B38">
          → hacia la derecha
        </text>
        <text x="1240" y="29" textAnchor="end" className={styles.mono11} fill="#37576A">{`HOJA ${indice + 1}/${total} · ESC. 1:1 · VERTEX`}</text>

        <rect x="4" y="233" width={W} height="28" fill="#8EA5B5" />
        <rect x="0" y="228" width={W} height="28" fill="#D8E3EB" stroke="#0D2B38" strokeWidth="2" />
        <g clipPath={`url(#c${uid})`} mask={`url(#m${uid})`}>
          <g className={styles.flow}>
            {flechas.map((x) => (
              <path key={x} d={`M${x} 236l9 7l-9 7`} />
            ))}
          </g>
        </g>
        <rect x="10" y="234" width="92.8" height="16" fill="#D8E3EB" />
        <text x="16" y="246" className={styles.mono11b}>{`CINTA L${linea.linea}  →`}</text>

        {conActiva.map(({ caja, x }, idx) => {
          const hayCero = tieneCero(caja);
          const cables: Cable[] = [
            { x: x + 112, etiqueta: 'ESP32', ancho: 39, activo: !!caja.nodo && hayCero },
            ...caja.puntos.map((t, i) => ({ x: x + 58 + 108 * i, etiqueta: `P${t.punto}`, ancho: 19.2, activo: !!t.cero })),
          ];
          return (
            <g key={`cab-${caja.caja}`}>
              {cables.map((c, j) => {
                const d = `M${c.x} 188V228`;
                const k = idx * 4 + j + 1;
                return (
                  <g key={c.etiqueta}>
                    <path className={`${styles.wb} ${c.activo ? '' : styles.wo}`} d={d} />
                    {c.activo && <path className={styles.pulse} d={d} style={{ animationDelay: retraso(k) }} />}
                    <rect x={c.x - 5} y="185" width="10" height="5" fill={c.activo ? '#0D2B38' : '#7D94A3'} />
                    <circle cx={c.x} cy="228" r="5.5" fill={c.activo ? '#12DCEE' : '#E8EEF3'} stroke={c.activo ? '#0D2B38' : '#6D8797'} strokeWidth={c.activo ? 1.8 : 2} />
                    <rect x={c.x + 6} y="200" width={c.ancho} height="15" fill="#E8EEF3" />
                    <text x={c.x + 9} y="211.5" className={styles.mono11}>
                      {c.etiqueta}
                    </text>
                  </g>
                );
              })}
            </g>
          );
        })}

        {colocadas.map(({ caja, x, w }) => (
          <CajaDesk key={caja.caja} caja={caja} x={x} w={w} onAbrir={onAbrir} onPendientes={onPendientes} />
        ))}

        {(
          <>
            <g stroke="#37576A" strokeWidth="1.2" fill="none">
              <path d={`M10 270H${finCota}M10 263v14M${finCota} 263v14`} />
              <path d={`M10 270l7-3.5v7zM${finCota} 270l-7-3.5v7z`} fill="#37576A" />
            </g>
            <rect x="30" y="262" width="300" height="16" fill="#E8EEF3" />
            <text x="180" y="274" textAnchor="middle" className={styles.mono11} fill="#37576A">{`COTA · ${nActivas} ACTIVAS DE ${linea.cajas.length} POSICIONES DE LA LÍNEA`}</text>
          </>
        )}
      </svg>
    </div>
  );
}
