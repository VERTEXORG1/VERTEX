import { useEffect, useId, useRef } from 'react';
import type { FormEvent, ReactNode } from 'react';
import { Ico } from '../Iconos';
import styles from '../d4.module.css';

/** Pila de diálogos abiertos: Esc cierra solo el de encima */
const pila: symbol[] = [];

interface ModalProps {
  /** Texto pequeño sobre el título (p. ej. "L1-C01 · CAJA 1 DE LA LÍNEA L1") */
  rotulo?: string;
  titulo: string;
  /** Se llama con la X, con Esc y con el botón Cancelar */
  onCerrar: () => void;
  /** Si se pasa, el cuerpo y los botones van dentro de un formulario */
  onEnviar?: (e: FormEvent) => void;
  grande?: boolean;
  /** Botones del pie */
  pie: ReactNode;
  children: ReactNode;
}

/** Diálogo del boceto D4 (cuadro C): cabecera con X arriba a la derecha, cuerpo y pie; se cierra con la X y con Esc */
export function Modal({ rotulo, titulo, onCerrar, onEnviar, grande = false, pie, children }: ModalProps) {
  const id = useId();
  const cerrar = useRef(onCerrar);

  useEffect(() => {
    cerrar.current = onCerrar;
  });

  useEffect(() => {
    const marca = Symbol('modal');
    pila.push(marca);
    const alTeclear = (e: KeyboardEvent) => {
      if (e.key === 'Escape' && pila[pila.length - 1] === marca) {
        e.stopPropagation();
        cerrar.current();
      }
    };
    document.addEventListener('keydown', alTeclear);
    return () => {
      document.removeEventListener('keydown', alTeclear);
      pila.splice(pila.indexOf(marca), 1);
    };
  }, []);

  const contenido = (
    <>
      <div className={styles.mh}>
        <div>
          {rotulo && <small className={styles.mono10c}>{rotulo}</small>}
          <h3 id={`${id}-t`}>{titulo}</h3>
        </div>
        <button type="button" className={styles.xx} aria-label="Cerrar (Esc)" title="Cerrar (Esc)" onClick={onCerrar}>
          <Ico n="x" size={16} />
        </button>
      </div>
      <div className={styles.mbody}>{children}</div>
      <div className={styles.mf}>{pie}</div>
    </>
  );

  return (
    <div className={styles.fondo}>
      {onEnviar ? (
        <form className={`${styles.modal} ${grande ? styles.grande : ''}`} role="dialog" aria-modal="true" aria-labelledby={`${id}-t`} onSubmit={onEnviar}>
          {contenido}
        </form>
      ) : (
        <div className={`${styles.modal} ${grande ? styles.grande : ''}`} role="dialog" aria-modal="true" aria-labelledby={`${id}-t`}>
          {contenido}
        </div>
      )}
      <span className={styles.escTexto}>Esc o la X cierran la ventana</span>
    </div>
  );
}
