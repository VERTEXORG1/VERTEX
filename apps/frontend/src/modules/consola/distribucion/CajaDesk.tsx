import { romCorto } from '../formato';
import { enFuncionamiento } from '../pendientes';
import type { Caja } from '../planta.types';
import { MarcaPunto } from './MarcaPunto';
import type { AlPendientes } from './MarcaPunto';
import { abrirConTeclado, GRIS_PUNTO, PALETA, ROJO, VERDE } from './paleta';
import styles from '../d4.module.css';

interface CajaDeskProps {
  caja: Caja;
  x: number;
  w: number;
  onAbrir: (caja: Caja, activar?: boolean) => void;
  onPendientes: AlPendientes;
}

/** Caja deshabilitada: fantasma gris claro con borde punteado, su código y la acción "Activar" (sin cables hacia la cinta) */
function CajaFantasma({ caja, x, onAbrir }: Pick<CajaDeskProps, 'caja' | 'x' | 'onAbrir'>) {
  const activar = () => onAbrir(caja, true);
  return (
    <g transform={`translate(${x},44)`} role="group" aria-label={`Caja ${caja.caja} deshabilitada`}>
      <rect width="224" height="140" fill="#EEF2F5" stroke="#8FA3B0" strokeWidth="1.5" strokeDasharray="6 5" />
      <text x="112" y="44" textAnchor="middle" className={styles.mono15} fill="#5C7686">
        {caja.caja}
      </text>
      <text x="112" y="68" textAnchor="middle" fontSize="12" fill="#5C7686">
        Deshabilitada
      </text>
      <g className={styles.activar} tabIndex={0} role="button" aria-label={`Activar caja ${caja.caja}`} onClick={activar} onKeyDown={abrirConTeclado(activar)}>
        <rect x="62" y="86" width="100" height="28" rx="3" />
        <text x="112" y="105" textAnchor="middle">
          Activar
        </text>
      </g>
    </g>
  );
}

/** Caja 2.5D del cuadro A (escritorio): activa e interactiva, o fantasma si está deshabilitada */
export function CajaDesk({ caja, x, w, onAbrir, onPendientes }: CajaDeskProps) {
  if (!caja.activa) return <CajaFantasma caja={caja} x={x} onAbrir={onAbrir} />;
  const abrir = () => onAbrir(caja);
  const p = caja.nodo ? PALETA.nodo : PALETA.gris;
  const marcha = enFuncionamiento(caja);
  return (
    <g className={styles.caja} tabIndex={0} role="link" aria-label={`Abrir caja ${caja.caja}`} transform={`translate(${x},44)`} onClick={abrir} onKeyDown={abrirConTeclado(abrir)}>
      <polygon points={`${w},0 ${w + 9},9 ${w + 9},149 ${w},140`} fill={p.lado} />
      <polygon points={`0,140 9,149 ${w + 9},149 ${w},140`} fill={p.base} />
      <rect width={w} height="140" fill={p.cuerpo} stroke={p.borde} strokeWidth="1.5" />
      <rect width={w} height="30" fill={p.cab} />
      <rect y="30" width={w} height="20" fill={p.franja} />
      <path d={`M0 30H${w}`} stroke={p.borde} strokeWidth=".8" opacity=".6" />
      <rect y="0" width={w} height="2.5" fill={p.tope} />
      <text x="12" y="21" className={styles.mono15} fill="#0D2B38">
        {caja.caja}
      </text>
      <circle cx="18" cy="40" r="5" fill={marcha ? VERDE : GRIS_PUNTO} stroke="#0D2B38" strokeWidth="1" />
      <text x="29" y="44.5" fontSize="12" fontWeight="600" fill="#1F4556">
        {caja.nodo ? `Nodo ${caja.caja}` : 'Sin nodo asignado'}
        <title>{caja.nodo ? (marcha ? 'En funcionamiento' : 'Nodo sin ningún CERO conectado') : 'La caja no tiene nodo'}</title>
      </text>
      {caja.puntos.length === 0 && (
        <text x="16" y="85" fontSize="11" fill="#37576A">
          Sin puntos
        </text>
      )}
      {caja.puntos.map((t, i) => {
        const cx = 8 + 108 * i;
        return (
          <g key={t.punto}>
            <rect x={cx} y="54" width="100" height="80" fill={p.celda} stroke="#072A35" />
            {!caja.nodo && <rect x={cx} y="54" width="100" height="80" fill="url(#vx-hat)" />}
            <text x={cx + 8} y="68" fontSize="11" fill="#A9C9D3">
              {`P${t.punto} · ${t.inversor?.modelo ?? 'sin inversor'}`}
            </text>
            <text x={cx + 8} y="85" className={styles.mono13} fill="#fff">
              {t.cero ?? '—'}
            </text>
            <circle cx={cx + 13} cy="96" r="4.5" fill={t.sonda ? VERDE : ROJO} />
            <text x={cx + 23} y="100" fontSize="11" fill="#D7EBF1">
              {t.sonda ? 'sonda' : 'sin sonda'}
              {t.sonda && <title>{romCorto(t.sonda.rom)}</title>}
            </text>
            <MarcaPunto caja={caja} punto={t} x={cx + 6} y={108} onPendientes={onPendientes} />
          </g>
        );
      })}
    </g>
  );
}
