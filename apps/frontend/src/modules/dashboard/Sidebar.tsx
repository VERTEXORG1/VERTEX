import emblema from '../../assets/vertex-emblema.jpg';
import { ArbolEquipos } from './ArbolEquipos';
import type { CeroCheck } from './ArbolEquipos';
import type { NodoArbol } from './jerarquiaDemo';
import { LogoutIcon } from './LogoutIcon';
import { ConsolaIcon } from '../consola/ConsolaIcon';
import { UsuariosIcon } from './UsuariosIcon';
import styles from './dashboard.module.css';

interface SidebarProps {
  arbol: NodoArbol[];
  ruta: string[];
  onRutaChange: (ruta: string[], elegido?: NodoArbol) => void;
  verificacion: CeroCheck;
  ceroBuscado: string | null;
  onBuscar: (codigo: string) => void;
  /** Estado del motor por CERO (punto del árbol) */
  estados?: Record<string, string | null | undefined>;
  onLogout: () => void;
  /** Opens the user administration; absent for roles without access */
  onUsuarios?: () => void;
  onConsola?: () => void;
}

/** CEROS distintos del árbol (encabezado «Equipos · N CEROS») */
function contarCeros(nodos: NodoArbol[], vistos = new Set<string>()): number {
  for (const n of nodos) {
    if (n.cero) vistos.add(n.cero);
    if (n.hijos) contarCeros(n.hijos, vistos);
  }
  return vistos.size;
}

/** Left panel (desktop and phone landscape): logo, equipment tree, users and logout */
export function Sidebar({ arbol, ruta, onRutaChange, verificacion, ceroBuscado, onBuscar, estados, onLogout, onUsuarios, onConsola }: SidebarProps) {
  const ceros = contarCeros(arbol);
  return (
    <aside className={styles.sidebar}>
      <div className={styles.sidebarLogo}>
        <div className={styles.logoMark}>
          <img src={emblema} alt="" />
        </div>
        <div className={styles.logoMarca}>
          <span className={styles.logoText}>VERTEX</span>
          <small className={styles.logoLema}>Monitoreo de planta</small>
        </div>
      </div>
      <div className={styles.arbolCabecera}>
        Equipos
        {ceros > 0 && <span>{ceros} CEROS</span>}
      </div>
      <nav className={styles.sidebarArbol} aria-label="Equipos">
        <ArbolEquipos nodos={arbol} ruta={ruta} onRutaChange={onRutaChange} verificacion={verificacion} ceroBuscado={ceroBuscado} onBuscar={onBuscar} estados={estados} />
      </nav>
      <div className={styles.sidebarPie}>
      {onConsola && (
        <button type="button" className={`${styles.sidebarItem} ${styles.sidebarConsola}`} onClick={onConsola}>
          <ConsolaIcon className={styles.sidebarIcon} />
          Consola
        </button>
      )}
      {onUsuarios && (
        <button type="button" className={`${styles.sidebarItem} ${styles.sidebarUsuarios}`} onClick={onUsuarios}>
          <UsuariosIcon className={styles.sidebarIcon} />
          Usuarios
        </button>
      )}
      <button type="button" className={`${styles.sidebarItem} ${styles.sidebarLogout}`} onClick={onLogout}>
        <LogoutIcon className={styles.sidebarIcon} />
        Cerrar sesión
      </button>
      </div>
    </aside>
  );
}
