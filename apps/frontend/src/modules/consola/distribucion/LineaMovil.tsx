import { useId } from 'react';
import { romCorto } from '../formato';
import type { Caja, LineaPlanta } from '../planta.types';
import { enFuncionamiento, tieneCero } from '../pendientes';
import { MarcaPunto } from './MarcaPunto';
import type { AlPendientes } from './MarcaPunto';
import { abrirConTeclado, GRIS_PUNTO, PALETA, ROJO, VERDE } from './paleta';
import { activas, colocarMovil, huecosDeLinea } from './geometria';
import styles from '../d4.module.css';

interface LineaMovilProps {
  linea: LineaPlanta;
  onAbrir: (caja: Caja, activar?: boolean) => void;
  onPendientes: AlPendientes;
}

/** Una línea del cuadro D (celular): cinta vertical a la izquierda y las cajas hacia abajo */
export function LineaMovil({ linea, onAbrir, onPendientes }: LineaMovilProps) {
  const uid = useId().replace(/[^a-zA-Z0-9]/g, '');
  const colocadas = colocarMovil(huecosDeLinea(linea.cajas));
  const ultima = colocadas[colocadas.length - 1];
  const fin = ultima.y + ultima.h + 9;
  const largo = fin - 40 + 6;
  const H = fin + 16;
  const flechas: number[] = [];
  for (let y = -4; y <= largo + 44; y += 44) flechas.push(y);
  const nActivas = activas(linea.cajas);

  return (
    <svg width="359" height={H} viewBox={`0 0 359 ${H}`} id={`vx-linea-${linea.linea}`} role="img" aria-label={`Línea L${linea.linea} en el celular`}>
      <defs>
        <linearGradient id={`g${uid}`} gradientUnits="userSpaceOnUse" x1="0" y1="40" x2="0" y2={40 + largo}>
          <stop offset="0" stopColor="#1c1c1c" />
          <stop offset=".5" stopColor="#8a8a8a" />
          <stop offset="1" stopColor="#fff" />
        </linearGradient>
        <mask id={`m${uid}`} maskUnits="userSpaceOnUse" x="-50" y="-50" width="400" height={H + 100}>
          <rect x="0" y="40" width="60" height={largo} fill={`url(#g${uid})`} />
        </mask>
        <clipPath id={`c${uid}`}>
          <rect x="6" y="46" width="22" height={largo - 6} />
        </clipPath>
      </defs>
      <rect x="0.75" y="0.75" width="357" height="36" fill="#F6F9FB" stroke="#0D2B38" strokeWidth="1.5" />
      <text x="8" y="13" className={styles.mono10} fill="#37576A">
        LÍNEA
      </text>
      <text x="8" y="30" className={styles.mono15} fill="#0D2B38">{`L${linea.linea}`}</text>
      <text x="62" y="13" className={styles.mono10} fill="#37576A">
        PROCESO
      </text>
      <text x="62" y="30" className={styles.sans13b} fill="#0D2B38">
        —
      </text>
      <text x="190" y="13" className={styles.mono10} fill="#37576A">
        CAJAS ACTIVAS
      </text>
      <text x="190" y="30" className={styles.sans13b} fill="#0D2B38">{`${nActivas} / ${linea.cajas.length}`}</text>
      <path d="M52 0V37M180 0V37" stroke="#0D2B38" />
      <text x="351" y="30" textAnchor="end" className={styles.mono11} fill="#37576A">
        ↓ PRODUCCIÓN
      </text>

      <rect x="14" y="44" width="26" height={largo} fill="#8EA5B5" />
      <rect x="8" y="40" width="26" height={largo} fill="#D8E3EB" stroke="#0D2B38" strokeWidth="2" />
      <g clipPath={`url(#c${uid})`} mask={`url(#m${uid})`}>
        <g className={styles.flowv}>
          {flechas.map((y) => (
            <path key={y} d={`M13 ${y}l7 9l7 -9`} />
          ))}
        </g>
      </g>

      {colocadas.map(({ caja, y, h }, k) => {
        if (!caja.activa) {
          const activar = () => onAbrir(caja, true);
          return (
            <g key={caja.caja} transform={`translate(62,${y})`} role="group" aria-label={`Caja ${caja.caja} deshabilitada`}>
              <rect width="280" height={h} fill="#EEF2F5" stroke="#8FA3B0" strokeWidth="1.5" strokeDasharray="6 5" />
              <text x="14" y="32" className={styles.mono15} fill="#5C7686">
                {caja.caja}
              </text>
              <text x="14" y="52" fontSize="12" fill="#5C7686">
                Deshabilitada
              </text>
              <g className={styles.activar} tabIndex={0} role="button" aria-label={`Activar caja ${caja.caja}`} onClick={activar} onKeyDown={abrirConTeclado(activar)}>
                <rect x="170" y="24" width="100" height="32" rx="3" />
                <text x="220" y="45" textAnchor="middle">
                  Activar
                </text>
              </g>
            </g>
          );
        }
        const abrir = () => onAbrir(caja);
        const marcha = enFuncionamiento(caja);
        const p = caja.nodo ? PALETA.nodo : PALETA.gris;
        const hayCero = tieneCero(caja);
        const activo = !!caja.nodo && hayCero;
        const d = `M62 ${y + 37}H34`;
        return (
          <g key={caja.caja}>
            <path className={`${styles.wb} ${activo ? '' : styles.wo}`} d={d} />
            {activo && <path className={styles.pulseh} d={d} style={{ animationDelay: `${((k * 0.3) % 1.2).toFixed(2)}s` }} />}
            <rect x="59" y={y + 32} width="5" height="10" fill={activo ? '#0D2B38' : '#7D94A3'} />
            <circle cx="34" cy={y + 37} r="5.5" fill={activo ? '#12DCEE' : '#E8EEF3'} stroke={activo ? '#0D2B38' : '#6D8797'} strokeWidth="2" />
            <g className={styles.caja} tabIndex={0} role="link" aria-label={`Abrir caja ${caja.caja}`} transform={`translate(62,${y})`} onClick={abrir} onKeyDown={abrirConTeclado(abrir)}>
              <polygon points={`280,0 289,9 289,${h + 9} 280,${h}`} fill={p.lado} />
              <polygon points={`0,${h} 9,${h + 9} 289,${h + 9} 280,${h}`} fill={p.base} />
              <rect width="280" height={h} fill={p.cuerpo} stroke={p.borde} strokeWidth="1.5" />
              <rect width="280" height="26" fill={p.cab} />
              <rect y="26" width="280" height="18" fill={p.franja} />
              <path d="M0 26H280" stroke={p.borde} strokeWidth=".8" opacity=".6" />
              <rect width="280" height="2.5" fill={p.tope} />
              <text x="10" y="19" className={styles.mono15} fill="#0D2B38">
                {caja.caja}
              </text>
              <circle cx="16" cy="35" r="4.5" fill={marcha ? VERDE : GRIS_PUNTO} stroke="#0D2B38" strokeWidth="1" />
              <text x="26" y="39" fontSize="11.5" fontWeight="600" fill="#1F4556">
                {caja.nodo ? `Nodo ${caja.caja}` : 'Sin nodo asignado'}
              </text>
              {caja.puntos.map((t, i) => {
                const cx = 6 + 136 * (i % 2);
                const cy = 48 + 70 * Math.floor(i / 2);
                return (
                  <g key={t.punto}>
                    <rect x={cx} y={cy} width="132" height="64" fill={p.celda} stroke="#072A35" />
                    {!caja.nodo && <rect x={cx} y={cy} width="132" height="64" fill="url(#vx-hat)" />}
                    <text x={cx + 7} y={cy + 14} className={styles.mono12b} fill="#fff">
                      {t.cero ?? '—'}
                    </text>
                    <circle cx={cx + 12} cy={cy + 25} r="4.5" fill={t.sonda ? VERDE : ROJO} />
                    <text x={cx + 22} y={cy + 29} fontSize="11" fill="#D7EBF1">
                      {t.sonda ? 'sonda' : 'sin sonda'}
                      {t.sonda && <title>{romCorto(t.sonda.rom)}</title>}
                    </text>
                    <MarcaPunto caja={caja} punto={t} x={cx + 6} y={cy + 38} onPendientes={onPendientes} />
                  </g>
                );
              })}
            </g>
          </g>
        );
      })}
    </svg>
  );
}
