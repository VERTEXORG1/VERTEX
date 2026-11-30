import { useId, useState } from 'react';
import type { FormEvent } from 'react';
import { Ico } from '../Iconos';
import { Modal } from './Modal';
import styles from '../d4.module.css';

interface DialogoMotivoProps {
  /** Texto pequeño sobre el título */
  rotulo?: string;
  titulo: string;
  texto?: string;
  confirmar: string;
  /** Si lanza, el mensaje se muestra en el diálogo y sigue abierto */
  onConfirmar: (motivo: string) => Promise<void>;
  onCancelar: () => void;
}

/** Diálogo de una acción que exige un motivo (queda en la auditoría) */
export function DialogoMotivo({ rotulo, titulo, texto, confirmar, onConfirmar, onCancelar }: DialogoMotivoProps) {
  const [motivo, setMotivo] = useState('');
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);
  const id = useId();

  async function enviar(e: FormEvent) {
    e.preventDefault();
    if (!motivo.trim() || enviando) return;
    setEnviando(true);
    setError('');
    try {
      await onConfirmar(motivo.trim());
    } catch (err) {
      setError(err instanceof Error ? err.message : 'No se pudo completar la operación.');
      setEnviando(false);
    }
  }

  return (
    <Modal
      rotulo={rotulo}
      titulo={titulo}
      onCerrar={onCancelar}
      onEnviar={enviar}
      pie={
        <>
          <button type="button" className={styles.btn} onClick={onCancelar} disabled={enviando}>
            Cancelar
          </button>
          <button type="submit" className={`${styles.btn} ${styles.pr}`} disabled={!motivo.trim() || enviando}>
            {enviando ? 'Guardando…' : confirmar}
          </button>
        </>
      }
    >
      {texto && <p className={styles.lead}>{texto}</p>}
      <label htmlFor={`${id}-m`} className={styles.etiqueta}>
        Motivo
      </label>
      <textarea id={`${id}-m`} className={styles.campo} rows={3} value={motivo} onChange={(e) => setMotivo(e.target.value)} autoFocus />
      <p className={styles.aviso}>
        <Ico n="alerta" size={12} /> Se anota en la auditoría con tu usuario y la hora.
      </p>
      {error && (
        <p className={styles.error} role="alert">
          {error}
        </p>
      )}
    </Modal>
  );
}
