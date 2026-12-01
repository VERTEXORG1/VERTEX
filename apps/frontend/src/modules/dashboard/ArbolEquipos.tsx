import { useEffect, useId, useRef, useState } from 'react';
import { codigoDeNumero, numeroDeCodigo, RUTA_BUSCADOR, textoRuta } from './jerarquiaDemo';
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
  /** CERO searched in the "CEROS" row (null: none yet) */
  ceroBuscado: string | null;
  /** A number typed in the "CEROS" row: show that CERO */
  onBuscar: (codigo: string) => void;
}

/** Wait after the last key before searching (Enter searches at once) */
const ESPERA_BUSQUEDA_MS = 700;

/**
 * Search box of the "CEROS" row: the number of a CERO ("18", "6"…). It
 * searches on Enter or a moment after the last key; only digits, up to 3.
 */
function BuscadorCeros({ ceroBuscado, onBuscar }: Pick<ArbolEquiposProps, 'ceroBuscado' | 'onBuscar'>) {
  const [texto, setTexto] = useState(() => (ceroBuscado ? numeroDeCodigo(ceroBuscado) : ''));
  const ultimo = useRef(ceroBuscado);
  const id = useId();

  const buscar = (valor: string) => {
    const codigo = codigoDeNumero(valor);
    if (codigo && codigo !== ultimo.current) {
      ultimo.current = codigo;
      onBuscar(codigo);
    }
  };

  useEffect(() => {
    const t = window.setTimeout(() => buscar(texto), ESPERA_BUSQUEDA_MS);
    return () => window.clearTimeout(t);
    // eslint-disable-next-line react-hooks/exhaustive-deps -- only a new text starts the wait
  }, [texto]);

  return (
    <>
      <input
        id={id}
        type="text"
        inputMode="numeric"
        aria-label="Buscar CERO por número"
        className={styles.arbolBuscador}
        placeholder="CERO #"
        title="Escribe el número del CERO, p. ej. 18"
        maxLength={3}
        value={texto}
        onChange={(e) => setTexto(e.target.value.replace(/\D/g, '').slice(0, 3))}
        onKeyDown={(e) => {
          if (e.key === 'Enter') {
            ultimo.current = null;
            buscar(texto);
          }
        }}
      />
    </>
  );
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
export function ArbolEquipos({ nodos, ruta, onRutaChange, verificacion, ceroBuscado, onBuscar }: ArbolEquiposProps) {
  // The CERO shown by a node: its own, or the searched one for the "CEROS" row
  const conCero = (o: NodoArbol) => !!o.cero || (o.nivel === 'buscador' && !!ceroBuscado);
  return (
    <ArbolGenerico
      nodos={nodos}
      ruta={ruta}
      onRutaChange={onRutaChange}
      ariaLabel="Equipos de la planta"
      acordeonRaiz
      conFlecha={(o) => o.nivel === 'buscador'}
      // La verificación es del CERO de la ruta (el equipo o su Motor elegido, o el buscado)
      adorno={(o, enRuta) => (
        <>
          {o.nivel === 'buscador' && <BuscadorCeros ceroBuscado={ceroBuscado} onBuscar={onBuscar} />}
          {conCero(o) && enRuta && <Verificacion estado={verificacion} />}
        </>
      )}
      mensaje={(o, enRuta) => (conCero(o) && enRuta && verificacion.status === 'error' ? verificacion.message : null)}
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
  // The "CEROS" row adds the searched CERO to the route text
  const enBuscador = props.ruta.at(-1) === RUTA_BUSCADOR.at(-1);
  const texto = textoRuta(props.ruta, props.nodos) + (enBuscador && props.ceroBuscado ? ` › ${props.ceroBuscado}` : '');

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
            onBuscar={(codigo) => {
              props.onBuscar(codigo);
              setAbierto(false);
              boton.current?.focus();
            }}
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
