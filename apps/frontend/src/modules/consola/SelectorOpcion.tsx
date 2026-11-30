import { useId, useState } from 'react';
import type { FormEvent } from 'react';
import { cambiarOpcion } from './consola.service';
import type { Opcion, OpcionActiva } from './consola.service';
import styles from './consola.module.css';

const DESCRIPCION: Record<Opcion, string> = {
  A: 'Un dispositivo por CERO',
  B: 'Un nodo por caja de inversores',
};

interface SelectorOpcionProps {
  actual: OpcionActiva;
  /** Demo site: shown but not writable */
  soloLectura?: boolean;
  onCambio: (nueva: OpcionActiva) => void;
}

/** dd/mm/aaaa UTC */
function fecha(iso: string): string {
  const d = new Date(iso);
  const dos = (n: number) => String(n).padStart(2, '0');
  return `${dos(d.getUTCDate())}/${dos(d.getUTCMonth() + 1)}/${d.getUTCFullYear()}`;
}

/** Option A / B switch. Changing it asks for confirmation and a reason, which the backend audits. */
export function SelectorOpcion({ actual, soloLectura = false, onCambio }: SelectorOpcionProps) {
  const [destino, setDestino] = useState<Opcion | null>(null);
  const [motivo, setMotivo] = useState('');
  const [error, setError] = useState('');
  const [guardando, setGuardando] = useState(false);
  const idMotivo = useId();

  function cerrar() {
    setDestino(null);
    setMotivo('');
    setError('');
  }

  async function confirmar(e: FormEvent) {
    e.preventDefault();
    if (!destino || !motivo.trim()) return;
    setGuardando(true);
    setError('');
    try {
      onCambio(await cambiarOpcion(destino, motivo.trim()));
      cerrar();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'No se pudo cambiar la opción.');
    } finally {
      setGuardando(false);
    }
  }

  return (
    <section className={styles.selector} aria-label="Opción de captura">
      <div className={styles.selectorTexto}>
        <h2 className={styles.selectorTitulo}>Opción de captura</h2>
        <p className={styles.selectorDetalle}>
          Opción {actual.opcion}: {DESCRIPCION[actual.opcion]} · desde el {fecha(actual.desde)}
        </p>
        {soloLectura && <p className={styles.selectorAviso}>En la demo no se guardan cambios</p>}
      </div>
      <div className={styles.opciones} role="group" aria-label="Elegir opción">
        {(['A', 'B'] as const).map((o) => (
          <button
            key={o}
            type="button"
            className={`${styles.opcion} ${actual.opcion === o ? styles.opcionActiva : ''}`}
            aria-pressed={actual.opcion === o}
            disabled={soloLectura}
            onClick={() => actual.opcion !== o && setDestino(o)}
          >
            <strong>Opción {o}</strong>
            <span>{DESCRIPCION[o]}</span>
          </button>
        ))}
      </div>

      {destino && (
        <div className={styles.fondo}>
          <form className={styles.dialogo} role="dialog" aria-modal="true" aria-labelledby={`${idMotivo}-t`} onSubmit={confirmar}>
            <h3 id={`${idMotivo}-t`} className={styles.dialogoTitulo}>
              Cambiar a la Opción {destino}
            </h3>
            <p className={styles.dialogoTexto}>{DESCRIPCION[destino]}. El cambio queda registrado en la auditoría.</p>
            <label htmlFor={idMotivo} className={styles.etiqueta}>
              Motivo del cambio
            </label>
            <textarea
              id={idMotivo}
              className={styles.motivo}
              rows={3}
              value={motivo}
              onChange={(e) => setMotivo(e.target.value)}
              autoFocus
            />
            {error && (
              <p className={styles.error} role="alert">
                {error}
              </p>
            )}
            <div className={styles.dialogoBotones}>
              <button type="button" className={styles.secundario} onClick={cerrar} disabled={guardando}>
                Cancelar
              </button>
              <button type="submit" className={styles.primario} disabled={!motivo.trim() || guardando}>
                {guardando ? 'Guardando…' : 'Confirmar cambio'}
              </button>
            </div>
          </form>
        </div>
      )}
    </section>
  );
}
