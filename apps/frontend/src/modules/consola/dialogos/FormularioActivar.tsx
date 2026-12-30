import { useId, useRef, useState } from 'react';
import type { FormEvent } from 'react';
import { ErrorAdmin } from '../adminApi';
import { OperacionCancelada } from './OperacionCancelada';
import { useConfirmarTraslado } from './useConfirmarTraslado';
import { activarCaja, asignarInversor, asignarNodo, editarCaja, registrarInversor, registrarNodo } from '../planta.service';
import type { Caja } from '../planta.types';
import { Ico } from '../Iconos';
import { Modal } from './Modal';
import styles from '../d4.module.css';
import { Fecha } from '../../pantallas/produccion/FechaHora';

interface FormularioActivarProps {
  caja: Caja;
  /** Se llama tras guardar todos los pasos */
  onHecho: () => void;
  onCancelar: () => void;
  /** Caja que ya tiene nodo: se asigna otro */
  cambiar?: boolean;
}

interface PuntoForm {
  punto: number;
  modelo: string;
  serie: string;
  cero: string;
  /** Dirección Modbus del inversor (1-247), obligatoria al crearlo en v2 */
  modbus: string;
  /** Código del motor (opcional); obligatorio si el CERO tiene varios */
  motor: string;
}

const MAC = /^[0-9A-Fa-f]{12}$/;
const modbusValido = (v: string) => Number.isInteger(Number(v)) && Number(v) >= 1 && Number(v) <= 247;
const limpiarMac = (v: string) => v.replace(/[:-]/g, '').toUpperCase();

/**
 * Activa una caja apagada, o anexa un nodo a una caja activa sin nodo. Llama a la API en este orden:
 * activar (si estaba apagada), PATCH caja, POST cajas/:c/nodo (reemplaza el ESP32 de la caja), POST nodos (fecha e
 * intervalo del ESP32 ya asignado) y, por cada punto con serie, POST inversores y POST puntos/:n/inversor. Un traslado o reemplazo pide la contraseña (ConfirmarTraslado).
 */
export function FormularioActivar({ caja, onHecho, onCancelar, cambiar = false }: FormularioActivarProps) {
  const id = useId();
  const numeros = caja.puntos.length ? caja.puntos.map((t) => t.punto) : [1, 2];
  const [motivo, setMotivo] = useState('');
  const [observaciones, setObservaciones] = useState(caja.observaciones ?? '');
  const [mac, setMac] = useState('');
  const [fecha, setFecha] = useState('');
  const [intervalo, setIntervalo] = useState('5');
  const [puntos, setPuntos] = useState<PuntoForm[]>(() => numeros.map((n) => ({ punto: n, modelo: 'GA500', serie: '', cero: '', motor: '', modbus: '' })));
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);
  const yaActivada = useRef(caja.activa);
  const { ejecutar, dialogo } = useConfirmarTraslado();

  const macValida = MAC.test(limpiarMac(mac));
  const intervaloNum = Number(intervalo);
  const intervaloValido = Number.isInteger(intervaloNum) && intervaloNum >= 1 && intervaloNum <= 1440;
  const listo = !!motivo.trim() && macValida && intervaloValido && puntos.every((t) => !t.serie.trim() || (!!t.modelo.trim() && modbusValido(t.modbus)));

  const cambiarPunto = (n: number, campo: keyof PuntoForm, valor: string) =>
    setPuntos((actual) => actual.map((t) => (t.punto === n ? { ...t, [campo]: valor } : t)));

  async function guardar(e: FormEvent) {
    e.preventDefault();
    if (!listo || enviando) return;
    setEnviando(true);
    setError('');
    const m = motivo.trim();
    const macLimpia = limpiarMac(mac);
    try {
      if (!yaActivada.current) {
        await activarCaja(caja.caja, m);
        yaActivada.current = true;
      }
      if (!cambiar) await editarCaja(caja.caja, { observaciones: observaciones.trim(), motivo: m });
      await ejecutar((c) => asignarNodo(caja.caja, macLimpia, m, c));
      await registrarNodo({
        mac: macLimpia,
        ...(fecha ? { fecha_instalacion: fecha } : {}),
        intervalo_envio_min: intervaloNum,
        motivo: m,
      });
      for (const t of cambiar ? [] : puntos) {
        const serie = t.serie.trim();
        if (!serie) continue;
        await registrarInversor(caja.caja, t.punto, Number(t.modbus), t.modelo.trim(), serie, m);
        await ejecutar((c) => asignarInversor(caja.caja, t.punto, serie, t.cero.trim() || null, m, c, t.motor.trim() || null));
      }
      onHecho();
    } catch (err) {
      if (!(err instanceof OperacionCancelada)) setError(err instanceof ErrorAdmin && err.status === 400 && err.codigo === 'MOTOR_REQUERIDO' ? 'Ese CERO tiene varios motores: indica el código del motor' : err instanceof Error ? err.message : 'No se pudo guardar.');
      setEnviando(false);
    }
  }

  const titulo = cambiar ? 'Cambiar nodo' : caja.activa ? `Anexar nodo a ${caja.caja}` : `Activar ${caja.caja}`;

  const boton = cambiar ? 'Guardar' : caja.activa ? 'Anexar nodo' : 'Activar caja';

  return (
    <>
      <Modal
        rotulo={`${caja.caja} · CAJA ${caja.posicion} DE LA LÍNEA L${caja.linea}`}
        titulo={titulo}
        grande={!cambiar}
        onCerrar={onCancelar}
        onEnviar={guardar}
        pie={
          <>
            <button type="button" className={styles.btn} onClick={onCancelar} disabled={enviando}>
              Cancelar
            </button>
            <button type="submit" className={`${styles.btn} ${styles.pr}`} disabled={!listo || enviando}>
              {enviando ? 'Guardando…' : boton}
            </button>
          </>
        }
      >
        <p className={styles.lead}>
          {cambiar && caja.nodo ? (
            <>
              El nodo actual es <b className={styles.mono}>{caja.nodo.mac}</b>. Escribe los datos del nodo nuevo.
            </>
          ) : (
            'Todo queda registrado en la auditoría con el motivo.'
          )}
        </p>

        {!cambiar && (
        <fieldset className={styles.grupo}>
          <legend>CAJA</legend>
          <label htmlFor={`${id}-o`} className={styles.etiqueta}>
            Observaciones
          </label>
          <textarea id={`${id}-o`} className={styles.campo} rows={2} value={observaciones} onChange={(e) => setObservaciones(e.target.value)} />
        </fieldset>
        )}

        <fieldset className={cambiar ? styles.sinMarco : styles.grupo}>
          {!cambiar && <legend>NODO (ESP32)</legend>}
          <div className={cambiar ? undefined : styles.rejilla}>
            <div>
              <label htmlFor={`${id}-mac`} className={styles.etiqueta}>
                {cambiar ? 'MAC del nodo nuevo' : 'MAC (12 caracteres hexadecimales)'}
              </label>
              <input id={`${id}-mac`} className={`${styles.campo} ${styles.mono}`} value={mac} onChange={(e) => setMac(e.target.value)} placeholder="24:6F:28:01:01:A1" />
            </div>
            {!cambiar && (
              <>
            <div>
              <label htmlFor={`${id}-fec`} className={styles.etiqueta}>
                Fecha de instalación
              </label>
              <Fecha id={`${id}-fec`} etiqueta="Fecha de instalación" lleno className={`fh-consola ${styles.campoFecha}`} valor={fecha} onCambio={setFecha} />
            </div>
            <div>
              <label htmlFor={`${id}-int`} className={styles.etiqueta}>
                Intervalo de envío (min)
              </label>
              <input id={`${id}-int`} type="number" min={1} max={1440} className={styles.campo} value={intervalo} onChange={(e) => setIntervalo(e.target.value)} />
            </div>
              </>
            )}
          </div>
        </fieldset>

        {!cambiar && puntos.map((t) => (
          <fieldset key={t.punto} className={styles.grupo}>
            <legend>{`PUNTO ${t.punto}`}</legend>
            <div className={styles.rejilla}>
              <div>
                <label htmlFor={`${id}-mod${t.punto}`} className={styles.etiqueta}>
                  Modelo del inversor
                </label>
                <input id={`${id}-mod${t.punto}`} className={styles.campo} value={t.modelo} onChange={(e) => cambiarPunto(t.punto, 'modelo', e.target.value)} />
              </div>
              <div>
                <label htmlFor={`${id}-ser${t.punto}`} className={styles.etiqueta}>
                  Serie del inversor
                </label>
                <input id={`${id}-ser${t.punto}`} className={styles.campo} value={t.serie} onChange={(e) => cambiarPunto(t.punto, 'serie', e.target.value)} />
              </div>
              <div>
                <label htmlFor={`${id}-mb${t.punto}`} className={styles.etiqueta}>
                  Dirección Modbus (1-247)
                </label>
                <input id={`${id}-mb${t.punto}`} required={!!t.serie.trim()} type="number" min={1} max={247} className={styles.campo} value={t.modbus} onChange={(e) => cambiarPunto(t.punto, 'modbus', e.target.value)} />
              </div>
              <div>
                <label htmlFor={`${id}-mot${t.punto}`} className={styles.etiqueta}>
                  Código del motor (opcional)
                </label>
                <input id={`${id}-mot${t.punto}`} className={styles.campo} value={t.motor} onChange={(e) => cambiarPunto(t.punto, 'motor', e.target.value)} />
              </div>
              <div>
                <label htmlFor={`${id}-cer${t.punto}`} className={styles.etiqueta}>
                  CERO que mueve
                </label>
                <input id={`${id}-cer${t.punto}`} className={styles.campo} value={t.cero} onChange={(e) => cambiarPunto(t.punto, 'cero', e.target.value)} placeholder="CERO-010" />
              </div>
            </div>
          </fieldset>
        ))}

        <label htmlFor={`${id}-mot`} className={styles.etiqueta}>
          {cambiar ? 'Motivo del cambio' : 'Motivo (obligatorio)'}
        </label>
        <textarea id={`${id}-mot`} className={styles.campo} rows={cambiar ? 3 : 2} value={motivo} onChange={(e) => setMotivo(e.target.value)} />
        <p className={styles.aviso}>
          <Ico n="alerta" size={12} /> Se anota en la auditoría con tu usuario y la hora.
        </p>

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
