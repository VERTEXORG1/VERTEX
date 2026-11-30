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
  onLogout: () => void;
  /** Opens the user administration; absent for roles without access */
  onUsuarios?: () => void;
  onConsola?: () => void;
}

/** Left panel (desktop and phone landscape): logo, equipment tree, users and logout */
export function Sidebar({ arbol, ruta, onRutaChange, verificacion, ceroBuscado, onBuscar, onLogout, onUsuarios, onConsola }: SidebarProps) {
  return (
    <aside className={styles.sidebar}>
      <div className={styles.sidebarLogo}>
        <div className={styles.logoMark}>
          <img src={emblema} alt="" />
        </div>
        <span className={styles.logoText}>VERTEX</span>
      </div>
      <nav className={styles.sidebarArbol} aria-label="Equipos">
        <ArbolEquipos nodos={arbol} ruta={ruta} onRutaChange={onRutaChange} verificacion={verificacion} ceroBuscado={ceroBuscado} onBuscar={onBuscar} />
      </nav>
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
    </aside>
  );
}
