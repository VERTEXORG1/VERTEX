import { useId, useState } from 'react';
import type { FormEvent } from 'react';
import { asignarInversor, registrarInversor } from '../planta.service';
import type { Caja } from '../planta.types';
import { ErrorAdmin } from '../adminApi';
import { Modal } from './Modal';
import { OperacionCancelada } from './OperacionCancelada';
import { useConfirmarTraslado } from './useConfirmarTraslado';
import styles from '../d4.module.css';

interface DialogoInversorProps {
  caja: Caja;
  /** Punto que se abre elegido */
  punto?: number;
  onHecho: () => void;
  onCancelar: () => void;
}

/** Asigna un inversor (y el CERO que mueve) a un punto de la caja; un reemplazo pide la contraseña */
export function DialogoInversor({ caja, punto: puntoInicial, onHecho, onCancelar }: DialogoInversorProps) {
  const id = useId();
  const inicial = caja.puntos.find((t) => t.punto === puntoInicial) ?? caja.puntos[0];
  const [punto, setPunto] = useState(String(inicial?.punto ?? 1));
  const [modelo, setModelo] = useState(inicial?.inversor?.modelo ?? 'GA500');
  const [modbus, setModbus] = useState('');
  const [serie, setSerie] = useState(inicial?.inversor?.serie ?? '');
  const [motor, setMotor] = useState('');
  const [cero, setCero] = useState(inicial?.cero ?? '');
  const [motivo, setMotivo] = useState('');
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);
  const { ejecutar, dialogo } = useConfirmarTraslado();
  const listo = !!serie.trim() && !!modelo.trim() && !!motivo.trim() && Number.isInteger(Number(modbus)) && Number(modbus) >= 1 && Number(modbus) <= 247;

  async function enviar(e: FormEvent) {
    e.preventDefault();
    if (!listo || enviando) return;
    setEnviando(true);
    setError('');
    const m = motivo.trim();
    try {
      await registrarInversor(caja.caja, Number(punto), Number(modbus), modelo.trim(), serie.trim(), m);
      await ejecutar((c) => asignarInversor(caja.caja, Number(punto), serie.trim(), cero.trim() || null, m, c, motor.trim() || null));
      onHecho();
    } catch (err) {
      if (!(err instanceof OperacionCancelada)) setError(err instanceof ErrorAdmin && err.status === 400 && err.codigo === 'MOTOR_REQUERIDO' ? 'Ese CERO tiene varios motores: indica el código del motor' : err instanceof Error ? err.message : 'No se pudo guardar.');
      setEnviando(false);
    }
  }

  return (
    <>
      <Modal
        rotulo={`${caja.caja} · CAJA ${caja.posicion} DE LA LÍNEA L${caja.linea}`}
        titulo={`Asignar inversor en ${caja.caja}`}
        onCerrar={onCancelar}
        onEnviar={enviar}
        pie={
          <>
            <button type="button" className={styles.btn} onClick={onCancelar} disabled={enviando}>
              Cancelar
            </button>
            <button type="submit" className={`${styles.btn} ${styles.pr}`} disabled={!listo || enviando}>
              {enviando ? 'Guardando…' : 'Asignar inversor'}
            </button>
          </>
        }
      >
        <label htmlFor={`${id}-to`} className={styles.etiqueta}>
          Punto
        </label>
        <select id={`${id}-to`} className={styles.campo} value={punto} onChange={(e) => setPunto(e.target.value)}>
          {caja.puntos.map((t) => (
            <option key={t.punto} value={t.punto}>
              Punto {t.punto}
            </option>
          ))}
        </select>
        <label htmlFor={`${id}-mo`} className={styles.etiqueta}>
          Modelo del inversor
        </label>
        <input id={`${id}-mo`} className={styles.campo} value={modelo} onChange={(e) => setModelo(e.target.value)} />
        <label htmlFor={`${id}-se`} className={styles.etiqueta}>
          Serie del inversor
        </label>
        <input id={`${id}-se`} className={styles.campo} value={serie} onChange={(e) => setSerie(e.target.value)} autoFocus />
        <label htmlFor={`${id}-mb`} className={styles.etiqueta}>
          Dirección Modbus (1-247)
        </label>
        <input id={`${id}-mb`} required type="number" min={1} max={247} className={styles.campo} value={modbus} onChange={(e) => setModbus(e.target.value)} />
        <label htmlFor={`${id}-ce`} className={styles.etiqueta}>
          CERO que mueve
        </label>
        <input id={`${id}-ce`} className={styles.campo} value={cero} onChange={(e) => setCero(e.target.value)} placeholder="CERO-010" />
        <label htmlFor={`${id}-mm`} className={styles.etiqueta}>
          Código del motor (opcional)
        </label>
        <input id={`${id}-mm`} className={styles.campo} value={motor} onChange={(e) => setMotor(e.target.value)} />
        <label htmlFor={`${id}-mt`} className={styles.etiqueta}>
          Motivo (obligatorio)
        </label>
        <textarea id={`${id}-mt`} className={styles.campo} rows={2} value={motivo} onChange={(e) => setMotivo(e.target.value)} />
        {error && (
          <p className={styles.error} role="alert">
            {error}
          </p>
        )}
      </Modal>
      {dialogo}
    </>
  );
}
