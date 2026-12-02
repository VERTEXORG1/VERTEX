import { useState } from 'react';
import emblema from '../../assets/vertex-emblema.jpg';
import { Ico } from './Iconos';
import type { NombreIcono } from './Iconos';
import { MARCAS } from './marcas';
import styles from './d4.module.css';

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

export function LeyendaMarcas() {
  return (
    <div className={styles.leg}>
      <h4>
        CÓMO LEER
        <br />
        LAS MARCAS
      </h4>
      {MARCAS.map((m) => (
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

/** Barra de espacio en disco: llega en la Etapa 5, por ahora vacía */
export function BarraEspacio() {
  return (
    <span className={styles.bar} title="Llega en la Etapa 5">
      <b />
      <u />
      <s />
    </span>
  );
}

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
export function Cabecera({ rol, onVolver, onDistribucion, onLogout, detalle = false, cambios = false, onCambios, registro = false, onRegistro, pendientes = 0, dashboard = false, sinLogo = false }: CabeceraProps) {
  const enDistribucion = !dashboard && !detalle && !cambios && !registro;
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
      </nav>
      <div className={styles.esp}>
        ESPACIO · PENDIENTE
        <BarraEspacio />
      </div>
      <span className={styles.usr}>{rol}</span>
      <button type="button" className={styles.salir} onClick={onLogout} aria-label="Cerrar sesión" title="Cerrar sesión">
        <Ico n="salir" size={18} />
      </button>
    </div>
  );
}

/** Cabecera y pestañas del celular (cuadro D) */
export function CabeceraCelular({ onVolver, onDistribucion, onLogout, detalle = false, cambios = false, onCambios, registro = false, onRegistro, pendientes = 0, dashboard = false, sinLogo = false }: Omit<CabeceraProps, 'rol'>) {
  const [abierto, setAbierto] = useState(false);
  const enDistribucion = !dashboard && !detalle && !cambios && !registro;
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
      </div>
    </>
  );
}
