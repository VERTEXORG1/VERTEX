import { useState } from 'react';
import { ErrorAdmin } from '../adminApi';
import { DialogoEditarCaja } from '../dialogos/DialogoEditarCaja';
import { DialogoInversor } from '../dialogos/DialogoInversor';
import { DialogoMotivo } from '../dialogos/DialogoMotivo';
import { FormularioActivar } from '../dialogos/FormularioActivar';
import { Ico } from '../Iconos';
import { propsEscritura } from '../lectura';
import { accionPunto, desactivarCaja } from '../planta.service';
import type { Caja } from '../planta.types';
import type { Planta } from '../usePlanta';
import { Arbol } from './Arbol';
import { Ficha } from './Ficha';
import { Figura } from './Figura';
import type { DialogoCaja, Seleccion } from './seleccion';
import { useDetalleCaja } from './useDetalleCaja';
import styles from '../d4.module.css';

interface CajaPageProps {
  caja: Caja;
  planta: Planta;
  version: number;
  /** Algo cambió en la base: hay que volver a leer la planta */
  onCambio: () => void;
  /** Miga "Distribución" o "Línea Lx": vuelve al cuadro A (y baja a esa línea) */
  onDistribucion: (linea?: number) => void;
  celular?: boolean;
  /** Se abre ya con el formulario de activación (clic en "Activar" de una caja deshabilitada) */
  activarInicial?: boolean;
}

const seleccionInicial = (c: Caja): Seleccion => {
  const t = c.puntos.find((x) => x.cero) ?? c.puntos[0];
  if (t) return { tipo: t.cero ? 'cero' : 'inversor', punto: t.punto };
  return { tipo: c.activa ? 'nodo' : 'caja' };
};

/** Cuadro B del boceto D4: SOLO la caja elegida, con árbol a la izquierda, figura al centro y ficha a la derecha */
export function CajaPage({ caja, planta, version, onCambio, onDistribucion, celular = false, activarInicial = false }: CajaPageProps) {
  const [elegida, setElegida] = useState<Seleccion>(() => seleccionInicial(caja));
  const [dialogo, setDialogo] = useState<DialogoCaja | null>(activarInicial && !caja.activa ? { tipo: 'activar' } : null);
  const { detalle, error } = useDetalleCaja(caja.caja, version);

  // Si el punto elegido ya no existe (se quitó), la ficha vuelve a la caja
  const sel: Seleccion = elegida.punto !== undefined && !caja.puntos.some((t) => t.punto === elegida.punto) ? { tipo: 'caja' } : elegida;
  const n = caja.puntos.length;
  const ultimaPunto = n ? Math.max(...caja.puntos.map((t) => t.punto)) : null;
  // v2: no hay «primer punto libre»; se agrega la posición siguiente a la última (1-8)
  const proximaPunto = (ultimaPunto ?? 0) + 1;

  const cerrar = () => setDialogo(null);
  const hecho = () => {
    cerrar();
    onCambio();
  };
  const btn = styles.btn;

  const acciones = caja.activa ? (
    <div className={styles.acts}>
      {caja.nodo ? (
        <button type="button" className={btn} onClick={() => setDialogo({ tipo: 'cambiar' })} {...propsEscritura()}>
          <Ico n="chip" />
          Cambiar nodo
        </button>
      ) : (
        <button type="button" className={`${btn} ${styles.pr}`} onClick={() => setDialogo({ tipo: 'anexar' })} {...propsEscritura()}>
          <Ico n="chip" />
          Asignar nodo
        </button>
      )}
      <button type="button" className={btn} onClick={() => setDialogo({ tipo: 'editar' })} {...propsEscritura()}>
        <Ico n="edit" />
        Editar
      </button>
      <button type="button" className={btn} onClick={() => setDialogo({ tipo: 'agregarPunto' })} aria-label="+ Punto" {...propsEscritura()}>
        <Ico n="mas" />
        Punto
      </button>
      <button type="button" className={btn} onClick={() => setDialogo({ tipo: 'quitarPunto' })} aria-label="− Punto" {...propsEscritura({ disabled: ultimaPunto === null })}>
        <Ico n="menos" />
        Punto
      </button>
      <button type="button" className={`${btn} ${styles.dng}`} onClick={() => setDialogo({ tipo: 'apagar' })} {...propsEscritura()}>
        <Ico n="power" />
        Apagar caja
      </button>
    </div>
  ) : null;

  const dialogos = dialogo && (
    <>
      {(dialogo.tipo === 'activar' || dialogo.tipo === 'anexar' || dialogo.tipo === 'cambiar') && <FormularioActivar caja={caja} cambiar={dialogo.tipo === 'cambiar'} onHecho={hecho} onCancelar={cerrar} />}
      {dialogo.tipo === 'editar' && <DialogoEditarCaja caja={caja} onHecho={hecho} onCancelar={cerrar} />}
      {dialogo.tipo === 'inversor' && <DialogoInversor caja={caja} punto={dialogo.punto} onHecho={hecho} onCancelar={cerrar} />}
      {dialogo.tipo === 'apagar' && (
        <DialogoMotivo
          rotulo={`${caja.caja} · CAJA ${caja.posicion} DE LA LÍNEA L${caja.linea}`}
          titulo={`Apagar ${caja.caja}`}
          texto="La caja queda apagada. El historial no se borra."
          confirmar="Apagar caja"
          onConfirmar={async (motivo) => {
            await desactivarCaja(caja.caja, motivo);
            hecho();
          }}
          onCancelar={cerrar}
        />
      )}
      {dialogo.tipo === 'agregarPunto' && (
        <DialogoMotivo
          rotulo={`${caja.caja} · CAJA ${caja.posicion} DE LA LÍNEA L${caja.linea}`}
          titulo={`Agregar un punto a ${caja.caja}`}
          confirmar="Agregar punto"
          onConfirmar={async (motivo) => {
            await accionPunto(caja.caja, 'AGREGAR', motivo, proximaPunto);
            hecho();
          }}
          onCancelar={cerrar}
        />
      )}
      {dialogo.tipo === 'quitarPunto' && ultimaPunto !== null && (
        <DialogoMotivo
          rotulo={`${caja.caja} · CAJA ${caja.posicion} DE LA LÍNEA L${caja.linea}`}
          titulo={`Quitar el punto ${ultimaPunto} de ${caja.caja}`}
          texto="Solo se puede quitar un punto sin CERO asignado."
          confirmar="Quitar punto"
          onConfirmar={async (motivo) => {
            try {
              await accionPunto(caja.caja, 'QUITAR', motivo, ultimaPunto);
            } catch (err) {
              if (err instanceof ErrorAdmin && err.codigo === 'PUNTO_CON_CERO') throw new Error('El punto tiene un CERO asignado.');
              throw err;
            }
            hecho();
          }}
          onCancelar={cerrar}
        />
      )}
    </>
  );

  return (
    <>
      <nav className={styles.crumb} aria-label="Camino">
        <button type="button" className={styles.volver} onClick={() => onDistribucion(caja.linea)}>
          ← Volver
        </button>
        <button type="button" onClick={() => onDistribucion()}>
          Distribución
        </button>
        <i>›</i>
        <button type="button" onClick={() => onDistribucion(caja.linea)}>{`Línea L${caja.linea}`}</button>
        <i>›</i>
        <b aria-current="page">{caja.caja}</b>
      </nav>
      <div className={styles.bodyb}>
        <Arbol caja={caja} sel={sel} onSel={setElegida} celular={celular} />
        <section className={styles.cen} aria-label={`Caja ${caja.caja}`}>
          {acciones}
          {caja.activa ? (
            <div className={styles.figura}>
              <Figura caja={caja} sel={sel} onSel={setElegida} />
            </div>
          ) : (
            <div className={styles.vacioCaja}>
              <p>{`${caja.caja} está apagada: no tiene nodo ni puntos en uso.`}</p>
              <button type="button" className={`${styles.btn} ${styles.pr}`} onClick={() => setDialogo({ tipo: 'activar' })} {...propsEscritura()}>
                <Ico n="power" />
                Activar caja
              </button>
            </div>
          )}
        </section>
        <Ficha caja={caja} planta={planta} sel={sel} detalle={detalle} errorDetalle={error} version={version} onCambio={onCambio} onAbrir={setDialogo} />
      </div>
      {dialogos}
    </>
  );
}
