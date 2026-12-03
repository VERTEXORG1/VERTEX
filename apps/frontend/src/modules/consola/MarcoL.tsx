import { useState } from 'react';
import type { ReactNode, Ref } from 'react';
import emblema from '../../assets/vertex-emblema.jpg';
import { BarraL } from './BarraL';
import type { PestanaL } from './BarraL';
import { Ico } from './Iconos';
import { RequiereAdmin } from './RequiereAdmin';
import { Simbolos } from './Iconos';
import styles from './distribucion/marcoL.module.css';
import base from './d4.module.css';

/**
 * Recuadro en «L» de la consola (boceto D6, 02/12/2026): columna izquierda propia de cada pantalla
 * (logo arriba, Cerrar sesión abajo) + barra con las pestañas. Las pantallas reciben `marco` y le
 * entregan su columna y su cuerpo; así el estado de los filtros vive en la pantalla y no en ConsolaPage.
 */
export type Marco = (columna: ReactNode, cuerpo: ReactNode) => ReactNode;

/** Marco de relleno (pruebas o pantallas sueltas): la columna y el cuerpo, uno tras otro */
export const SIN_MARCO: Marco = (columna, cuerpo) => (
  <>
    {columna}
    {cuerpo}
  </>
);

interface ColumnaMarcoProps {
  etiqueta: string;
  onLogout: () => void;
  children: ReactNode;
  /** Arriba de «Cerrar sesión» (p. ej. el modo claro u oscuro) */
  pieExtra?: ReactNode;
}

/** Columna del marco: franja del logo, el contenido de la pantalla y «Cerrar sesión» al pie */
export function ColumnaMarco({ etiqueta, onLogout, children, pieExtra }: ColumnaMarcoProps) {
  return (
    <aside className={styles.col} aria-label={etiqueta}>
      <div className={styles.logo}>
        <span className={styles.marca}>
          <img src={emblema} alt="" />
        </span>
        <span className={styles.nombre}>
          <b>VERTEX</b>
          <small>Monitoreo de planta</small>
        </span>
      </div>
      {children}
      <div className={styles.pie}>
        {pieExtra && <div className={styles.pieExtra}>{pieExtra}</div>}
        <button type="button" className={styles.salir} onClick={onLogout}>
          <Ico n="salir" size={16} />
          <span className={styles.salirTexto}>Cerrar sesión</span>
        </button>
      </div>
    </aside>
  );
}

interface MarcoLProps {
  pestanas: PestanaL[];
  usuario: string;
  columna: ReactNode;
  contenidoRef?: Ref<HTMLDivElement>;
  children: ReactNode;
}

/** Columna + barra de pestañas + contenido que desplaza por dentro */
export function MarcoL({ pestanas, usuario, columna, contenidoRef, children }: MarcoLProps) {
  return (
    <RequiereAdmin>
      <div className={`${base.root} ${styles.marco}`}>
        <Simbolos />
        {columna}
        <div className={styles.derecha}>
          <BarraL pestanas={pestanas} usuario={usuario} rol="Administrador" bateria={null} etiqueta="Secciones de la consola" />
          <div className={styles.contenido} ref={contenidoRef}>
            {children}
          </div>
        </div>
      </div>
    </RequiereAdmin>
  );
}

export interface NodoColumna {
  id: string;
  texto: string;
  /** Número a la derecha (conteo) */
  cuenta?: number;
  hijos?: NodoColumna[];
  /** Solo despliega (no se elige): «Líneas», «Estados» */
  soloAbre?: boolean;
  titulo?: string;
}

interface ArbolColumnaProps {
  nodos: NodoColumna[];
  /** Ids resaltados */
  elegidos: string[];
  onElegir: (id: string) => void;
  etiqueta: string;
  /** Ids abiertos al principio */
  abiertosIni?: string[];
}

/** Árbol de la columna, con flechas como el del dashboard: la flecha abre o cierra; el nombre elige (y abre) */
export function ArbolColumna({ nodos, elegidos, onElegir, etiqueta, abiertosIni = [] }: ArbolColumnaProps) {
  const [abiertos, setAbiertos] = useState<Set<string>>(() => new Set(abiertosIni));
  const alternar = (id: string) =>
    setAbiertos((a) => {
      const n = new Set(a);
      if (n.has(id)) n.delete(id);
      else n.add(id);
      return n;
    });

  const pintar = (n: NodoColumna) => {
    const hijos = n.hijos?.length ? n.hijos : null;
    const abierto = !!hijos && abiertos.has(n.id);
    const elegido = elegidos.includes(n.id);
    const alNombre = () => {
      if (n.soloAbre) alternar(n.id);
      else {
        onElegir(n.id);
        if (hijos && !abiertos.has(n.id)) alternar(n.id);
      }
    };
    return (
      <li key={n.id}>
        <div className={`${styles.nodoFila} ${elegido ? styles.nodoElegido : ''}`}>
          {hijos ? (
            <button type="button" className={`${styles.nodoFlecha} ${abierto ? styles.abierto : ''}`} aria-label={`${abierto ? 'Cerrar' : 'Desplegar'} ${n.texto}`} aria-expanded={abierto} onClick={() => alternar(n.id)}>
              <Ico n="chev" size={10} className={styles.chev} />
            </button>
          ) : (
            <span className={styles.nodoFlecha} aria-hidden="true" />
          )}
          <button type="button" className={styles.nodoNombre} aria-current={elegido ? 'true' : undefined} onClick={alNombre} title={n.titulo}>
            <span>{n.texto}</span>
            {n.cuenta !== undefined && <b>{n.cuenta}</b>}
          </button>
        </div>
        {abierto && hijos && <ul className={styles.nodoHijos}>{hijos.map(pintar)}</ul>}
      </li>
    );
  };

  return (
    <ul className={styles.nodos} aria-label={etiqueta}>
      {nodos.map(pintar)}
    </ul>
  );
}

/** Lista plana de la columna (Cambios de estado): fila con nombre y número */
export function FilaColumna({ texto, cuenta, activa, alta, onClick }: { texto: string; cuenta: number; activa: boolean; alta?: boolean; onClick: () => void }) {
  return (
    <button type="button" className={`${styles.itemCol} ${activa ? styles.itemElegido : ''}`} aria-pressed={activa} onClick={onClick}>
      <span>{texto}</span>
      <b className={alta && cuenta > 0 ? styles.alerta : undefined}>{cuenta}</b>
    </button>
  );
}

export function TituloColumna({ children }: { children: ReactNode }) {
  return <div className={styles.cab}>{children}</div>;
}
