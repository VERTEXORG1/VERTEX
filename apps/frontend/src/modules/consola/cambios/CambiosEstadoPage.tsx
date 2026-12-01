import { useState } from 'react';
import { fechaHoraColombia } from '../fechaColombia';
import { DialogoClasificar } from './DialogoClasificar';
import { TEXTO_TIPO, textoMotivo } from './cambiosEstado.service';
import type { CambioEstado, ListaCambios } from './cambiosEstado.service';
import styles from '../d4.module.css';

type Pestana = 'pendientes' | 'historial' | 'cortes';

interface Props {
  lista: ListaCambios | null;
  error: string;
  onRecargar: () => void;
}

const donde = (c: CambioEstado) => (c.caja ? `${c.caja} · toma ${c.toma}` : '—');

function quien(c: CambioEstado) {
  if (c.clasificado_por === 'USUARIO') return `Usuario${c.clasificado_usuario ? ` (${c.clasificado_usuario})` : ''}`;
  if (c.clasificado_por === 'SISTEMA') return 'Sistema';
  return '—';
}

function cierre(c: CambioEstado) {
  if (c.estado !== 'CERRADO') return 'Abierto';
  if (c.tipo === 'REEMPLAZADO') return 'Sin alerta';
  const cuando = fechaHoraColombia(c.cerrado_en);
  return c.cerrado_por === 'SISTEMA' && !c.clasificado_por ? `Volvió a enviar · ${cuando}` : cuando;
}

function duracion(min: number | null) {
  if (min == null) return 'En curso';
  const m = Math.round(min);
  return m < 60 ? `${m} min` : `${Math.floor(m / 60)} h ${m % 60} min`;
}

/**
 * Pestaña "Cambios de estado" de la consola: Pendientes (prioridad alta arriba, botón "Clasificar"),
 * Historial (quién clasificó: usuario o sistema) y Cortes de energía. Horas en Colombia.
 */
export function CambiosEstadoPage({ lista, error, onRecargar }: Props) {
  const [pestana, setPestana] = useState<Pestana>('pendientes');
  const [clasificando, setClasificando] = useState<CambioEstado | null>(null);

  if (!lista) {
    return (
      <p className={styles.nota} style={{ padding: 16 }} role={error ? 'alert' : undefined}>
        {error || 'Cargando…'}
      </p>
    );
  }

  const pestanas: [Pestana, string, number][] = [
    ['pendientes', 'Pendientes', lista.pendientes.length],
    ['historial', 'Historial', lista.historial.length],
    ['cortes', 'Cortes de energía', lista.cortes.length],
  ];

  return (
    <div className={styles.cambios}>
      <div className={styles.cambiosCab}>
        <h2>Cambios de estado</h2>
        <button type="button" className={`${styles.btn} ${styles.s}`} onClick={onRecargar}>
          Revisar ahora
        </button>
        <p className={styles.nota}>
          Se revisa cada 5 min. Aviso si una toma pasa más de {lista.clave_min} min sin datos. Última lectura de la planta:{' '}
          {fechaHoraColombia(lista.referencia)} (hora de Colombia).
        </p>
      </div>
      <div className={styles.cambiosTabs} role="tablist">
        {pestanas.map(([p, texto, n]) => (
          <button key={p} type="button" role="tab" aria-selected={pestana === p} className={pestana === p ? styles.on : undefined} onClick={() => setPestana(p)}>
            {texto} <span className={`${styles.cuenta} ${p === 'pendientes' && n > 0 ? styles.cuentaAlta : ''}`}>{n}</span>
          </button>
        ))}
      </div>
      {error && (
        <p className={styles.error} role="alert">
          {error}
        </p>
      )}

      {pestana === 'pendientes' &&
        (lista.pendientes.length === 0 ? (
          <p className={styles.nota}>No hay cambios de estado pendientes.</p>
        ) : (
          <div className={styles.cambiosTabla}>
            <table className={styles.hist}>
              <thead>
                <tr>
                  <th>PRIORIDAD</th>
                  <th>CERO</th>
                  <th>CAJA · TOMA</th>
                  <th>QUÉ PASÓ</th>
                  <th>ÚLTIMA LECTURA</th>
                  <th>DETECTADO</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {lista.pendientes.map((c) => (
                  <tr key={c.cambio_id}>
                    <td>
                      <span className={c.prioridad === 'ALTA' ? styles.prioAlta : styles.prioNormal}>{c.prioridad === 'ALTA' ? 'Alta' : 'Normal'}</span>
                    </td>
                    <td className={styles.mono}>{c.cero}</td>
                    <td>{donde(c)}</td>
                    <td title={c.detalle ?? undefined}>{TEXTO_TIPO[c.tipo]}</td>
                    <td>{fechaHoraColombia(c.ultima_lectura)}</td>
                    <td>{fechaHoraColombia(c.detectado_en)}</td>
                    <td>
                      <button type="button" className={`${styles.btn} ${styles.pr} ${styles.s}`} onClick={() => setClasificando(c)}>
                        Clasificar
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ))}

      {pestana === 'historial' &&
        (lista.historial.length === 0 ? (
          <p className={styles.nota}>Todavía no hay cambios clasificados ni cerrados.</p>
        ) : (
          <div className={styles.cambiosTabla}>
            <table className={styles.hist}>
              <thead>
                <tr>
                  <th>CERO</th>
                  <th>CAJA · TOMA</th>
                  <th>QUÉ PASÓ</th>
                  <th>MOTIVO</th>
                  <th>CLASIFICADO POR</th>
                  <th>ÚLTIMA LECTURA</th>
                  <th>CIERRE</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {lista.historial.map((c) => (
                  <tr key={c.cambio_id}>
                    <td className={styles.mono}>{c.cero}</td>
                    <td>{donde(c)}</td>
                    <td title={c.detalle ?? undefined}>{TEXTO_TIPO[c.tipo]}</td>
                    <td>
                      {textoMotivo(c.motivo)}
                      {c.nota && <small className={styles.notaFila}>{c.nota}</small>}
                    </td>
                    <td>{quien(c)}</td>
                    <td>{fechaHoraColombia(c.ultima_lectura)}</td>
                    <td>{cierre(c)}</td>
                    <td>
                      {c.estado === 'CLASIFICADO' && (
                        <button type="button" className={`${styles.btn} ${styles.s}`} onClick={() => setClasificando(c)}>
                          Cambiar
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ))}

      {pestana === 'cortes' &&
        (lista.cortes.length === 0 ? (
          <p className={styles.nota}>Sin cortes de energía: nunca callaron todos los CEROS a la vez más de {lista.clave_min} min.</p>
        ) : (
          <div className={styles.cambiosTabla}>
            <table className={styles.hist}>
              <thead>
                <tr>
                  <th>INICIO</th>
                  <th>FIN</th>
                  <th>DURACIÓN</th>
                  <th>CEROS AFECTADOS</th>
                </tr>
              </thead>
              <tbody>
                {lista.cortes.map((c) => (
                  <tr key={c.corte_id}>
                    <td>{fechaHoraColombia(c.inicio)}</td>
                    <td>{c.fin ? fechaHoraColombia(c.fin) : '—'}</td>
                    <td>{duracion(c.duracion_min)}</td>
                    <td title={c.ceros ?? undefined}>{c.ceros_afectados}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ))}

      {clasificando && (
        <DialogoClasificar
          cambio={clasificando}
          onCancelar={() => setClasificando(null)}
          onListo={() => {
            setClasificando(null);
            onRecargar();
          }}
        />
      )}
    </div>
  );
}
