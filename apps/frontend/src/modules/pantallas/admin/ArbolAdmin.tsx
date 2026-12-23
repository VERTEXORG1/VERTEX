import { useState } from 'react';
import type { CSSProperties } from 'react';
import { AREAS, NOMBRE_AREA } from '../../consola/registro/textos';
import { puedeVerConsola } from '../../consola/puedeVerConsola';
import { useBackend } from '../../dashboard/useBackend';
import { useAdmin, SUBVISTAS } from './adminContext';
import { fetchCatalogoTablas } from './pantallaAdmin.service';
import styles from '../pantallas.module.css';
import a from './admin.module.css';
import { Fecha } from '../produccion/FechaHora';

const nivel = (n: number) => ({ '--nivel': n }) as CSSProperties;

/** Columna izquierda de la pestaña Administración: subvistas y, bajo Registros y Tablas, sus hijos con sangría por nivel */
export function ArbolAdmin() {
  const { sub, setSub, registro: r, tabla, setTabla } = useAdmin();
  // Apertura por clic en nombre o flecha; sin clic, abierto el nodo de la subvista actual (y el sector de la tabla elegida).
  // Hacer clic fuera no cierra nada, y al cambiar de subvista la anterior conserva su estado.
  const [forzado, setForzado] = useState<Record<string, boolean>>({});
  const estaAbierto = (k: string, porDefecto: boolean) => forzado[k] ?? porDefecto;
  const poner = (k: string, v: boolean) => setForzado((p) => ({ ...p, [k]: v }));
  const cat = useBackend(sub === 'tablas' || forzado.tablas ? 'adm|tablas' : null, () => fetchCatalogoTablas());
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
          const hijos = clave === 'registro' || clave === 'tablas';
          const abierto = hijos && estaAbierto(clave, on);
          return (
            <div key={clave}>
              <button
                type="button"
                className={`${styles.tr} ${on && !(clave === 'registro' && r.area) ? styles.on : ''} ${abierto ? styles.op : ''}`}
                aria-current={on ? 'page' : undefined}
                aria-expanded={hijos ? abierto : undefined}
                onClick={() => {
                  if (!on) {
                    // la subvista que se deja conserva su estado abierto/cerrado
                    if (sub === 'registro' || sub === 'tablas') poner(sub, estaAbierto(sub, true));
                    setSub(clave);
                    if (clave === 'registro') r.setArea('');
                    if (hijos) poner(clave, true);
                  } else if (hijos) {
                    poner(clave, !abierto);
                  }
                }}
              >
                <span className={styles.tw}>{hijos ? '▶' : ''}</span>
                <span className={styles.lb}>{texto}</span>
                {clave === 'registro' && <span className={styles.n}>{r.porArea.todo}</span>}
              </button>
              {clave === 'tablas' && abierto && (
                <div className={a.grupo} style={nivel(0)}>
                  {sectores.map((sec) => {
                    const k = `sec:${sec.codigo}`;
                    const ab = estaAbierto(k, sec.tablas.some((t) => t.tabla === sel));
                    return (
                      <div key={sec.codigo}>
                        <button
                          type="button"
                          className={`${styles.tr} ${a.niv} ${ab ? styles.op : ''}`}
                          style={nivel(1)}
                          aria-expanded={ab}
                          onClick={() => {
                            if (!ab && sec.tablas[0]) setTabla(sec.tablas[0].tabla);
                            poner(k, !ab);
                          }}
                        >
                          <span className={styles.tw}>▶</span>
                          <span className={styles.lb}>{sec.nombre}</span>
                          <span className={styles.n}>{sec.tablas.length}</span>
                        </button>
                        {ab && (
                          <div className={a.grupo} style={nivel(1)}>
                            {sec.tablas.map((t) => (
                              <button key={t.tabla} type="button" className={`${styles.tr} ${a.niv} ${a.nodoMono} ${t.tabla === sel ? styles.on : ''}`} style={nivel(2)} aria-pressed={t.tabla === sel} onClick={() => setTabla(t.tabla)}>
                                <span className={styles.tw} />
                                <span className={styles.lb}>{t.tabla}</span>
                              </button>
                            ))}
                          </div>
                        )}
                      </div>
                    );
                  })}
                </div>
              )}
              {clave === 'registro' && abierto && (
                <>
                  <div className={a.grupo} style={nivel(0)}>
                    {AREAS.map(([k]) => (
                      <button key={k} type="button" className={`${styles.tr} ${a.niv} ${r.area === k ? styles.on : ''}`} style={nivel(1)} aria-pressed={r.area === k} onClick={() => r.setArea(k)}>
                        <span className={styles.tw} />
                        <span className={styles.lb}>{NOMBRE_AREA[k]}</span>
                        <span className={styles.n}>{r.porArea[k]}</span>
                      </button>
                    ))}
                  </div>
                  <div className={a.fechas}>
                    <label>
                      Desde
                      <Fecha etiqueta="Desde" lleno valor={r.desde} max={r.hasta || undefined} onCambio={r.setDesde} />
                    </label>
                    <label>
                      Hasta
                      <Fecha etiqueta="Hasta" lleno valor={r.hasta} min={r.desde || undefined} onCambio={r.setHasta} />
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
