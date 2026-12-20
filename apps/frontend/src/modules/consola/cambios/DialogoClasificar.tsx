import { useId, useState } from 'react';
import type { FormEvent } from 'react';
import { Ico } from '../Iconos';
import { Modal } from '../dialogos/Modal';
import { MOTIVOS, TEXTO_TIPO, clasificarCambio } from './cambiosEstado.service';
import type { CambioEstado, MotivoCambio } from './cambiosEstado.service';
import styles from '../d4.module.css';

interface Props {
  cambio: CambioEstado;
  onListo: () => void;
  onCancelar: () => void;
}

/** El administrador elige el motivo (y una nota opcional); queda "clasificado por USUARIO" */
export function DialogoClasificar({ cambio, onListo, onCancelar }: Props) {
  const [motivo, setMotivo] = useState<MotivoCambio | ''>(cambio.motivo ?? '');
  const [nota, setNota] = useState(cambio.nota ?? '');
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);
  const id = useId();

  async function enviar(e: FormEvent) {
    e.preventDefault();
    if (!motivo || enviando) return;
    setEnviando(true);
    setError('');
    try {
      await clasificarCambio(cambio.cambio_num, motivo, nota);
      onListo();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'No se pudo clasificar.');
      setEnviando(false);
    }
  }

  const donde = cambio.caja ? `${cambio.caja} · PUNTO ${cambio.inversor_num}` : 'SIN PUNTO';
  return (
    <Modal
      rotulo={`${cambio.cero} · ${donde}`}
      titulo={`Clasificar: ${TEXTO_TIPO[cambio.tipo]}`}
      onCerrar={onCancelar}
      onEnviar={enviar}
      pie={
        <>
          <button type="button" className={styles.btn} onClick={onCancelar} disabled={enviando}>
            Cancelar
          </button>
          <button type="submit" className={`${styles.btn} ${styles.pr}`} disabled={!motivo || enviando}>
            {enviando ? 'Guardando…' : 'Clasificar'}
          </button>
        </>
      }
    >
      {cambio.detalle && <p className={styles.lead}>{cambio.detalle}</p>}
      <fieldset className={styles.motivos}>
        <legend className={styles.etiqueta}>Motivo</legend>
        {MOTIVOS.map((m) => (
          <label key={m.valor}>
            <input type="radio" name={`${id}-motivo`} value={m.valor} checked={motivo === m.valor} onChange={() => setMotivo(m.valor)} />
            {m.texto}
          </label>
        ))}
      </fieldset>
      <label htmlFor={`${id}-n`} className={styles.etiqueta}>
        Nota (opcional)
      </label>
      <textarea id={`${id}-n`} className={styles.campo} rows={3} maxLength={500} value={nota} onChange={(e) => setNota(e.target.value)} />
      <p className={styles.aviso}>
        <Ico n="alerta" size={12} /> Queda en el historial con tu usuario y la hora. Si el CERO vuelve a enviar, el aviso se cierra solo.
      </p>
      {error && (
        <p className={styles.error} role="alert">
          {error}
        </p>
      )}
    </Modal>
  );
}
