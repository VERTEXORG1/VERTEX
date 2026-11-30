import { useState } from 'react';
import { ErrorAdmin } from '../adminApi';
import { DialogoEditarCaja } from '../dialogos/DialogoEditarCaja';
import { DialogoInversor } from '../dialogos/DialogoInversor';
import { DialogoMotivo } from '../dialogos/DialogoMotivo';
import { FormularioActivar } from '../dialogos/FormularioActivar';
import { Ico } from '../Iconos';
import { propsEscritura } from '../lectura';
import { accionToma, desactivarCaja, retirarNodo } from '../planta.service';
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
  const t = c.tomas.find((x) => x.cero) ?? c.tomas[0];
  if (t) return { tipo: t.cero ? 'cero' : 'inversor', toma: t.toma };
  return { tipo: c.activa ? 'nodo' : 'caja' };
};

/** Cuadro B del boceto D4: SOLO la caja elegida, con árbol a la izquierda, figura al centro y ficha a la derecha */
export function CajaPage({ caja, planta, version, onCambio, onDistribucion, celular = false, activarInicial = false }: CajaPageProps) {
  const [elegida, setElegida] = useState<Seleccion>(() => seleccionInicial(caja));
  const [dialogo, setDialogo] = useState<DialogoCaja | null>(activarInicial && !caja.activa ? { tipo: 'activar' } : null);
  const { detalle, error } = useDetalleCaja(caja.caja, version);

  // Si la toma elegida ya no existe (se quitó), la ficha vuelve a la caja
  const sel: Seleccion = elegida.toma !== undefined && !caja.tomas.some((t) => t.toma === elegida.toma) ? { tipo: 'caja' } : elegida;
  const n = caja.tomas.length;
  const ultimaToma = n ? Math.max(...caja.tomas.map((t) => t.toma)) : null;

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
      <button type="button" className={btn} onClick={() => setDialogo({ tipo: 'agregarToma' })} aria-label="+ Toma" {...propsEscritura()}>
        <Ico n="mas" />
        Toma
      </button>
      <button type="button" className={btn} onClick={() => setDialogo({ tipo: 'quitarToma' })} aria-label="− Toma" {...propsEscritura({ disabled: ultimaToma === null })}>
        <Ico n="menos" />
        Toma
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
      {dialogo.tipo === 'inversor' && <DialogoInversor caja={caja} toma={dialogo.toma} onHecho={hecho} onCancelar={cerrar} />}
      {dialogo.tipo === 'apagar' && (
        <DialogoMotivo
          rotulo={`${caja.caja} · CAJA ${caja.posicion} DE LA LÍNEA L${caja.linea}`}
          titulo={`Apagar ${caja.caja}`}
          texto={caja.nodo ? 'La caja tiene nodo: primero hay que retirarlo.' : 'La caja queda apagada. El historial no se borra.'}
          confirmar="Apagar caja"
          onConfirmar={async (motivo) => {
            try {
              await desactivarCaja(caja.caja, motivo);
            } catch (err) {
              if (err instanceof ErrorAdmin && err.codigo === 'CAJA_CON_NODO') throw new Error('Primero retira el nodo');
              throw err;
            }
            hecho();
          }}
          onCancelar={cerrar}
        />
      )}
      {dialogo.tipo === 'retirar' && caja.nodo && (
        <DialogoMotivo
          rotulo={`${caja.caja} · CAJA ${caja.posicion} DE LA LÍNEA L${caja.linea}`}
          titulo={`Retirar el nodo de ${caja.caja}`}
          texto={`El nodo ${caja.nodo.nombre} queda sin caja. El historial se conserva.`}
          confirmar="Retirar nodo"
          onConfirmar={async (motivo) => {
            await retirarNodo(caja.nodo!.mac, motivo);
            hecho();
          }}
          onCancelar={cerrar}
        />
      )}
      {dialogo.tipo === 'agregarToma' && (
        <DialogoMotivo
          rotulo={`${caja.caja} · CAJA ${caja.posicion} DE LA LÍNEA L${caja.linea}`}
          titulo={`Agregar una toma a ${caja.caja}`}
          confirmar="Agregar toma"
          onConfirmar={async (motivo) => {
            await accionToma(caja.caja, 'AGREGAR', motivo);
            hecho();
          }}
          onCancelar={cerrar}
        />
      )}
      {dialogo.tipo === 'quitarToma' && ultimaToma !== null && (
        <DialogoMotivo
          rotulo={`${caja.caja} · CAJA ${caja.posicion} DE LA LÍNEA L${caja.linea}`}
          titulo={`Quitar la toma ${ultimaToma} de ${caja.caja}`}
          texto="Solo se puede quitar una toma sin inversor asignado."
          confirmar="Quitar toma"
          onConfirmar={async (motivo) => {
            try {
              await accionToma(caja.caja, 'QUITAR', motivo, ultimaToma);
            } catch (err) {
              if (err instanceof ErrorAdmin && err.codigo === 'TOMA_CON_INVERSOR') throw new Error('La toma tiene un inversor asignado.');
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
              <p>{`${caja.caja} está apagada: no tiene nodo ni tomas en uso.`}</p>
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
