import { useState } from 'react';
import type { ReactNode } from 'react';
import { DialogoEspacio } from './espacio/DialogoEspacio';
import { nivelEspacio, resumenEspacio } from './espacio/formato';
import { useEspacio } from './espacio/useEspacio';
import type { BateriaData } from '../dashboard/bateria.service';
import type { BackendState } from '../dashboard/useBackend';
import styles from './barraL.module.css';

/**
 * Barra superior del recuadro en «L» (boceto D6 aprobado el 02/12/2026: columna del D1 + barra del D4).
 * Pestañas en un riel oscuro, la activa elevada con subrayado cian; disco con lo usado dentro del anillo
 * y lo libre al lado; usuario arriba y rol debajo. Hecha para reutilizarse en todas las pantallas;
 * por ahora solo la usa el dashboard. El azul y el alto los toma de --l-azul y --l-alto.
 */

export interface PestanaL {
  clave: string;
  texto: string;
  icono: ReactNode;
  activa?: boolean;
  /** Contador ámbar (p. ej. pendientes de Cambios de estado) */
  cuenta?: number;
  onClick?: () => void;
}

interface BarraLProps {
  pestanas: PestanaL[];
  usuario: string;
  rol: string;
  /** Batería del prototipo del CERO elegido; null: no hay CERO elegido. Sin la prop no se muestra */
  bateria?: BackendState<BateriaData> | null;
  /** Nombre accesible del riel de pestañas (en la consola, «Secciones de la consola») */
  etiqueta?: string;
}

const svg = (hijos: ReactNode) => (
  <svg viewBox="0 0 16 16" aria-hidden="true">
    {hijos}
  </svg>
);

/** Íconos de las pestañas (del boceto D4) */
export const ICONOS_L = {
  dashboard: svg(
    <>
      <rect x="2" y="2" width="5" height="6" rx="1" />
      <rect x="9" y="2" width="5" height="3" rx="1" />
      <rect x="9" y="7" width="5" height="7" rx="1" />
      <rect x="2" y="10" width="5" height="4" rx="1" />
    </>,
  ),
  distribucion: svg(
    <>
      <rect x="2" y="3" width="12" height="10" rx="1.5" />
      <path d="M2 8h12M6 3v10M10 3v10" />
    </>,
  ),
  cambios: svg(<path d="M3 5h9l-2-2M13 11H4l2 2" />),
  registro: svg(
    <>
      <path d="M4 2h6l3 3v9H4z" />
      <path d="M6 8h5M6 11h5M6 5h2" />
    </>,
  ),
  produccion: svg(<path d="M2 14V7l4 2V7l4 2V4h4v10z" />),
  minado: svg(<path d="M8 2l6 11H2zM8 6.5v3M8 11.2v.1" />),
};

/** Anillo de disco: dentro el porcentaje usado; al lado «Disco · NN % libre». Clic: Espacio y retención */
function DiscoL() {
  const { espacio, error, recargar } = useEspacio();
  const [abierta, setAbierta] = useState(false);
  const usado = espacio ? Math.min(100, Math.max(0, espacio.porcentaje)) : 0;
  const nivel = espacio ? nivelEspacio(espacio.porcentaje, espacio.umbralPct) : 'ok';
  const resumen = espacio ? resumenEspacio(espacio) : error ? 'No se pudo leer el espacio en disco' : 'Leyendo el espacio en disco…';
  const libre = espacio ? `${Math.round(100 - usado)} %` : error ? 'sin dato' : '…';
  const circunferencia = 2 * Math.PI * 12;
  return (
    <>
      <button type="button" className={`${styles.disco} ${styles[nivel]}`} onClick={() => setAbierta(true)} aria-haspopup="dialog" title={`${resumen}. Clic para ver espacio y retención`}>
        <svg viewBox="0 0 30 30" aria-hidden="true">
          <circle cx="15" cy="15" r="12" className={styles.discoFondo} />
          <circle cx="15" cy="15" r="12" className={styles.discoUsado} strokeDasharray={`${(usado / 100) * circunferencia} ${circunferencia}`} transform="rotate(-90 15 15)" />
          <text x="15" y="18" textAnchor="middle">
            {espacio ? `${Math.round(usado)}%` : '–'}
          </text>
        </svg>
        <span className={styles.discoTexto}>
          <small>Disco</small>
          <b>{libre}</b> libre
        </span>
      </button>
      {abierta && <DialogoEspacio espacio={espacio} onCerrar={() => setAbierta(false)} onCambio={recargar} />}
    </>
  );
}

/**
 * Anillo de batería del prototipo del CERO elegido (antes iba sobre «Ubicación de equipos»):
 * el anillo se llena con la carga y la lleva dentro; al lado «Batería · NN % de carga».
 */
function BateriaL({ state }: { state: BackendState<BateriaData> | null }) {
  const datos = state?.status === 'data' ? state.data : null;
  const nivel = datos?.nivel ?? null;
  const carga = nivel === null ? 0 : Math.min(100, Math.max(0, nivel));
  const bajo = nivel !== null && datos?.aviso_pct != null && nivel <= datos.aviso_pct;
  const circunferencia = 2 * Math.PI * 12;
  let texto: string;
  let titulo: string;
  if (!state) {
    texto = 'sin equipo';
    titulo = 'Elige un CERO para ver la batería de su prototipo';
  } else if (state.status === 'error') {
    texto = 'error';
    titulo = state.message;
  } else if (state.status !== 'data') {
    texto = '…';
    titulo = 'Consultando la batería del prototipo';
  } else if (nivel === null) {
    texto = 'pendiente';
    titulo = 'Sin lecturas: el nivel se mostrará cuando el prototipo envíe sus datos';
  } else {
    texto = `${Math.round(carga)} %`;
    titulo = `Batería del prototipo: ${Math.round(carga)} % de carga${datos?.event_time ? ` · lectura del ${datos.event_time.slice(8, 10)}/${datos.event_time.slice(5, 7)} ${datos.event_time.slice(11, 16)} UTC` : ''}${bajo ? ' · cargar o cambiar la batería' : ''}`;
  }
  return (
    <div
      className={`${styles.disco} ${styles.bateria} ${bajo ? styles.alto : ''}`}
      role="meter"
      aria-label="Batería del prototipo"
      aria-valuemin={0}
      aria-valuemax={100}
      aria-valuenow={nivel ?? undefined}
      aria-valuetext={titulo}
      title={titulo}
    >
      <svg viewBox="0 0 30 30" aria-hidden="true">
        <circle cx="15" cy="15" r="12" className={styles.discoFondo} />
        <circle cx="15" cy="15" r="12" className={styles.discoUsado} strokeDasharray={`${(carga / 100) * circunferencia} ${circunferencia}`} transform="rotate(-90 15 15)" />
        <text x="15" y="18" textAnchor="middle">
          {nivel === null ? '–' : `${Math.round(carga)}%`}
        </text>
      </svg>
      <span className={styles.discoTexto}>
        <small>Batería</small>
        {nivel === null ? (
          texto
        ) : (
          <>
            <b>{texto}</b> de carga
          </>
        )}
      </span>
    </div>
  );
}

export function BarraL({ pestanas, usuario, rol, bateria, etiqueta = 'Secciones' }: BarraLProps) {
  return (
    <div className={styles.contenedor}>
    <div className={styles.barra}>
      <nav className={styles.riel} aria-label={etiqueta}>
        {pestanas.map((p) => {
          const nombre = p.cuenta !== undefined ? `${p.texto} (${p.cuenta} pendientes)` : p.texto;
          return (
            <button
              key={p.clave}
              type="button"
              className={`${styles.pestana} ${p.activa ? styles.activa : ''}`}
              onClick={p.onClick}
              aria-current={p.activa ? 'page' : undefined}
              aria-label={nombre}
              title={p.texto}
            >
              {p.icono}
              <span className={styles.texto}>{p.texto}</span>
              {p.cuenta !== undefined && <span className={`${styles.cuenta} ${p.cuenta > 0 ? styles.cuentaAlta : ''}`}>{p.cuenta}</span>}
            </button>
          );
        })}
      </nav>
      <div className={styles.derecha}>
        {bateria !== undefined && <BateriaL state={bateria} />}
        <DiscoL />
        <span className={styles.separador} aria-hidden="true" />
        <div className={styles.quien} title={`${usuario} · ${rol}`}>
          <i aria-hidden="true">{(usuario || rol).charAt(0).toUpperCase()}</i>
          <span>
            {usuario || '—'}
            <small>{rol}</small>
          </span>
        </div>
      </div>
    </div>
    </div>
  );
}
