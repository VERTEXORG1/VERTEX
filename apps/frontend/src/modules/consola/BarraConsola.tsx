import { leerSesion } from '../auth/auth.service';
import type { BateriaData } from '../dashboard/bateria.service';
import type { BackendState } from '../dashboard/useBackend';
import { useCambiosEstado } from './cambios/useCambiosEstado';
import { BarraL, ICONOS_L } from './BarraL';
import type { PestanaL } from './BarraL';
import { CabeceraCelular } from './comun';
import { Simbolos } from './Iconos';
import styles from './d4.module.css';

/** Secciones de la consola que se abren desde la barra del dashboard */
export type SeccionConsola = 'distribucion' | 'cambios' | 'registro' | 'produccion' | 'minado';

interface BarraConsolaProps {
  onSeccion: (s: SeccionConsola) => void;
  onLogout: () => void;
  /** Teléfono: solo las pestañas (bajo la cabecera del dashboard); computador: la barra sin logo */
  celular: boolean;
  /** Batería del prototipo del CERO elegido (null: ninguno elegido), en la barra del computador */
  bateria?: BackendState<BateriaData> | null;
}

/**
 * Los botones de la consola puestos en el dashboard (solo ADMINISTRADOR, nunca en demo), con "Dashboard" activo.
 * El logo no se repite: el dashboard conserva su menú azul con el logo grande (computador) y su cabecera (teléfono).
 */
export function BarraConsola({ onSeccion, onLogout, celular, bateria }: BarraConsolaProps) {
  const cambios = useCambiosEstado();
  const sesion = leerSesion();
  const comunes = {
    dashboard: true,
    onVolver: () => {},
    onDistribucion: () => onSeccion('distribucion'),
    onCambios: () => onSeccion('cambios'),
    onRegistro: () => onSeccion('registro'),
    onProduccion: () => onSeccion('produccion'),
    onMinado: () => onSeccion('minado'),
    onLogout,
    pendientes: cambios.lista?.pendientes_total ?? 0,
  };
  if (!celular) {
    // Computador: barra del recuadro en «L» (boceto D6, 02/12/2026); Cerrar sesión está en la columna
    const pestanas: PestanaL[] = [
      { clave: 'dashboard', texto: 'Dashboard', icono: ICONOS_L.dashboard, activa: true },
      { clave: 'distribucion', texto: 'Distribución', icono: ICONOS_L.distribucion, onClick: comunes.onDistribucion },
      { clave: 'cambios', texto: 'Cambios de estado', icono: ICONOS_L.cambios, cuenta: comunes.pendientes, onClick: comunes.onCambios },
      { clave: 'registro', texto: 'Registro de cambios', icono: ICONOS_L.registro, onClick: comunes.onRegistro },
      { clave: 'produccion', texto: 'Producción', icono: ICONOS_L.produccion, onClick: comunes.onProduccion },
      { clave: 'minado', texto: 'Errores del minado', icono: ICONOS_L.minado, onClick: comunes.onMinado },
    ];
    return <BarraL pestanas={pestanas} usuario={sesion?.username ?? ''} rol="Administrador" bateria={bateria} />;
  }
  return (
    <div className={`${styles.root} ${styles.soloBarra}`}>
      <Simbolos />
      <CabeceraCelular {...comunes} sinLogo />
    </div>
  );
}
