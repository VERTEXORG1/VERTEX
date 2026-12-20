import styles from '../d4.module.css';

interface DisponiblesProps {
  /** Códigos de los CEROS sin punto, ya ordenados */
  ceros: string[];
}

/** Último bloque de la Distribución: los CEROS disponibles (sin caja, punto ni línea), con la cabecera de una línea */
export function Disponibles({ ceros }: DisponiblesProps) {
  if (ceros.length === 0) return null;
  return (
    <section className={styles.disponibles} id="vx-disponibles" aria-label="CEROS disponibles">
      <header className={styles.dispCab}>
        <span className={styles.dispRotulo}>GRUPO</span>
        <span className={styles.dispTitulo}>Disponibles</span>
        <span className={styles.dispCuenta}>{`${ceros.length} ${ceros.length === 1 ? 'CERO' : 'CEROS'}`}</span>
      </header>
      <ul className={styles.dispLista}>
        {ceros.map((c) => (
          <li key={c} className={styles.dispCero}>
            {c}
          </li>
        ))}
      </ul>
    </section>
  );
}
