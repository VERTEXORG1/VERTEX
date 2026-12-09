import { useState } from 'react';
import emblema from '../../assets/vertex-emblema.jpg';
import { Ico } from './Iconos';
import type { NombreIcono } from './Iconos';
import { BarraEspacio } from './espacio/BarraEspacio';
import { MARCAS } from './marcas';
import styles from './d4.module.css';
import { guardarTema, useTema } from './tema';

export function Emblema({ chico = false }: { chico?: boolean }) {
  return (
    <span className={`${styles.emb} ${chico ? styles.sm : ''}`} role="img" aria-label="Emblema VERTEX">
      <img src={emblema} alt="" />
    </span>
  );
}

export function Pill({ fondo, tinta, icono, children }: { fondo: string; tinta: string; icono: NombreIcono; children: string }) {
  return (
    <span className={styles.pill} style={{ background: fondo, color: tinta }}>
      <Ico n={icono} size={12} />
      {children}
    </span>
  );
}

/** Marca gris "Pendiente": lo que la API aún no da (llega en la Etapa 3 o 4) */
export function PillPendiente() {
  return (
    <Pill fondo="#9FB2BF" tinta="#0E2530" icono="sin">
      Pendiente
    </Pill>
  );
}

/** `sin`: marcas que ya no van en la leyenda (p. ej. la Baliza, que pasó a la columna del recuadro en «L») */
export function LeyendaMarcas({ sin = [] }: { sin?: string[] }) {
  return (
    <div className={styles.leg}>
      <h4>
        CÓMO LEER
        <br />
        LAS MARCAS
      </h4>
      {MARCAS.filter((m) => !sin.includes(m.nombre)).map((m) => (
        <div key={m.nombre}>
          <Pill fondo={m.fondo} tinta={m.tinta} icono={m.icono}>
            {m.nombre}
          </Pill>
          <p>{m.explica}</p>
        </div>
      ))}
    </div>
  );
}

/** Riel de tres avisos: llegan en la Etapa 3 */
export function RielAvisos() {
  return (
    <>
      <div className={`${styles.pc} ${styles.r}`}>
        <b className={styles.n}>—</b>
        <div>
          <h3>
            <Ico n="baliza" size={12} />
            Baliza encendida
          </h3>
          <p>Pendiente · llega en la Etapa 3</p>
        </div>
      </div>
      <div className={`${styles.pc} ${styles.v}`}>
        <b className={styles.n}>—</b>
        <div>
          <h3>
            <Ico n="huer" size={12} />
            Sesiones huérfanas
          </h3>
          <p>Pendiente · llega en la Etapa 3</p>
        </div>
      </div>
      <div className={`${styles.pc} ${styles.o}`}>
        <b className={styles.n}>—</b>
        <div>
          <h3>
            <Ico n="alerta" size={12} />
            Avisos de 24 h
          </h3>
          <p>Pendiente · llega en la Etapa 3</p>
        </div>
      </div>
    </>
  );
}

export { BarraEspacio };

interface CabeceraProps {
  rol: string;
  onVolver: () => void;
  onDistribucion: () => void;
  onLogout: () => void;
  /** Dentro de una caja: aparece la pestaña "Detalle" (activa) y "Distribución" deja de estarlo */
  detalle?: boolean;
  /** Pestaña "Cambios de estado" (F04, punto 2) activa */
  cambios?: boolean;
  onCambios?: () => void;
  /** Pestaña "Registro de cambios" activa */
  registro?: boolean;
  onRegistro?: () => void;
  /** Pestaña "Producción" (programa de producción, E6c) activa */
  produccion?: boolean;
  onProduccion?: () => void;
  /** Pestaña «Errores del minado» (F07) activa */
  minado?: boolean;
  onMinado?: () => void;
  /** Avisos pendientes: contador rojo junto a "Cambios de estado" */
  pendientes?: number;
  /** La barra está puesta en el dashboard: "Dashboard" es la pestaña activa */
  dashboard?: boolean;
  /** Sin emblema ni "VERTEX" (en el dashboard el logo ya está en su menú azul) */
  sinLogo?: boolean;
}

/** Contador de avisos pendientes de la pestaña "Cambios de estado" */
function Cuenta({ n }: { n: number }) {
  return (
    <span className={`${styles.cuenta} ${n > 0 ? styles.cuentaAlta : ''}`} aria-label={`${n} pendientes`} style={{ marginLeft: 8 }}>
      {n}
    </span>
  );
}

/** Barra superior del escritorio: solo dos botones (Dashboard y Distribución), espacio, rol y cerrar sesión */
export function Cabecera({ rol, onVolver, onDistribucion, onLogout, detalle = false, cambios = false, onCambios, registro = false, onRegistro, produccion = false, onProduccion, minado = false, onMinado, pendientes = 0, dashboard = false, sinLogo = false }: CabeceraProps) {
  const enDistribucion = !dashboard && !detalle && !cambios && !registro && !produccion && !minado;
  return (
    <div className={styles.top}>
      {!sinLogo && (
        <>
          <Emblema />
          <b className={styles.logo}>VERTEX</b>
        </>
      )}
      <nav aria-label="Secciones de la consola">
        <button type="button" className={`${styles.nb} ${dashboard ? styles.on : ''}`} onClick={onVolver} aria-current={dashboard ? 'page' : undefined}>
          Dashboard
        </button>
        <button type="button" className={`${styles.nb} ${enDistribucion ? styles.on : ''}`} onClick={onDistribucion} aria-current={enDistribucion ? 'page' : undefined}>
          Distribución
        </button>
        {detalle && (
          <button type="button" className={`${styles.nb} ${styles.on}`} aria-current="page">
            Detalle
          </button>
        )}
        {onCambios && (
          <button type="button" className={`${styles.nb} ${cambios ? styles.on : ''}`} onClick={onCambios} aria-current={cambios ? 'page' : undefined}>
            Cambios de estado
            <Cuenta n={pendientes} />
          </button>
        )}
        {onRegistro && (
          <button type="button" className={`${styles.nb} ${registro ? styles.on : ''}`} onClick={onRegistro} aria-current={registro ? 'page' : undefined}>
            Registro de cambios
          </button>
        )}
        {onProduccion && (
          <button type="button" className={`${styles.nb} ${produccion ? styles.on : ''}`} onClick={onProduccion} aria-current={produccion ? 'page' : undefined}>
            Producción
          </button>
        )}
        {onMinado && (
          <button type="button" className={`${styles.nb} ${minado ? styles.on : ''}`} onClick={onMinado} aria-current={minado ? 'page' : undefined}>
            Errores del minado
          </button>
        )}
      </nav>
      <div className={styles.esp}>
        <BarraEspacio />
      </div>
      {produccion && <SelectorTema />}
      <span className={styles.usr}>{rol}</span>
      <button type="button" className={styles.salir} onClick={onLogout} aria-label="Cerrar sesión" title="Cerrar sesión">
        <Ico n="salir" size={18} />
      </button>
    </div>
  );
}

/**
 * Interruptor sol/luna del modo claro u oscuro (02/12/2026). Fase 1: solo aparece en la
 * pestaña Producción, que es la que cambia; inicia en claro y recuerda la elección.
 */
export function SelectorTema({ enMenu = false }: { enMenu?: boolean }) {
  const tema = useTema();
  const oscuro = tema === 'oscuro';
  const texto = oscuro ? 'Cambiar a modo claro' : 'Cambiar a modo oscuro';
  return (
    <button type="button" className={enMenu ? undefined : styles.salir} onClick={() => guardarTema(oscuro ? 'claro' : 'oscuro')} aria-label={texto} aria-pressed={oscuro} title={texto}>
      {oscuro ? (
        <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden="true">
          <circle cx="12" cy="12" r="4.5" />
          <path d="M12 2v2M12 20v2M2 12h2M20 12h2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4" />
        </svg>
      ) : (
        <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinejoin="round" aria-hidden="true">
          <path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5Z" />
        </svg>
      )}
      {enMenu && <span style={{ marginLeft: 8, verticalAlign: 'middle' }}>{oscuro ? 'Modo claro' : 'Modo oscuro'}</span>}
    </button>
  );
}

/** Cabecera y pestañas del celular (cuadro D) */
export function CabeceraCelular({ onVolver, onDistribucion, onLogout, detalle = false, cambios = false, onCambios, registro = false, onRegistro, produccion = false, onProduccion, minado = false, onMinado, pendientes = 0, dashboard = false, sinLogo = false }: Omit<CabeceraProps, 'rol'>) {
  const [abierto, setAbierto] = useState(false);
  const enDistribucion = !dashboard && !detalle && !cambios && !registro && !produccion && !minado;
  return (
    <>
      {!sinLogo && (
      <div className={styles.ptop}>
        <Emblema chico />
        <b className={styles.logo}>VERTEX</b>
        <button type="button" className={styles.ham} aria-label="Menú" aria-expanded={abierto} onClick={() => setAbierto((a) => !a)}>
          <Ico n="menu" size={22} />
        </button>
        {abierto && (
          <div className={styles.menuMovil}>
            {produccion && <SelectorTema enMenu />}
            <button type="button" onClick={onLogout}>
              Cerrar sesión
            </button>
          </div>
        )}
      </div>
      )}
      <div className={styles.ptabs}>
        <button type="button" className={dashboard ? styles.on : undefined} onClick={onVolver} aria-current={dashboard ? 'page' : undefined}>
          Dashboard
        </button>
        <button type="button" className={enDistribucion ? styles.on : undefined} onClick={onDistribucion} aria-current={enDistribucion ? 'page' : undefined}>
          Distribución
        </button>
        {detalle && (
          <button type="button" className={styles.on} aria-current="page">
            Detalle
          </button>
        )}
        {onCambios && (
          <button type="button" className={cambios ? styles.on : undefined} onClick={onCambios} aria-current={cambios ? 'page' : undefined}>
            Cambios
            <Cuenta n={pendientes} />
          </button>
        )}
        {onRegistro && (
          <button type="button" className={registro ? styles.on : undefined} onClick={onRegistro} aria-current={registro ? 'page' : undefined}>
            Registro
          </button>
        )}
        {onProduccion && (
          <button type="button" className={produccion ? styles.on : undefined} onClick={onProduccion} aria-current={produccion ? 'page' : undefined}>
            Producción
          </button>
        )}
        {onMinado && (
          <button type="button" className={minado ? styles.on : undefined} onClick={onMinado} aria-current={minado ? 'page' : undefined}>
            Minado
          </button>
        )}
      </div>
    </>
  );
}
