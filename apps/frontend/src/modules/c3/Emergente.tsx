import { useEffect } from 'react';
import type { ReactNode } from 'react';
import styles from './c3.module.css';

/** Ventana emergente común: se cierra con clic afuera o con Esc */
export function Emergente({ titulo, onCerrar, children }: { titulo: string; onCerrar: () => void; children: ReactNode }) {
  useEffect(() => {
    const alTeclear = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.stopPropagation();
        onCerrar();
      }
    };
    window.addEventListener('keydown', alTeclear, true);
    return () => window.removeEventListener('keydown', alTeclear, true);
  }, [onCerrar]);
  return (
    <div className={styles.velo} data-testid="emergente-velo" onMouseDown={(e) => e.target === e.currentTarget && onCerrar()}>
      <div className={styles.caja} role="dialog" aria-modal="true" aria-label={titulo}>
        <div className={styles.tt}>{titulo}</div>
        {children}
      </div>
    </div>
  );
}
