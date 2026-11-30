import { useId, useState } from 'react';
import type { FormEvent } from 'react';
import { Modal } from './Modal';
import styles from '../d4.module.css';

interface ConfirmarTrasladoProps {
  titulo?: string;
  /** Qué cambia (el mensaje del 409) */
  explicacion: string;
  /** Reintenta con la contraseña; si lanza, el error se muestra en el diálogo y sigue abierto */
  onConfirmar: (password: string) => Promise<void>;
  onCancelar: () => void;
}

/**
 * Diálogo de confirmación de un traslado o reemplazo: explica el cambio y pide la contraseña propia.
 * La contraseña vive solo en el estado de este diálogo: se borra al cerrarlo y no sale de él.
 */
export function ConfirmarTraslado({ titulo = 'Confirmar el cambio', explicacion, onConfirmar, onCancelar }: ConfirmarTrasladoProps) {
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);
  const id = useId();

  async function enviar(e: FormEvent) {
    e.preventDefault();
    if (!password || enviando) return;
    setEnviando(true);
    setError('');
    try {
      await onConfirmar(password);
      setPassword('');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'No se pudo confirmar el cambio.');
      setEnviando(false);
    }
  }

  return (
    <Modal
      titulo={titulo}
      onCerrar={onCancelar}
      onEnviar={enviar}
      pie={
        <>
          <button type="button" className={styles.btn} onClick={onCancelar} disabled={enviando}>
            Cancelar
          </button>
          <button type="submit" className={`${styles.btn} ${styles.pr}`} disabled={!password || enviando}>
            {enviando ? 'Confirmando…' : 'Confirmar cambio'}
          </button>
        </>
      }
    >
      <p className={styles.lead}>{explicacion}</p>
      <p className={styles.lead}>El cambio queda registrado en la auditoría. Escribe tu contraseña para continuar.</p>
      <label htmlFor={`${id}-p`} className={styles.etiqueta}>
        Tu contraseña
      </label>
      <input id={`${id}-p`} type="password" className={styles.campo} autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)} autoFocus />
      {error && (
        <p className={styles.error} role="alert">
          {error}
        </p>
      )}
    </Modal>
  );
}
