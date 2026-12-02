import { Fragment, useEffect, useRef, useState } from 'react';
import { TAM_PAGINA } from './registro.service';
import type { AreaRegistro, FilaRegistro } from './registro.service';
import { useRegistro } from './useRegistro';
import { AREAS, NOMBRE_AREA, TEXTO_RESULTADO, cambiosDeValores, diaColombia, horaColombia, textoAccion, textoDia, textoDonde, textoUtc } from './textos';
import styles from './registro.module.css';

/** Usuario; sin usuario: "Sistema" si fue automático, "Desconocido" si fue una persona (p. ej. usuario que no existe) */
const quienDe = (f: FilaRegistro) => f.usuario ?? (f.origen === 'AUTOMATICO' ? 'Sistema' : 'Desconocido');

const CLASE_RESULTADO = { EXITO: styles.exito, FALLO: styles.fallo, DENEGADO: styles.denegado };

function Detalle({ f }: { f: FilaRegistro }) {
  const cambios = cambiosDeValores(f);
  const manual = f.origen !== 'AUTOMATICO';
  const quien = quienDe(f);
  return (
    <tr className={styles.det}>
      <td colSpan={7}>
        <div className={styles.g}>
          <div>
            {cambios.length > 0 ? (
              <table className={styles.cmp}>
                <thead>
                  <tr>
                    <th>Qué cambió</th>
                    <th>Antes</th>
                    <th />
                    <th>Después</th>
                  </tr>
                </thead>
                <tbody>
                  {cambios.map((c) => (
                    <tr key={c.clave}>
                      <td>{c.clave}</td>
                      <td>
                        <span className={styles.antes}>{c.antes}</span>
                      </td>
                      <td className={styles.arrow}>→</td>
                      <td>
                        <span className={styles.despues}>{c.despues}</span>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            ) : (
              <div className={styles.ar}>Este hecho no cambia ningún valor.</div>
            )}
            {manual && f.detalle && (
              <div className={styles.ar} style={{ marginTop: 8 }}>
                {f.detalle}
              </div>
            )}
          </div>
          <dl className={styles.meta}>
            <dt>Lo hizo</dt>
            <dd>
              {manual ? `${quien}, el ${textoDia(diaColombia(f.fecha))} a las ${horaColombia(f.fecha)}` : `El sistema, solo, a las ${horaColombia(f.fecha)}`}
            </dd>
            {manual ? (
              <>
                <dt>Por qué</dt>
                <dd>{f.motivo ? <div className={styles.nota}>{f.motivo}</div> : <span className={styles.ar}>Sin nota (ingreso o acción sin cambio de valores)</span>}</dd>
              </>
            ) : (
              <>
                <dt>Regla aplicada</dt>
                <dd>{f.detalle || '—'}</dd>
                {f.motivo && (
                  <>
                    <dt>Nota</dt>
                    <dd>
                      <div className={styles.nota}>{f.motivo}</div>
                    </dd>
                  </>
                )}
              </>
            )}
            <dt>Código estable</dt>
            <dd className={styles.mono}>
              {f.accion} · {f.area ?? '—'}
            </dd>
            <dt>Guardado en la base (UTC)</dt>
            <dd className={styles.mono}>{textoUtc(f.fecha)}</dd>
          </dl>
        </div>
      </td>
    </tr>
  );
}

/**
 * Pestaña "Registro de cambios" de la consola (boceto R8, sin clave): todo lo que se modificó en el sistema,
 * por una persona o en automático. Filtros por área y por días; horas en Colombia. Solo lectura.
 */
export function RegistroCambiosPage() {
  const r = useRegistro();
  const [abierta, setAbierta] = useState<string | null>(null);
  const cabeza = useRef<HTMLTableSectionElement>(null);
  const [altoCabeza, setAltoCabeza] = useState(31);

  useEffect(() => {
    const h = cabeza.current?.offsetHeight;
    if (h) setAltoCabeza(h);
  }, [r.filas.length]);

  const restantes = Math.max(0, r.contadores.cambios - r.filas.length);
  const botones: ['' | AreaRegistro, string, number][] = [['', 'Todo', r.porArea.todo], ...AREAS.map(([k, n]) => [k, n, r.porArea[k]] as ['' | AreaRegistro, string, number])];
  const limpiar = () => {
    setAbierta(null);
    r.limpiar();
  };

  let ultimoDia = '';
  const filas = r.filas.map((f) => {
    const dia = diaColombia(f.fecha);
    const separador = dia !== ultimoDia;
    ultimoDia = dia;
    const manual = f.origen !== 'AUTOMATICO';
    return (
      <Fragment key={f.id}>
        {separador && (
          <tr className={styles.dia}>
            <td colSpan={7}>{textoDia(dia)}</td>
          </tr>
        )}
        <tr className={`${styles.fila} ${abierta === f.id ? styles.abierta : ''}`} onClick={() => setAbierta(abierta === f.id ? null : f.id)} aria-expanded={abierta === f.id}>
          <td className={styles.mono}>{horaColombia(f.fecha)}</td>
          <td>{textoAccion(f.accion, f.resultado)}</td>
          <td className={`${styles.hm} ${styles.ar}`}>{f.area ? NOMBRE_AREA[f.area] : '—'}</td>
          <td className={styles.mono}>{textoDonde(f)}</td>
          <td>{quienDe(f)}</td>
          <td>
            <span className={`${styles.tag} ${manual ? styles.man : styles.aut}`}>{manual ? 'Manual' : 'Automático'}</span>
          </td>
          <td className={CLASE_RESULTADO[f.resultado]}>{TEXTO_RESULTADO[f.resultado]}</td>
        </tr>
        {abierta === f.id && <Detalle f={f} />}
      </Fragment>
    );
  });

  return (
    <main className={styles.reg} style={{ ['--thh' as string]: `${altoCabeza}px` }}>
      <div className={styles.cab}>
        <h1>Registro de cambios</h1>
        <div className={styles.areas} role="group" aria-label="Área">
          {botones.map(([k, n, c]) => (
            <button
              key={k || 'todo'}
              type="button"
              className={r.area === k ? styles.on : undefined}
              aria-pressed={r.area === k}
              onClick={() => {
                setAbierta(null);
                r.setArea(k);
              }}
            >
              {n}
              <small>{c}</small>
            </button>
          ))}
        </div>
      </div>
      <p className={styles.sub}>Todo lo que se modificó en el sistema, por una persona o en automático.</p>

      <div className={styles.fgrid}>
        <label className={styles.f}>
          Desde
          <input type="date" value={r.desde} max={r.hasta || undefined} onChange={(e) => r.setDesde(e.target.value)} />
        </label>
        <label className={styles.f}>
          Hasta
          <input type="date" value={r.hasta} min={r.desde || undefined} onChange={(e) => r.setHasta(e.target.value)} />
        </label>
        <button type="button" className={styles.btn} onClick={limpiar}>
          Limpiar filtros
        </button>
        <div className={styles.c1}>
          <span className={styles.chip}>
            Manuales: <b>{r.contadores.manuales}</b>
          </span>
          <span className={styles.chip}>
            Cambios: <b>{r.contadores.cambios}</b>
          </span>
        </div>
        <div className={styles.c2}>
          <span className={`${styles.chip} ${styles.bad}`}>
            Fallos o negados: <b>{r.contadores.fallos}</b>
          </span>
        </div>
        <div className={styles.c3}>
          <span className={styles.chip}>
            Automáticos: <b>{r.contadores.automaticos}</b>
          </span>
        </div>
      </div>

      {r.error && (
        <p className={styles.error} role="alert">
          {r.error}
        </p>
      )}

      <div className={styles.tw}>
        <table className={styles.tabla}>
          <thead ref={cabeza}>
            <tr>
              <th style={{ width: 92 }}>Hora</th>
              <th>Qué pasó</th>
              <th className={styles.hm}>Área</th>
              <th>Dónde</th>
              <th>Quién</th>
              <th>Cómo</th>
              <th>Resultado</th>
            </tr>
          </thead>
          <tbody>
            {r.cargando && r.filas.length === 0 && !r.error ? (
              <tr>
                <td colSpan={7} className={styles.vacio}>
                  Cargando…
                </td>
              </tr>
            ) : r.filas.length === 0 ? (
              !r.error && (
                <tr>
                  <td colSpan={7} className={styles.vacio}>
                    Nada coincide con estos filtros.
                  </td>
                </tr>
              )
            ) : (
              filas
            )}
          </tbody>
        </table>
      </div>
      <div className={styles.more}>
        {restantes > 0 ? (
          <button type="button" className={styles.btn} disabled={r.cargandoMas} onClick={r.masFilas}>
            {r.cargandoMas ? 'Cargando…' : `Mostrar ${TAM_PAGINA} más (${restantes} restantes)`}
          </button>
        ) : (
          r.filas.length > 0 && <span className={styles.ar}>Fin de la lista · {r.contadores.cambios} cambios</span>
        )}
      </div>
    </main>
  );
}
