import { useId, useState } from 'react';
import type { FormEvent } from 'react';
import { editarCaja } from '../planta.service';
import type { Caja } from '../planta.types';
import { Modal } from './Modal';
import styles from '../d4.module.css';

interface DialogoEditarCajaProps {
  caja: Caja;
  onHecho: () => void;
  onCancelar: () => void;
}

/** Cambia la ubicación y las observaciones de una caja, con motivo */
export function DialogoEditarCaja({ caja, onHecho, onCancelar }: DialogoEditarCajaProps) {
  const id = useId();
  const [ubicacion, setUbicacion] = useState(caja.ubicacion ?? '');
  const [observaciones, setObservaciones] = useState(caja.observaciones ?? '');
  const [motivo, setMotivo] = useState('');
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);

  async function enviar(e: FormEvent) {
    e.preventDefault();
    if (!motivo.trim() || enviando) return;
    setEnviando(true);
    setError('');
    try {
      await editarCaja(caja.caja, { ubicacion: ubicacion.trim(), observaciones: observaciones.trim(), motivo: motivo.trim() });
      onHecho();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'No se pudo guardar.');
      setEnviando(false);
    }
  }

  return (
    <Modal
      rotulo={`${caja.caja} · CAJA ${caja.posicion} DE LA LÍNEA L${caja.linea}`}
      titulo={`Editar ${caja.caja}`}
      onCerrar={onCancelar}
      onEnviar={enviar}
      pie={
        <>
          <button type="button" className={styles.btn} onClick={onCancelar} disabled={enviando}>
            Cancelar
          </button>
          <button type="submit" className={`${styles.btn} ${styles.pr}`} disabled={!motivo.trim() || enviando}>
            {enviando ? 'Guardando…' : 'Guardar cambios'}
          </button>
        </>
      }
    >
      <label htmlFor={`${id}-u`} className={styles.etiqueta}>
        Ubicación en planta
      </label>
      <input id={`${id}-u`} className={styles.campo} value={ubicacion} onChange={(e) => setUbicacion(e.target.value)} autoFocus />
      <label htmlFor={`${id}-o`} className={styles.etiqueta}>
        Observaciones
      </label>
      <textarea id={`${id}-o`} className={styles.campo} rows={2} value={observaciones} onChange={(e) => setObservaciones(e.target.value)} />
      <label htmlFor={`${id}-m`} className={styles.etiqueta}>
        Motivo (obligatorio)
      </label>
      <textarea id={`${id}-m`} className={styles.campo} rows={2} value={motivo} onChange={(e) => setMotivo(e.target.value)} />
      {error && (
        <p className={styles.error} role="alert">
          {error}
        </p>
      )}
    </Modal>
  );
}
