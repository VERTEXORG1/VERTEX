import { useEffect, useId, useRef, useState } from 'react';
import { codigoDeNumero, numeroDeCodigo, RUTA_BUSCADOR, textoRuta } from './jerarquiaDemo';
import type { NodoArbol } from './jerarquiaDemo';
import { ArbolGenerico } from './ArbolGenerico';
import { COLOR_SONDA } from './colores';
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
  /** Estado del motor por código de CERO (punto del árbol); sin dato: punto hueco */
  estados?: Record<string, string | null | undefined>;
}

/** Punto de estado del CERO: verde = Encendido, gris = Apagado, rojo = evento u otro; hueco = sin dato */
function PuntoEstado({ estado }: { estado: string | null | undefined }) {
  const color = !estado ? null : estado === 'ENCENDIDO' ? COLOR_SONDA.verde : estado === 'APAGADO' ? COLOR_SONDA.gris : COLOR_SONDA.rojo;
  const texto = !estado
    ? 'Estado del motor sin dato todavía'
    : estado === 'ENCENDIDO'
      ? 'Encendido'
      : estado === 'APAGADO'
        ? 'Apagado'
        : estado === 'EVENTO'
          ? 'Evento'
          : 'Mantenimiento';
  return (
    <span
      className={`${styles.arbolPunto} ${color ? '' : styles.arbolPuntoSinDato}`}
      style={color ? { background: color } : undefined}
      role="img"
      aria-label={texto}
      title={texto}
    />
  );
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
  // Verificado: sin chulo (02/12/2026); el CERO elegido ya se distingue por su fila resaltada
  if (estado.status === 'error') {
    return (
      <span className={`${styles.arbolCheck} ${styles.arbolCheckError}`} aria-hidden="true" title={estado.message}>
        !
      </span>
    );
  }
  return null;
}

/** Ícono de cada fila según su nivel (recuadro en «L», boceto D6 del 02/12/2026) */
function IconoNodo({ nodo }: { nodo: NodoArbol }) {
  const trazo =
    nodo.nivel === 'buscador' ? (
      <>
        <circle cx="6.5" cy="6.5" r="4" />
        <path d="M9.5 9.5L13 13" />
      </>
    ) : nodo.nombre === 'Disponibles' ? (
      <>
        <rect x="2.5" y="4" width="11" height="9" rx="1.2" />
        <path d="M2.5 7h11M6.5 9.5h3" />
      </>
    ) : nodo.nivel === 'area' ? (
      <path d="M2 14V6.5L8 2.5l6 4V14M2 14h12M6.5 14v-4h3v4" />
    ) : nodo.nivel === 'equipo' ? (
      <>
        <circle cx="8" cy="8" r="5.5" />
        <circle cx="8" cy="8" r="2" />
      </>
    ) : nodo.nivel === 'componente' ? (
      <>
        <circle cx="8" cy="8" r="2.2" />
        <path d="M8 2v2.2M8 11.8V14M2 8h2.2M11.8 8H14M3.8 3.8l1.5 1.5M10.7 10.7l1.5 1.5M3.8 12.2l1.5-1.5M10.7 5.3l1.5-1.5" />
      </>
    ) : (
      <path d="M2 5h12M2 11h12M4.5 5v6M8 5v6M11.5 5v6" />
    );
  return (
    <svg className={`${styles.arbolIcono} ${nodo.nivel === 'buscador' ? styles.arbolIconoBuscar : ''}`} width="14" height="14" viewBox="0 0 16 16" aria-hidden="true">
      {trazo}
    </svg>
  );
}

/**
 * Árbol de equipos (Área → Sección → Grupo → Equipo → Componente) sobre `ArbolGenerico`:
 * acordeón solo en las áreas y, junto al CERO de la ruta, el resultado de verificarlo.
 */
export function ArbolEquipos({ nodos, ruta, onRutaChange, verificacion, ceroBuscado, onBuscar, estados }: ArbolEquiposProps) {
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
      icono={(o) => <IconoNodo nodo={o} />}
      // La verificación es del CERO de la ruta (el equipo o su Motor elegido, o el buscado)
      adorno={(o, enRuta) => (
        <>
          {o.nivel === 'buscador' && <BuscadorCeros ceroBuscado={ceroBuscado} onBuscar={onBuscar} />}
          {o.nombre === 'Disponibles' && o.hijos && <span className={styles.arbolCuenta}>{o.hijos.length}</span>}
          {conCero(o) && enRuta && <Verificacion estado={verificacion} />}
          {o.nivel === 'equipo' && o.cero && <PuntoEstado estado={estados?.[o.cero]} />}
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
