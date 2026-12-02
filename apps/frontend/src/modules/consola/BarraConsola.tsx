import { leerSesion } from '../auth/auth.service';
import { useCambiosEstado } from './cambios/useCambiosEstado';
import { Cabecera, CabeceraCelular } from './comun';
import { Simbolos } from './Iconos';
import styles from './d4.module.css';

/** Secciones de la consola que se abren desde la barra del dashboard */
export type SeccionConsola = 'distribucion' | 'cambios' | 'registro' | 'produccion';

interface BarraConsolaProps {
  onSeccion: (s: SeccionConsola) => void;
  onLogout: () => void;
  /** Teléfono: solo las pestañas (bajo la cabecera del dashboard); computador: la barra sin logo */
  celular: boolean;
}

/**
 * Los botones de la consola puestos en el dashboard (solo ADMINISTRADOR, nunca en demo), con "Dashboard" activo.
 * El logo no se repite: el dashboard conserva su menú azul con el logo grande (computador) y su cabecera (teléfono).
 */
export function BarraConsola({ onSeccion, onLogout, celular }: BarraConsolaProps) {
  const cambios = useCambiosEstado();
  const sesion = leerSesion();
  const rol = `Administrador${sesion?.username ? ` · ${sesion.username}` : ''}`;
  const comunes = {
    dashboard: true,
    onVolver: () => {},
    onDistribucion: () => onSeccion('distribucion'),
    onCambios: () => onSeccion('cambios'),
    onRegistro: () => onSeccion('registro'),
    onProduccion: () => onSeccion('produccion'),
    onLogout,
    pendientes: cambios.lista?.pendientes_total ?? 0,
  };
  return (
    <div className={`${styles.root} ${styles.soloBarra}`}>
      <Simbolos />
      {celular ? <CabeceraCelular {...comunes} sinLogo /> : <Cabecera rol={rol} {...comunes} sinLogo />}
    </div>
  );
}
