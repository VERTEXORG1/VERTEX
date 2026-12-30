import { useEffect, useRef } from 'react';
import { pendientesPunto } from '../pendientes';
import type { Caja, Punto } from '../planta.types';
import { Ico } from '../Iconos';
import styles from '../d4.module.css';

export interface GloboAbierto {
  caja: Caja;
  punto: Punto;
  el: Element;
}

interface GloboPendientesProps {
  abierto: GloboAbierto;
  onCerrar: () => void;
}

/** Globo con los pendientes de UN punto. Se cierra con la X, con un clic fuera, con Esc y al desplazarse la página */
export function GloboPendientes({ abierto, onCerrar }: GloboPendientesProps) {
  const ref = useRef<HTMLDivElement>(null);
  const { caja, punto, el } = abierto;
  const lista = pendientesPunto(punto);
  const r = el.getBoundingClientRect();
  const arriba = r.top > 190;
  const izq = Math.max(8, Math.min(r.left, (typeof window !== 'undefined' ? window.innerWidth : 1200) - 268));

  useEffect(() => {
    const cerrar = () => onCerrar();
    const alTeclear = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        cerrar();
        (el as HTMLElement | SVGElement).focus?.();
      }
    };
    const alPulsar = (e: Event) => {
      const t = e.target as Element | null;
      if (t && (ref.current?.contains(t) || t.closest?.('[data-pend]'))) return;
      cerrar();
    };
    document.addEventListener('keydown', alTeclear);
    document.addEventListener('mousedown', alPulsar);
    document.addEventListener('touchstart', alPulsar);
    window.addEventListener('scroll', cerrar, true);
    window.addEventListener('resize', cerrar);
    ref.current?.focus({ preventScroll: true });
    return () => {
      document.removeEventListener('keydown', alTeclear);
      document.removeEventListener('mousedown', alPulsar);
      document.removeEventListener('touchstart', alPulsar);
      window.removeEventListener('scroll', cerrar, true);
      window.removeEventListener('resize', cerrar);
    };
  }, [el, onCerrar]);

  return (
    <div
      ref={ref}
      className={`${styles.globo} ${arriba ? styles.globoArriba : styles.globoAbajo}`}
      style={{ left: izq, top: arriba ? r.top - 8 : r.bottom + 8 }}
      role="dialog"
      aria-label={`Pendientes del punto ${punto.punto} de ${caja.caja}`}
      tabIndex={-1}
    >
      <div className={styles.globoCab}>
        <b>{`${caja.caja} · T${punto.punto}`}</b>
        <button type="button" onClick={onCerrar} aria-label="Cerrar pendientes">
          <Ico n="x" size={12} />
        </button>
      </div>
      <ul>
        {lista.map((p) => (
          <li key={p}>{p}</li>
        ))}
      </ul>
    </div>
  );
}
