import { useEspacio } from '../consola/espacio/useEspacio';
import { fx } from './dashComun';
import type { BateriaVista } from './dashEstado';
import styles from './pantallas.module.css';

const C = 2 * Math.PI * 12;
const f1 = (n: number) => Math.round(n * 10) / 10;

/** Anillo de 32 px (boceto C3, dAnillo): arco de color según la fracción y texto al centro */
function Anillo({ frac, color, txt }: { frac: number; color: string; txt: string }) {
  return (
    <svg width="32" height="32" viewBox="0 0 32 32" aria-hidden="true">
      <circle cx="16" cy="16" r="12" fill="none" className={styles.anf} strokeWidth="3.5" />
      {frac > 0 && <circle cx="16" cy="16" r="12" fill="none" stroke={color} strokeWidth="3.5" strokeLinecap="round" strokeDasharray={`${f1(C * Math.min(frac, 1))} ${f1(C)}`} transform="rotate(-90 16 16)" />}
      <text x="16" y="19" textAnchor="middle" className={styles.ant}>{txt}</text>
    </svg>
  );
}

/** Disco: porcentaje usado de los 10 GB de la base (solo se monta para el administrador) */
export function AnilloDisco() {
  const { espacio } = useEspacio();
  const pct = espacio?.porcentaje ?? null;
  const col = pct === null ? 'var(--dim)' : pct >= 85 ? 'var(--err)' : pct >= 70 ? 'var(--warn)' : 'var(--dat)';
  const titulo = pct === null ? 'Espacio de la base: sin dato' : `Espacio de la base: ${fx(pct, 1)} % usado de 10 GB (${fx(100 - pct, 1)} % libre)`;
  return (
    <div className={styles.anillo} data-testid="anillo-disco" title={titulo}>
      <Anillo frac={pct === null ? 0 : pct / 100} color={col} txt={pct === null ? '–' : `${Math.round(pct)}%`} />
      <div>DISCO<br /><b className={styles.mono}>{pct === null ? '—' : `${fx(100 - pct, 0)} % libre`}</b></div>
    </div>
  );
}

/** Batería del ESP32 de la caja del CERO elegido (solo administrador, pestaña Dashboard) */
export function AnilloBateria({ b }: { b: BateriaVista }) {
  if (b.tipo === 'valor') {
    const col = b.pct <= 30 ? 'var(--err)' : b.pct <= 50 ? 'var(--warn)' : 'var(--ok)';
    return (
      <div className={styles.anillo} data-testid="anillo-bateria" title={`Batería del prototipo (NIVEL_BATERIA)${b.instante ? ` · ${new Date(b.instante).toLocaleString('es-CO', { timeZone: 'America/Bogota' })}` : ''} · aviso «Cargar o cambiar la batería» al 30 %`}>
        <Anillo frac={b.pct / 100} color={col} txt={String(Math.round(b.pct))} />
        <div>BATERÍA<br /><b className={styles.mono}>{fx(b.pct, 0)} %</b></div>
      </div>
    );
  }
  return (
    <div className={styles.anillo} data-testid="anillo-bateria" title={b.tipo === 'noaplica' ? b.motivo : 'Elige un CERO en el árbol'}>
      <Anillo frac={0} color="" txt="–" />
      <div>BATERÍA<br /><b>{b.tipo === 'noaplica' ? 'no aplica' : 'pendiente'}</b></div>
    </div>
  );
}
