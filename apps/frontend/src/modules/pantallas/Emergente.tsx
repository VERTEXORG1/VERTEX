import { useRef } from 'react';
import type { ReactNode } from 'react';
import { useCierraAfuera } from './useCierraAfuera';
import styles from './pantallas.module.css';

/** Ventana emergente común: se cierra con su X, con clic en el velo o en cualquier parte fuera de ella, o con Esc */
export function Emergente({ titulo, onCerrar, children }: { titulo: string; onCerrar: () => void; children: ReactNode }) {
  const caja = useRef<HTMLDivElement>(null);
  useCierraAfuera(true, onCerrar, () => caja.current);
  return (
    <div className={styles.velo} data-testid="emergente-velo">
      <div ref={caja} className={styles.caja} role="dialog" aria-modal="true" aria-label={titulo}>
        <button type="button" className={styles.fx} onClick={onCerrar} aria-label="Cerrar" title="Cerrar (Esc)">
          ✕
        </button>
        <div className={styles.tt}>{titulo}</div>
        {children}
      </div>
    </div>
  );
}
