import { AREAS, NOMBRE_AREA } from '../../consola/registro/textos';
import { useAdmin, SUBVISTAS } from './adminContext';
import styles from '../c3.module.css';
import a from './admin.module.css';

/** Columna izquierda de la pestaña Administración: subvistas y, bajo Registros, las áreas con su número */
export function ArbolAdmin() {
  const { sub, setSub, registro: r } = useAdmin();
  return (
    <div className={styles.colsc}>
      <div className={styles.th}>
        <span>Administración</span>
      </div>
      <div className={styles.tree} role="tree" aria-label="Administración">
        {SUBVISTAS.map(({ clave, texto }) => {
          const on = sub === clave;
          return (
            <div key={clave}>
              <button
                type="button"
                className={`${styles.tr} ${on && !(clave === 'registro' && r.area) ? styles.on : ''} ${on && clave === 'registro' ? styles.op : ''}`}
                aria-current={on ? 'page' : undefined}
                onClick={() => {
                  setSub(clave);
                  if (clave === 'registro') r.setArea('');
                }}
              >
                <span className={styles.tw}>{clave === 'registro' ? '▶' : ''}</span>
                <span className={styles.lb}>{texto}</span>
                {clave === 'registro' && <span className={styles.n}>{r.porArea.todo}</span>}
              </button>
              {clave === 'registro' && on && (
                <>
                  {AREAS.map(([k]) => (
                    <button key={k} type="button" className={`${styles.tr} ${a.nodoSub} ${r.area === k ? styles.on : ''}`} aria-pressed={r.area === k} onClick={() => r.setArea(k)}>
                      <span className={styles.tw} />
                      <span className={styles.lb}>{NOMBRE_AREA[k]}</span>
                      <span className={styles.n}>{r.porArea[k]}</span>
                    </button>
                  ))}
                  <div className={a.fechas}>
                    <label>
                      Desde
                      <input type="date" value={r.desde} max={r.hasta || undefined} onChange={(e) => r.setDesde(e.target.value)} />
                    </label>
                    <label>
                      Hasta
                      <input type="date" value={r.hasta} min={r.desde || undefined} onChange={(e) => r.setHasta(e.target.value)} />
                    </label>
                    <button type="button" className={a.btn} onClick={r.limpiar}>
                      Limpiar filtros
                    </button>
                  </div>
                </>
              )}
            </div>
          );
        })}
      </div>
    </div>
  );
}
