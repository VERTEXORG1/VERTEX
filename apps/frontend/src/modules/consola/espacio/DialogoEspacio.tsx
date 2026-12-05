import { useCallback, useEffect, useId, useState } from 'react';
import type { FormEvent } from 'react';
import { DEMO_MODE } from '../../../shared/api';
import { Modal } from '../dialogos/Modal';
import d4 from '../d4.module.css';
import { compilarMes, descargar, guardarUmbral, LINEAS, leerCompilaciones, mesAnterior, UMBRALES } from './espacio.service';
import type { Compilacion, Espacio, TipoDescarga } from './espacio.service';
import { nombreMes, pct, resumenEspacio, tamano, textoLimite } from './formato';
import styles from './espacio.module.css';

interface Props {
  espacio: Espacio | null;
  onCerrar: () => void;
  /** Después de cambiar el umbral o compilar: vuelve a leer el espacio */
  onCambio: () => void;
}

const mensaje = (e: unknown) => (e instanceof Error ? e.message : 'No se pudo completar la operación.');
const valorUmbral = (v: number | null) => (v === null ? 'nunca' : String(v));

/** Ventana «Espacio y retención»: cifras, umbral de purga y meses compilados con sus descargas */
export function DialogoEspacio({ espacio, onCerrar, onCambio }: Props) {
  const id = useId();
  const [meses, setMeses] = useState<Compilacion[] | null>(null);
  const [errorMeses, setErrorMeses] = useState('');
  const [umbral, setUmbral] = useState<string>(valorUmbral(espacio?.umbralPct ?? null));
  const [motivo, setMotivo] = useState('');
  const [error, setError] = useState('');
  const [ok, setOk] = useState('');
  const [guardando, setGuardando] = useState(false);
  const [compilando, setCompilando] = useState(false);

  const cargarMeses = useCallback(async () => {
    try {
      setMeses(await leerCompilaciones());
      setErrorMeses('');
    } catch (e) {
      setErrorMeses(mensaje(e));
    }
  }, []);

  useEffect(() => {
    void cargarMeses();
  }, [cargarMeses]);

  const actual = valorUmbral(espacio?.umbralPct ?? null);
  const cambia = umbral !== actual;
  const mesPrevio = mesAnterior();
  const falta = meses !== null && !meses.some((m) => m.mes === mesPrevio);

  async function guardar(e: FormEvent) {
    e.preventDefault();
    if (!cambia || motivo.trim().length < 10 || guardando) return;
    setGuardando(true);
    setError('');
    setOk('');
    try {
      await guardarUmbral(umbral === 'nunca' ? null : Number(umbral), motivo.trim());
      setMotivo('');
      setOk('Umbral guardado. Quedó anotado en la auditoría.');
      onCambio();
    } catch (err) {
      setError(mensaje(err));
    } finally {
      setGuardando(false);
    }
  }

  async function compilar() {
    setCompilando(true);
    setError('');
    setOk('');
    try {
      await compilarMes(mesPrevio);
      setOk(`Se compiló ${nombreMes(mesPrevio)}.`);
      await cargarMeses();
      onCambio();
    } catch (err) {
      setError(mensaje(err));
    } finally {
      setCompilando(false);
    }
  }

  async function bajar(mes: string, linea: number, tipo: TipoDescarga) {
    setError('');
    try {
      await descargar(mes, linea, tipo);
    } catch (err) {
      setError(mensaje(err));
    }
  }

  return (
    <Modal
      rotulo="CONSOLA · ADMINISTRADOR"
      titulo="Espacio y retención"
      grande
      onCerrar={onCerrar}
      onEnviar={guardar}
      pie={
        <>
          <button type="button" className={d4.btn} onClick={onCerrar}>
            Cerrar
          </button>
          <button type="submit" className={`${d4.btn} ${d4.pr}`} disabled={DEMO_MODE || !cambia || motivo.trim().length < 10 || guardando}>
            {guardando ? 'Guardando…' : 'Guardar umbral'}
          </button>
        </>
      }
    >
      {espacio ? (
        <>
          <p className={styles.resumen} aria-label="Resumen del espacio">
            {resumenEspacio(espacio)}
          </p>
          <dl className={styles.cifras}>
            <div>
              <dt>Ocupado</dt>
              <dd>{pct(espacio.porcentaje)} %</dd>
            </div>
            <div>
              <dt>Datos</dt>
              <dd>{tamano(espacio.datosUsadosMb)}</dd>
            </div>
            <div>
              <dt>Log</dt>
              <dd>{tamano(espacio.logUsadosMb)}</dd>
            </div>
            <div>
              <dt>Capacidad</dt>
              <dd>{tamano(espacio.capacidadMb)}</dd>
            </div>
            <div>
              <dt>Disco libre</dt>
              <dd>{espacio.discoLibreMb === null ? 'Sin dato' : tamano(espacio.discoLibreMb)}</dd>
            </div>
            <div>
              <dt>Límite</dt>
              <dd>{espacio.limite === 'DISCO' ? 'Disco' : '10 GB por base'}</dd>
            </div>
          </dl>
          <p className={styles.nota}>
            La capacidad la limita {textoLimite(espacio)}. Última compilación: {espacio.ultimaCompilacion ? nombreMes(espacio.ultimaCompilacion.slice(0, 7)) : 'ninguna'}. Última purga:{' '}
            {espacio.ultimaPurgaUtc ? new Date(espacio.ultimaPurgaUtc).toLocaleString('es-CO', { timeZone: 'America/Bogota' }) : 'ninguna'}.
          </p>
        </>
      ) : (
        <p className={d4.lead}>Leyendo el espacio…</p>
      )}

      <fieldset className={d4.grupo}>
        <legend>PURGA AUTOMÁTICA</legend>
        <label htmlFor={`${id}-u`} className={d4.etiqueta}>
          Purgar cuando el espacio llegue a
        </label>
        <select id={`${id}-u`} className={d4.campo} value={umbral} onChange={(e) => setUmbral(e.target.value)} disabled={DEMO_MODE}>
          {UMBRALES.map((u) => (
            <option key={valorUmbral(u.valor)} value={valorUmbral(u.valor)}>
              {u.texto}
            </option>
          ))}
        </select>
        <p className={styles.nota}>Solo se borran las mediciones de meses ya compilados (el más antiguo primero). «Nunca» no purga nada.</p>
        <label htmlFor={`${id}-m`} className={d4.etiqueta}>
          Motivo (obligatorio, mínimo 10 caracteres)
        </label>
        <textarea id={`${id}-m`} className={d4.campo} rows={2} value={motivo} maxLength={400} onChange={(e) => setMotivo(e.target.value)} disabled={DEMO_MODE} />
        {DEMO_MODE && <p className={styles.nota}>En la demostración solo se puede consultar.</p>}
      </fieldset>

      {error && (
        <p className={d4.error} role="alert">
          {error}
        </p>
      )}
      {ok && (
        <p className={styles.ok} role="status">
          {ok}
        </p>
      )}

      <fieldset className={d4.grupo}>
        <legend>MESES COMPILADOS</legend>
        {errorMeses && (
          <p className={d4.error} role="alert">
            {errorMeses}
          </p>
        )}
        {meses === null && !errorMeses && <p className={styles.nota}>Leyendo los meses…</p>}
        {meses !== null && meses.length === 0 && <p className={styles.nota}>Todavía no hay meses compilados.</p>}
        <ul className={styles.meses}>
          {meses?.map((m) => (
            <li key={m.mes}>
              <div className={styles.mesTit}>
                <b>{nombreMes(m.mes)}</b>
                <span className={`${styles.estado} ${m.estado === 'PURGADO' ? styles.purgado : ''}`}>{m.estado === 'PURGADO' ? 'Purgado' : 'Compilado'}</span>
              </div>
              <small>
                {Number(m.filasDetalle).toLocaleString('es-CO')} mediciones → {Number(m.filasResumen).toLocaleString('es-CO')} horas resumidas
                {m.filasPurgadas ? ` · ${Number(m.filasPurgadas).toLocaleString('es-CO')} borradas` : ''}
              </small>
              <div className={styles.lineas}>
                {LINEAS.map((l) => {
                  return (
                    <span key={l} className={styles.linea}>
                      <b>Línea {l}</b>
                      <button type="button" className={`${d4.btn} ${d4.s}`} onClick={() => void bajar(m.mes, l, 'grafica.svg')} aria-label={`Descargar gráfica de la línea ${l}, ${nombreMes(m.mes)}`}>
                        Gráfica
                      </button>
                      <button type="button" className={`${d4.btn} ${d4.s}`} onClick={() => void bajar(m.mes, l, 'datos.csv')} aria-label={`Descargar datos de la línea ${l}, ${nombreMes(m.mes)}`}>
                        Datos
                      </button>
                    </span>
                  );
                })}
              </div>
            </li>
          ))}
        </ul>
        {falta && (
          <button type="button" className={`${d4.btn} ${d4.s}`} onClick={() => void compilar()} disabled={DEMO_MODE || compilando}>
            {compilando ? 'Compilando…' : `Compilar mes anterior (${nombreMes(mesPrevio)})`}
          </button>
        )}
      </fieldset>
    </Modal>
  );
}
