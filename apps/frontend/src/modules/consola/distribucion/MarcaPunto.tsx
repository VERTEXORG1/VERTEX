import type { KeyboardEvent, MouseEvent } from 'react';
import { pendientesPunto } from '../pendientes';
import type { Caja, Punto } from '../planta.types';
import styles from '../d4.module.css';

/** Pedido de abrir el globo de pendientes de un punto (el elemento sirve para colocarlo) */
export type AlPendientes = (caja: Caja, punto: Punto, el: Element) => void;

interface MarcaPuntoProps {
  caja: Caja;
  punto: Punto;
  x: number;
  y: number;
  onPendientes: AlPendientes;
}

/**
 * Marca de cada punto. Con pendientes: "Pendiente", gris que late hacia un rojo suave, y es un botón que abre el globo con la lista.
 * Sin pendientes: "Sin eventos", gris y quieta.
 */
export function MarcaPunto({ caja, punto, x, y, onPendientes }: MarcaPuntoProps) {
  const pendientes = pendientesPunto(punto);
  if (pendientes.length === 0) {
    return (
      <g transform={`translate(${x},${y})`}>
        <rect width="93" height="18" rx="3" fill="#9FB2BF" />
        <use href="#i-sin" x="5" y="3" width="12" height="12" style={{ color: '#0E2530' }} />
        <text x="21" y="13" fontSize="11" fontWeight="700" fill="#0E2530">
          Sin eventos
        </text>
      </g>
    );
  }
  const abrir = (e: MouseEvent | KeyboardEvent) => {
    e.stopPropagation();
    onPendientes(caja, punto, e.currentTarget);
  };
  return (
    <g
      className={styles.marcaPend}
      data-pend="1"
      transform={`translate(${x},${y})`}
      role="button"
      tabIndex={0}
      aria-haspopup="dialog"
      aria-label={`Pendientes de T${punto.punto} en ${caja.caja}: ${pendientes.length}`}
      onClick={abrir}
      onKeyDown={(e) => {
        if (e.key === 'Enter' || e.key === ' ') {
          e.preventDefault();
          abrir(e);
        }
      }}
    >
      <rect className={styles.marcaRect} width="93" height="18" rx="3" />
      <use href="#i-sin" x="5" y="3" width="12" height="12" style={{ color: '#0E2530' }} />
      <text x="21" y="13" fontSize="11" fontWeight="700" fill="#0E2530">
        Pendiente
      </text>
    </g>
  );
}
