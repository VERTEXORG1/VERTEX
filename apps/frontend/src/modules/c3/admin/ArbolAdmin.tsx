import { AREAS, NOMBRE_AREA } from '../../consola/registro/textos';
import { puedeVerConsola } from '../../consola/puedeVerConsola';
import { useBackend } from '../../dashboard/useBackend';
import { useAdmin, SUBVISTAS } from './adminContext';
import { fetchCatalogoTablas } from './adminC3.service';
import styles from '../c3.module.css';
import a from './admin.module.css';

/** Columna izquierda de la pestaña Administración: subvistas y, bajo Registros, las áreas con su número */
export function ArbolAdmin() {
  const { sub, setSub, registro: r, tabla, setTabla } = useAdmin();
  const cat = useBackend(sub === 'tablas' ? 'adm|tablas' : null, () => fetchCatalogoTablas());
  const sectores = cat.status === 'data' ? cat.data : [];
  const sel = tabla ?? sectores[0]?.tablas[0]?.tabla ?? null;
  return (
    <div className={styles.colsc}>
      <div className={styles.th}>
        <span>Administración</span>
      </div>
      <div className={styles.tree} role="tree" aria-label="Administración">
        {SUBVISTAS.filter((v) => v.clave !== 'planta' || puedeVerConsola()).map(({ clave, texto }) => {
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
              {clave === 'tablas' && on && sectores.map((sec) => {
                const abierto = sec.tablas.some((t) => t.tabla === sel);
                return (
                  <div key={sec.codigo}>
                    <button type="button" className={`${styles.tr} ${a.nodoSub} ${abierto ? styles.op : ''}`} aria-expanded={abierto} onClick={() => sec.tablas[0] && setTabla(sec.tablas[0].tabla)}>
                      <span className={styles.tw}>▶</span>
                      <span className={styles.lb}>{sec.nombre}</span>
                      <span className={styles.n}>{sec.tablas.length}</span>
                    </button>
                    {abierto && sec.tablas.map((t) => (
                      <button key={t.tabla} type="button" className={`${styles.tr} ${a.nodoSub2} ${t.tabla === sel ? styles.on : ''}`} aria-pressed={t.tabla === sel} onClick={() => setTabla(t.tabla)}>
                        <span className={styles.tw} />
                        <span className={styles.lb}>{t.tabla}</span>
                      </button>
                    ))}
                  </div>
                );
              })}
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
