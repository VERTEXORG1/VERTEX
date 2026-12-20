import { useState } from 'react';
import { fechaHoraColombia } from '../fechaColombia';
import { formatearHora } from '../../../shared/hora/horaColombia';
import { ColumnaMarco, FilaColumna, SIN_MARCO, TituloColumna } from '../MarcoL';
import type { Marco } from '../MarcoL';
import { DialogoClasificar } from './DialogoClasificar';
import { TEXTO_TIPO, textoMotivo } from './cambiosEstado.service';
import type { CambioEstado, ListaCambios } from './cambiosEstado.service';
import styles from '../d4.module.css';

/* La pestaña «Interrupciones» (lista.interrupciones, tipo Interrupcion) no se muestra: se conserva el tipo y el dato, sin UI. */
type Pestana = 'pendientes' | 'historial' | 'cortes';

interface Props {
  lista: ListaCambios | null;
  error: string;
  onRecargar: () => void;
  /** Hora en que llegó la última lista (se muestra «Actualizado hh:mm») */
  actualizado?: Date | null;
  /** Marco en «L»: recibe la columna y el cuerpo de esta pantalla */
  marco?: Marco;
  onLogout?: () => void;
}

const horaLocal = (f: Date) => formatearHora(f);

const TITULO: Record<Pestana, string> = { pendientes: 'Cambios de estado · Pendientes', historial: 'Cambios de estado · Historial', cortes: 'Cambios de estado · Cortes de energía' };

const donde = (c: CambioEstado) => (c.caja ? `${c.caja} · punto ${c.inversor_num}` : '—');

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
export function CambiosEstadoPage({ lista, error, onRecargar, actualizado = null, marco = SIN_MARCO, onLogout = () => undefined }: Props) {
  const [pestana, setPestana] = useState<Pestana>('pendientes');
  const [clasificando, setClasificando] = useState<CambioEstado | null>(null);

  const columna = (
    <ColumnaMarco etiqueta="Cambios de estado" onLogout={onLogout}>
      <TituloColumna>Cambios de estado</TituloColumna>
      {(
        [
          ['pendientes', 'Pendientes', lista?.pendientes.length ?? 0],
          ['historial', 'Historial', lista?.historial.length ?? 0],
          ['cortes', 'Cortes de energía', lista?.cortes.length ?? 0],
        ] as [Pestana, string, number][]
      ).map(([p, texto, n]) => (
        <FilaColumna key={p} texto={texto} cuenta={n} activa={pestana === p} alta={p === 'pendientes'} onClick={() => setPestana(p)} />
      ))}
    </ColumnaMarco>
  );

  if (!lista) {
    return marco(
      columna,
      <p className={styles.nota} style={{ padding: 16 }} role={error ? 'alert' : undefined}>
        {error || 'Cargando…'}
      </p>,
    );
  }

  return marco(
    columna,
    <div className={styles.cambios}>
      <div className={styles.cambiosCab}>
        <h2>{TITULO[pestana]}</h2>
        {actualizado && (
          <span className={styles.actualizado} title="La lista se actualiza sola cada 5 minutos">
            Actualizado {horaLocal(actualizado)}
          </span>
        )}
        <p className={styles.nota}>
          Se revisa cada 5 min. Aviso si un punto pasa más de {lista.clave_min} min sin datos. Última lectura de la planta:{' '}
          {fechaHoraColombia(lista.referencia)} (hora de Colombia).
        </p>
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
                  <th>CAJA · PUNTO</th>
                  <th>QUÉ PASÓ</th>
                  <th>ÚLTIMA LECTURA</th>
                  <th>DETECTADO</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {lista.pendientes.map((c) => (
                  <tr key={c.cambio_num}>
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
                  <th>CAJA · PUNTO</th>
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
                  <tr key={c.cambio_num}>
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
    </div>,
  );
}
