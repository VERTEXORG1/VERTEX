import { codigoEstado, TEXTO_ESTADO } from './formato';
import type { Lote } from './produccion.service';
import styles from './produccion.module.css';

/** Insignia del estado del lote (6 estados, dec. 118); «En transición» en azul, no es un error */
export function EtiquetaEstado({ lote }: { lote: Pick<Lote, 'estado' | 'estado_codigo'> }) {
  const c = codigoEstado(lote);
  return (
    <span className={`${styles.tag} ${styles[`t${c}`]}`} title={c === 'EN_TRANSICION' ? 'Lote abierto que nació en un mes anterior' : undefined}>
      {TEXTO_ESTADO[c]}
    </span>
  );
}
