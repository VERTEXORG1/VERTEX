import { useId, useState } from 'react';
import type { FormEvent, ReactNode } from 'react';
import { OperacionCancelada } from '../dialogos/OperacionCancelada';
import { useConfirmarTraslado } from '../dialogos/useConfirmarTraslado';
import { romCorto } from '../formato';
import { propsEscritura } from '../lectura';
import { asignarSonda } from '../planta.service';
import styles from '../d4.module.css';

interface TrasladarSondaProps {
  rom: string;
  ceroActual: string | null;
  /** CERO que se pueden elegir como destino */
  ceros: string[];
  onHecho: () => void;
  /** Botón que va antes de "Mover sonda" (p. ej. "Editar motor") */
  antes?: ReactNode;
}

/** Pasa una sonda a otro CERO ("Mover sonda" del boceto). Si el backend pide confirmar, abre el diálogo con contraseña. */
export function TrasladarSonda({ rom, ceroActual, ceros, onHecho, antes }: TrasladarSondaProps) {
  const [abierto, setAbierto] = useState(false);
  const [destino, setDestino] = useState('');
  const [motivo, setMotivo] = useState('');
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);
  const { ejecutar, dialogo } = useConfirmarTraslado();
  const id = useId();
  const listo = !!destino && !!motivo.trim();

  async function enviar(e: FormEvent) {
    e.preventDefault();
    if (!listo || enviando) return;
    setEnviando(true);
    setError('');
    try {
      await ejecutar((c) => asignarSonda(destino, rom, motivo.trim(), c));
      setAbierto(false);
      setDestino('');
      setMotivo('');
      onHecho();
    } catch (err) {
      if (!(err instanceof OperacionCancelada)) setError(err instanceof Error ? err.message : 'No se pudo trasladar la sonda.');
    } finally {
      setEnviando(false);
    }
  }

  if (!abierto)
    return (
      <div className={styles.fb}>
        {antes}
        <button type="button" className={`${styles.btn} ${styles.s}`} onClick={() => setAbierto(true)} {...propsEscritura()}>
          Mover sonda
        </button>
      </div>
    );

  return (
    <>
    <form className={styles.conf} onSubmit={enviar}>
      <h4>CONFIRMAR TRASLADO DE SONDA</h4>
      <label htmlFor={`${id}-d`} className={styles.etiqueta}>
        Pasar la sonda a
      </label>
      <select id={`${id}-d`} className={styles.campo} value={destino} onChange={(e) => setDestino(e.target.value)}>
        <option value="">Elige un CERO…</option>
        {ceros
          .filter((c) => c !== ceroActual)
          .map((c) => (
            <option key={c} value={c}>
              {c}
            </option>
          ))}
      </select>
      <label htmlFor={`${id}-m`} className={styles.etiqueta}>
        Motivo (obligatorio)
      </label>
      <textarea id={`${id}-m`} className={styles.campo} rows={2} value={motivo} onChange={(e) => setMotivo(e.target.value)} />
      <p>
        La sonda <b>{romCorto(rom)}</b> deja <b>{ceroActual ?? 'ningún CERO'}</b> y pasa a <b>{destino || '…'}</b>.
        {ceroActual && (
          <>
            {' '}
            <b>{ceroActual} queda sin sonda.</b>
          </>
        )}
      </p>
      {error && (
        <p className={styles.error} role="alert">
          {error}
        </p>
      )}
      <div className={styles.btns}>
        <button type="submit" className={`${styles.btn} ${styles.pr} ${styles.s}`} disabled={!listo || enviando}>
          {enviando ? 'Guardando…' : 'Trasladar sonda'}
        </button>
        <button type="button" className={`${styles.btn} ${styles.s}`} onClick={() => setAbierto(false)} disabled={enviando}>
          Cancelar
        </button>
      </div>
    </form>
    {dialogo}
    </>
  );
}
