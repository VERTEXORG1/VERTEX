import { useEffect, useId, useRef, useState } from 'react';
import type { FormEvent, ReactNode } from 'react';
import styles from './produccion.module.css';

export const NOTA_MIN = 10;

interface DialogoClaveProps {
  titulo: string;
  subtitulo?: string;
  aviso?: string | null;
  /** Con nota obligatoria (mínimo 10 caracteres); sin ella solo se pide la clave */
  conNota?: boolean;
  textoAyuda?: ReactNode;
  textoBoton?: string;
  /** Campos extra antes de la clave (p. ej. los m² del tramo) */
  contenido?: ReactNode;
  /** Revisa los campos extra antes de enviar; devuelve el mensaje de error o null */
  validar?: () => string | null;
  /** «Salir ✕» arriba a la derecha en lugar del botón «Cancelar» de abajo */
  salirArriba?: boolean;
  /** Hace el cambio; si lanza, el mensaje queda en la ventana y se puede reintentar */
  onConfirmar: (clave: string, nota: string) => Promise<void>;
  onCerrar: () => void;
}

/** Ventana "Clave + nota" del boceto E6c: se pide en cada cambio de estado, al guardar m² y al confirmar la carga */
export function DialogoClave({ titulo, subtitulo, aviso, conNota = true, textoAyuda, textoBoton = 'Confirmar', contenido, validar, salirArriba = false, onConfirmar, onCerrar }: DialogoClaveProps) {
  const id = useId();
  const [clave, setClave] = useState('');
  const [nota, setNota] = useState('');
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);
  const cerrar = useRef(onCerrar);
  useEffect(() => {
    cerrar.current = onCerrar;
  });
  useEffect(() => {
    const alTeclear = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.stopPropagation();
        cerrar.current();
      }
    };
    document.addEventListener('keydown', alTeclear, true);
    return () => document.removeEventListener('keydown', alTeclear, true);
  }, []);

  const enviar = async (e: FormEvent) => {
    e.preventDefault();
    const errorCampos = validar?.();
    if (errorCampos) return setError(errorCampos);
    if (!clave) return setError('Falta la clave.');
    if (conNota && nota.trim().length < NOTA_MIN) return setError(`La nota es obligatoria (mínimo ${NOTA_MIN} caracteres).`);
    setError('');
    setEnviando(true);
    try {
      await onConfirmar(clave, nota.trim());
    } catch (err) {
      setError(err instanceof Error ? err.message : 'No se pudo completar la operación.');
      setClave('');
    } finally {
      setEnviando(false);
    }
  };

  return (
    <div className={styles.capa} onMouseDown={(e) => e.target === e.currentTarget && !enviando && onCerrar()}>
      <form className={styles.box} role="dialog" aria-modal="true" aria-labelledby={`${id}-t`} onSubmit={enviar}>
        {salirArriba ? (
          <div className={styles.hd}>
            <b id={`${id}-t`}>{titulo}</b>
            <button type="button" aria-label="Salir sin grabar" title="Salir sin grabar" onClick={onCerrar} disabled={enviando}>
              Salir ✕
            </button>
          </div>
        ) : (
          <b id={`${id}-t`}>{titulo}</b>
        )}
        {subtitulo && (
          <div className={styles.sub} style={{ margin: '4px 0 0' }}>
            {subtitulo}
          </div>
        )}
        {aviso && <div className={styles.warn}>{aviso}</div>}
        {contenido}
        <label htmlFor={`${id}-c`}>Clave</label>
        <input id={`${id}-c`} type="password" autoComplete="current-password" placeholder="Tu clave" value={clave} onChange={(e) => setClave(e.target.value)} autoFocus={!contenido} />
        {conNota && (
          <>
            <label htmlFor={`${id}-n`}>Nota (obligatoria, mínimo {NOTA_MIN} caracteres)</label>
            <textarea id={`${id}-n`} placeholder="Explica el motivo del cambio" value={nota} maxLength={500} onChange={(e) => setNota(e.target.value)} />
            <div className={styles.cnt}>
              {nota.trim().length} / {NOTA_MIN}
            </div>
          </>
        )}
        <div className={styles.err} role="alert">
          {error}
        </div>
        {textoAyuda && (
          <div className={styles.note} style={{ margin: '0 0 10px' }}>
            {textoAyuda}
          </div>
        )}
        <button type="submit" className={styles.pri} disabled={enviando}>
          {enviando ? 'Guardando…' : textoBoton}
        </button>
        {!salirArriba && (
          <>
            {' '}
            <button type="button" onClick={onCerrar} disabled={enviando}>
              Cancelar
            </button>
          </>
        )}
      </form>
    </div>
  );
}
