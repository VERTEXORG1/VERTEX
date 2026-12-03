import { useState } from 'react';
import type { CSSProperties, ReactNode } from 'react';
import styles from './dashboard.module.css';

/** Mínimo que pide el árbol de cualquier jerarquía (equipos de planta, consola de administración…) */
export interface NodoGenerico<T> {
  /** Único en todo el árbol: el id del padre más "/" y el nombre */
  id: string;
  nombre: string;
  hijos?: T[];
}

export interface ArbolGenericoProps<T extends NodoGenerico<T>> {
  nodos: T[];
  /** Ids desde la raíz: la ruta elegida */
  ruta: string[];
  /** `elegido`: el nodo recién añadido a la ruta */
  onRutaChange: (ruta: string[], elegido?: T) => void;
  ariaLabel: string;
  /** Solo un área abierta a la vez (la raíz es un acordeón); sin esto cada nodo se abre libremente */
  acordeonRaiz?: boolean;
  /** Adorno a la derecha del nombre (ícono de verificación, insignia…) */
  adorno?: (nodo: T, enRuta: boolean) => ReactNode;
  /** Mensaje bajo la fila del nodo (error) */
  mensaje?: (nodo: T, enRuta: boolean) => string | null;
  /** Hoja que muestra la flecha como una fila más (p. ej. "Buscar"), sin abrir nada */
  conFlecha?: (nodo: T) => boolean;
  /** Ícono pequeño antes del nombre (recuadro en «L», boceto D6) */
  icono?: (nodo: T) => ReactNode;
}

const Flecha = () => (
  <svg className={styles.arbolFlecha} width="16" height="16" viewBox="0 0 16 16" aria-hidden="true">
    <path d="M6 3.5l4.5 4.5L6 12.5" fill="none" stroke="currentColor" strokeWidth="1.2" strokeLinecap="round" strokeLinejoin="round" />
  </svg>
);

/** Sangría de una fila (y de la línea guía de sus hijos): su profundidad */
const sangria = (nivel: number) => ({ '--nivel': nivel }) as CSSProperties;

/** Raíz (área) de un nodo: la primera parte de su id */
const raizDe = (id: string) => id.split('/')[0];

/**
 * Árbol genérico estilo explorador de VS Code: la flecha abre o cierra un nodo y sus hijos siguen
 * visibles; el nombre elige el nodo (la ruta) y lo abre; el nombre del nodo elegido y abierto lo cierra.
 * Lo usan el árbol de equipos del dashboard y el de la consola.
 */
export function ArbolGenerico<T extends NodoGenerico<T>>({
  nodos,
  ruta,
  onRutaChange,
  ariaLabel,
  acordeonRaiz = false,
  adorno,
  mensaje,
  conFlecha,
  icono,
}: ArbolGenericoProps<T>) {
  // Al montar (F5, panel del teléfono) la ruta elegida está abierta
  const [expandidos, setExpandidos] = useState<ReadonlySet<string>>(() => new Set(ruta));
  const elegido = ruta.at(-1);

  const abrir = (id: string) =>
    setExpandidos((actual) => {
      if (!acordeonRaiz) return new Set(actual).add(id);
      const raiz = raizDe(id);
      // Acordeón de raíz: todo lo que cuelga de otra área se cierra
      const siguiente = new Set([...actual].filter((e) => raizDe(e) === raiz));
      siguiente.add(id);
      return siguiente;
    });

  const cerrar = (id: string) =>
    setExpandidos((actual) => {
      // Cerrar un área olvida sus niveles; los nodos internos conservan los suyos (VS Code)
      const raiz = acordeonRaiz && !id.includes('/');
      return new Set([...actual].filter((e) => e !== id && !(raiz && raizDe(e) === id)));
    });

  /** Filas de un nivel (`nivel` = su profundidad; `camino` = ids de sus padres) */
  const filas = (opciones: T[], nivel: number, camino: string[]): ReactNode =>
    opciones.map((o) => {
      const hijos = o.hijos ?? [];
      const abierto = hijos.length > 0 && expandidos.has(o.id);
      const esElegido = o.id === elegido;
      const enRuta = ruta.includes(o.id);
      const texto = mensaje?.(o, enRuta) ?? null;

      const elegir = () => {
        if (hijos.length) {
          if (!abierto) abrir(o.id);
          else if (esElegido) cerrar(o.id);
        }
        onRutaChange([...camino, o.id], o);
      };

      return (
        <li key={o.id} className={styles.arbolItem}>
          <div
            className={`${styles.arbolFila} ${enRuta ? styles.arbolRuta : ''} ${esElegido ? styles.arbolElegido : ''}`}
            style={sangria(nivel)}
          >
            {hijos.length ? (
              <button
                type="button"
                className={styles.arbolBoton}
                aria-label={`${abierto ? 'Contraer' : 'Expandir'} ${o.nombre}`}
                aria-expanded={abierto}
                title={`${abierto ? 'Contraer' : 'Expandir'} ${o.nombre}`}
                onClick={() => (abierto ? cerrar(o.id) : abrir(o.id))}
              >
                <Flecha />
              </button>
            ) : (
              // Una hoja conserva el hueco de la flecha: los nombres quedan alineados
              <span className={styles.arbolBoton} aria-hidden="true">
                {conFlecha?.(o) && <Flecha />}
              </span>
            )}
            {icono?.(o)}
            <button
              type="button"
              className={styles.arbolNombre}
              title={o.nombre}
              aria-current={esElegido ? 'location' : undefined}
              onClick={elegir}
            >
              {o.nombre}
            </button>
            {adorno?.(o, enRuta)}
          </div>
          {texto && (
            <p className={styles.arbolError} style={sangria(nivel + 1)} role="alert">
              {texto}
            </p>
          )}
          {abierto && (
            // Su línea guía va del primer hijo al último
            <ul className={styles.arbolGrupo} style={sangria(nivel)}>
              {filas(hijos, nivel + 1, [...camino, o.id])}
            </ul>
          )}
        </li>
      );
    });

  return (
    <ul className={styles.arbol} aria-label={ariaLabel}>
      {filas(nodos, 0, [])}
    </ul>
  );
}
