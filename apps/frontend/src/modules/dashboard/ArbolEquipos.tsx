import { useId, useRef, useState } from 'react';
import { textoRuta } from './jerarquiaDemo';
import type { NodoArbol } from './jerarquiaDemo';
import { ArbolGenerico } from './ArbolGenerico';
import styles from './dashboard.module.css';

/** Result of checking the selected CERO against the backend (GET /api/equipos/:codigo) */
export type CeroCheck =
  | { status: 'idle' }
  | { status: 'loading' }
  | { status: 'ok' }
  | { status: 'error'; message: string };

interface ArbolEquiposProps {
  /** The tree (built from GET /api/equipos, or the fixed demo tree) */
  nodos: NodoArbol[];
  /** Ids from the root down: the chosen route */
  ruta: string[];
  /** `elegido`: the node just added to the route (only when going down) */
  onRutaChange: (ruta: string[], elegido?: NodoArbol) => void;
  /** Check of the CERO equipment in the route, shown next to it */
  verificacion: CeroCheck;
}

function Verificacion({ estado }: { estado: CeroCheck }) {
  if (estado.status === 'loading') {
    return <span className={styles.arbolSpinner} role="status" aria-label="Verificando equipo" />;
  }
  if (estado.status === 'ok') {
    return (
      <span className={`${styles.arbolCheck} ${styles.arbolCheckOk}`} role="status" aria-label="Equipo verificado" title="Equipo verificado">
        ✓
      </span>
    );
  }
  if (estado.status === 'error') {
    return (
      <span className={`${styles.arbolCheck} ${styles.arbolCheckError}`} aria-hidden="true" title={estado.message}>
        !
      </span>
    );
  }
  return null;
}

/**
 * Árbol de equipos (Área → Sección → Grupo → Equipo → Componente) sobre `ArbolGenerico`:
 * acordeón solo en las áreas y, junto al CERO de la ruta, el resultado de verificarlo.
 */
export function ArbolEquipos({ nodos, ruta, onRutaChange, verificacion }: ArbolEquiposProps) {
  return (
    <ArbolGenerico
      nodos={nodos}
      ruta={ruta}
      onRutaChange={onRutaChange}
      ariaLabel="Equipos de la planta"
      acordeonRaiz
      // La verificación es del CERO de la ruta (el equipo o su Motor elegido)
      adorno={(o, enRuta) => (o.cero && enRuta ? <Verificacion estado={verificacion} /> : null)}
      mensaje={(o, enRuta) => (o.cero && enRuta && verificacion.status === 'error' ? verificacion.message : null)}
    />
  );
}

/**
 * Phone portrait: the route in one line under the header; tapping it opens
 * the tree. It closes by itself when an equipment or a component is chosen.
 */
export function ArbolMovil(props: ArbolEquiposProps) {
  const [abierto, setAbierto] = useState(false);
  const panelId = useId();
  const boton = useRef<HTMLButtonElement>(null);
  const texto = textoRuta(props.ruta, props.nodos);

  return (
    <div className={styles.arbolMovil}>
      <button
        ref={boton}
        type="button"
        className={styles.arbolMovilBoton}
        aria-expanded={abierto}
        aria-controls={panelId}
        onClick={() => setAbierto((a) => !a)}
      >
        <span className={styles.arbolMovilRuta} title={texto || undefined}>
          {/* Long routes are cut at the start, so the equipment stays visible */}
          <bdi>{texto || 'Elige un equipo'}</bdi>
        </span>
        <svg className={styles.arbolMovilFlecha} width="12" height="8" viewBox="0 0 12 8" aria-hidden="true">
          <path d="M1 1.5l5 5 5-5" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" />
        </svg>
      </button>
      {abierto && (
        <div id={panelId} className={styles.arbolMovilPanel}>
          <ArbolEquipos
            {...props}
            onRutaChange={(ruta, elegido) => {
              props.onRutaChange(ruta, elegido);
              if (elegido?.nivel === 'equipo' || elegido?.nivel === 'componente') {
                setAbierto(false);
                boton.current?.focus();
              }
            }}
          />
        </div>
      )}
    </div>
  );
}
