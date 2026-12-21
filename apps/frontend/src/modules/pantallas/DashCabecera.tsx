import type { ArbolData } from '../../contracts/arbol';
import type { DashEstado } from './dashEstado';
import { DVAR } from './dashComun';
import { CajaEquipo } from './CajaEquipo';
import styles from './dash.module.css';

/** Cabecera de la pestaña Dashboard: el contenedor de fechas › línea › equipo (CajaEquipo) y los 7 botones de variable (boceto C3) */
export function DashCabecera({ d, arbol }: { d: DashEstado; arbol: ArbolData | null }) {
  return (
    <div className={styles.dbtop}>
      <CajaEquipo arbol={arbol} permiteLargo />
      <div className={styles.dbvars} role="radiogroup" aria-label="Variable de la tendencia">
        {DVAR.map((x) => (
          <button
            key={x.id}
            type="button"
            role="radio"
            aria-checked={x.id === d.variable}
            className={`${styles.dbvb} ${x.id === d.variable ? styles.on : ''}`}
            title={`${x.n} (${x.u})`}
            onClick={() => d.setVariable(x.id)}
          >
            <i />
            <span>{x.corto}</span>
          </button>
        ))}
      </div>
    </div>
  );
}
